import Foundation
import Testing
@testable import PermuteKit

// F02 — Convert with an explicit group + customization.
// recon: S01 -> S03 (choose Video) -> S02 (Restrict Size / format) -> convert -> S06.

@Suite("F02 explicit group + customization")
@MainActor
struct FlowF02Tests {

    // F02-H1: Restrict Size on the group → scaled output (verified with ffprobe).
    @Test func h1_restrictSizeIsAppliedToOutput() async throws {
        let dir = try TestMedia.tempDir("f02h1")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let src = (dir as NSString).appendingPathComponent("wide.mp4")
        try TestMedia.video(at: src, size: "320x240")

        let model = AppModel()
        let g = model.createGroup(name: "Video", mediaType: .video, outputFormat: "mp4")
        // S02 popover: toggle Restrict Size (160 = clearly distinguishable from 320)
        model.applyCustomization(.restrictSize, to: g.id, params: ["size": "160:-2"])
        #expect(model.hasCustomization(.restrictSize, for: g.id))

        model.add(paths: [src], to: .video)
        let settled = try await TestMedia.waitUntil("scaled conversion finishes") {
            [.done, .error].contains(model.files[0].state)
        }
        #expect(settled && model.files[0].state == .done,
                "error: \(model.files[0].errorReason ?? "-")")
        let out = try #require(model.files[0].outputPath)
        #expect(try TestMedia.ffprobeWidth(out) == 160,
                "group restriction must reach ffmpeg -vf scale")
    }

    // F02-H2: changing the group's format in S02 is used by the next conversion.
    @Test func h2_groupFormatChangeUsedByNextConversion() async throws {
        let dir = try TestMedia.tempDir("f02h2")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let src = (dir as NSString).appendingPathComponent("talk.mp4")
        try TestMedia.video(at: src)

        let model = AppModel()
        let g = model.createGroup(name: "Video", mediaType: .video, outputFormat: "mp4")
        // S02 popover action: pick MKV
        model.groups.firstIndex { $0.id == g.id }.map { model.groups[$0].outputFormat = "mkv" }

        model.add(paths: [src], to: .video)
        let settled = try await TestMedia.waitUntil("mkv conversion finishes") {
            [.done, .error].contains(model.files[0].state)
        }
        #expect(settled && model.files[0].state == .done,
                "error: \(model.files[0].errorReason ?? "-")")
        let out = try #require(model.files[0].outputPath)
        #expect((out as NSString).pathExtension == "mkv", "wrote \(out)")
        #expect(FileManager.default.fileExists(atPath: out))
    }

    // F02-E1: toggling a customization off removes it (and its -vf args).
    @Test func e1_toggleOffRemovesCustomization() throws {
        let model = AppModel()
        let g = model.createGroup(name: "Video", mediaType: .video)
        model.applyCustomization(.restrictSize, to: g.id, params: ["size": "640:-2"])
        #expect(model.hasCustomization(.restrictSize, for: g.id))
        #expect(model.customizations(for: g.id).count == 1)
        #expect(FFmpeg.buildArgs(input: "/in/a.mov", output: "/out/a.mp4",
                                 customizations: model.customizations(for: g.id))
                .contains("-vf"))

        model.applyCustomization(.restrictSize, to: g.id, params: ["size": "640:-2"]) // toggle off
        #expect(!model.hasCustomization(.restrictSize, for: g.id))
        #expect(model.customizations(for: g.id).isEmpty)
        #expect(!FFmpeg.buildArgs(input: "/in/a.mov", output: "/out/a.mp4",
                                  customizations: model.customizations(for: g.id))
                .contains("-vf"))
    }

    // F02-E2: S02 "Remove all files" empties the group but keeps the group.
    @Test func e2_removeAllFilesKeepsGroup() throws {
        let model = AppModel()
        let g = model.createGroup(name: "Video", mediaType: .video)
        model.files = [
            MediaFile(groupID: g.id, sourcePath: "/x/a.mp4", mediaType: .video),
            MediaFile(groupID: g.id, sourcePath: "/x/b.mp4", mediaType: .video),
        ]
        model.applyCustomization(.stitch, to: g.id)

        // exactly what the S02 popover button runs:
        model.files.removeAll { $0.groupID == g.id }

        #expect(model.files.isEmpty)
        #expect(model.groups.contains { $0.id == g.id }, "group itself survives")
    }

    // F02-E3: Restrict Size on an image group must not error the conversion.
    @Test func e3_restrictSizeOnImageStillConverts() async throws {
        let dir = try TestMedia.tempDir("f02e3")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let src = (dir as NSString).appendingPathComponent("pic.jpg")
        try TestMedia.image(at: src)

        let model = AppModel()
        let g = model.createGroup(name: "Images", mediaType: .image, outputFormat: "png")
        model.applyCustomization(.restrictSize, to: g.id, params: ["size": "160:-2"])

        model.add(paths: [src], to: .image)
        let settled = try await TestMedia.waitUntil("image conversion finishes") {
            [.done, .error].contains(model.files[0].state)
        }
        #expect(settled && model.files[0].state == .done,
                "error: \(model.files[0].errorReason ?? "-")")
        let out = try #require(model.files[0].outputPath)
        #expect(try TestMedia.ffprobeWidth(out) == 160)
    }
}
