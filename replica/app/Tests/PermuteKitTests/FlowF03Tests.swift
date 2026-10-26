import Foundation
import Testing
@testable import PermuteKit

// F03 — Reuse a saved preset.
// recon: S04 (create preset) -> S01 (apply to group/file via S05) -> convert -> S06.
// F03-H2/E3 (apply a preset) are added together with the fix for BUG-003 —
// there is currently no API/UI path that applies a preset; see replica/bugs.md.

@Suite("F03 presets + per-file override")
@MainActor
struct FlowF03Tests {

    // F03-H1: creating a custom preset (S04 "+" button).
    @Test func h1_createCustomPreset() {
        let model = AppModel()
        // exactly what the S04 "+" button runs:
        model.presets.append(Preset(name: "Custom 1", mediaType: .video, format: "mp4"))
        #expect(model.presets.count == 1)
        #expect(model.presets[0].name == "Custom 1")
        #expect(!model.presets[0].isBuiltin)
    }

    // F03-E1: deleting a preset you created (S04 trash button).
    @Test func e1_deleteOwnPreset() {
        let model = AppModel()
        let p = Preset(name: "Temp", mediaType: .audio, format: "wav")
        model.presets.append(p)
        model.presets.removeAll { $0.id == p.id }
        #expect(model.presets.isEmpty)
    }

    // F03-H2: applying a saved preset to a group → the conversion uses it.
    @Test func h2_applyPresetToGroupThenConvert() async throws {
        let dir = try TestMedia.tempDir("f03h2")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let src = (dir as NSString).appendingPathComponent("clip.mp4")
        try TestMedia.video(at: src)

        let model = AppModel()
        let g = model.createGroup(name: "Video", mediaType: .video, outputFormat: "mp4")
        let p = Preset(name: "To MKV", mediaType: .video, format: "mkv")
        model.presets.append(p)

        model.applyPreset(p, to: g.id)   // S02/S05 preset row
        #expect(model.group(g.id)?.outputFormat == "mkv",
                "preset format lands on the group")

        model.add(paths: [src], to: .video)
        let settled = try await TestMedia.waitUntil("preset-driven conversion finishes") {
            [.done, .error].contains(model.files[0].state)
        }
        #expect(settled && model.files[0].state == .done,
                "error: \(model.files[0].errorReason ?? "-")")
        let out = try #require(model.files[0].outputPath)
        #expect((out as NSString).pathExtension == "mkv", "wrote \(out)")
    }

    // F03-E3: deleting a preset after applying it must not change the group
    // (values are copied, not linked).
    @Test func e3_deleteAppliedPresetKeepsGroupFormat() {
        let model = AppModel()
        let g = model.createGroup(name: "Video", mediaType: .video, outputFormat: "mp4")
        let p = Preset(name: "To MKV", mediaType: .video, format: "mkv")
        model.presets.append(p)
        model.applyPreset(p, to: g.id)
        model.presets.removeAll { $0.id == p.id }
        #expect(model.group(g.id)?.outputFormat == "mkv",
                "applied preset must be copied by value")
    }

    // F03-E4: per-file format override (S05 "Convert to") must win over the
    // group format for THAT file's output.
    @Test func e4_perFileFormatOverrideIsHonored() async throws {
        let dir = try TestMedia.tempDir("f03e4")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let src = (dir as NSString).appendingPathComponent("clip.mp4")
        try TestMedia.video(at: src)

        let model = AppModel()
        let g = model.createGroup(name: "Video", mediaType: .video, outputFormat: "mp4")
        // File added directly in `waiting` so the override is set before start
        // (in the app, S05 is opened while the card is still waiting/running).
        let file = MediaFile(groupID: g.id, sourcePath: src, mediaType: .video)
        model.files.append(file)
        model.setOverride(fileID: file.id, key: "format", value: "mkv")
        #expect(model.files[0].overrides["format"] == "mkv")

        model.pump()
        let settled = try await TestMedia.waitUntil("override conversion finishes") {
            [.done, .error].contains(model.files[0].state)
        }
        #expect(settled && model.files[0].state == .done,
                "error: \(model.files[0].errorReason ?? "-")")
        let out = try #require(model.files[0].outputPath)
        #expect((out as NSString).pathExtension == "mkv",
                "S05 override must win over group format, wrote \(out)")
        #expect(FileManager.default.fileExists(atPath: out))
    }
}
