import Foundation
import Testing
@testable import PermuteKit

// F01 — Convert a batch of videos to MP4.
// recon: S01 (empty) -> drag -> S03 -> S01 queue -> progress/ETA -> S06 reveal.

@Suite("F01 batch conversion")
@MainActor
struct FlowF01Tests {

    // F01-H1: 3 videos, one drop, all complete, ≤2 concurrent, history written.
    @Test func h1_batchOfThreeCompletesWithinConcurrencyCap() async throws {
        let dir = try TestMedia.tempDir("f01h1")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        var paths: [String] = []
        for i in 1...3 {
            let p = (dir as NSString).appendingPathComponent("clip\(i).mp4")
            try TestMedia.video(at: p)
            paths.append(p)
        }

        let model = AppModel()
        model.add(paths: paths, to: .auto)
        #expect(model.groups.contains { $0.mediaType == .video },
                "auto routing creates the Video group")

        var maxRunning = 0
        let settled = try await TestMedia.waitUntil("3 files reach a final state") {
            maxRunning = max(maxRunning, model.runningCount)
            return model.files.count == 3
                && model.files.allSatisfy { [.done, .error].contains($0.state) }
        }
        #expect(settled, "batch should settle; states: \(model.files.map { String(describing: $0.state) })")
        #expect(model.files.allSatisfy { $0.state == .done },
                "errors: \(model.files.compactMap(\.errorReason))")
        #expect(maxRunning <= 2, "never more than \(model.maxConcurrent) concurrent, saw \(maxRunning)")
        #expect(model.history.count == 3, "one history entry per finished file")
        for f in model.files {
            #expect(f.progress == 1)
            #expect(FileManager.default.fileExists(atPath: f.outputPath ?? ""),
                    "output exists: \(f.sourceName)")
        }
    }

    // F01-H2: mixed types in one drop — routed per type, unsupported refused.
    @Test func h2_mixedDropRoutesEachTypeAndRefusesUnsupported() async throws {
        let dir = try TestMedia.tempDir("f01h2")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let video = (dir as NSString).appendingPathComponent("v.mp4")
        let audio = (dir as NSString).appendingPathComponent("song.wav")
        let image = (dir as NSString).appendingPathComponent("pic.jpg")
        let pdf = (dir as NSString).appendingPathComponent("doc.pdf")
        try TestMedia.video(at: video)
        try TestMedia.audio(at: audio)
        try TestMedia.image(at: image)
        try Data("not media".utf8).write(to: URL(fileURLWithPath: pdf))

        let model = AppModel()
        model.add(paths: [video, audio, image, pdf], to: .auto)

        #expect(model.files.count == 3, "pdf refused, not queued")
        #expect(model.notice?.localizedCaseInsensitiveContains("unsupported") == true,
                "user is told why")
        #expect(model.groups.count == 3, "video, audio and image groups created")
        for type in [MediaType.video, .audio, .image] {
            #expect(model.files(in: model.groups.first { $0.mediaType == type }!.id).count == 1,
                    "one \(type.rawValue) file routed to its group")
        }

        let settled = try await TestMedia.waitUntil("3 mixed conversions finish") {
            model.files.allSatisfy { [.done, .error].contains($0.state) }
        }
        #expect(settled && model.files.allSatisfy { $0.state == .done },
                "errors: \(model.files.compactMap(\.errorReason))")
    }

    // F01-E1: same source twice — distinct outputs, source never overwritten.
    @Test func e1_sameSourceTwiceYieldsDistinctOutputs() async throws {
        let dir = try TestMedia.tempDir("f01e1")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let src = (dir as NSString).appendingPathComponent("sample.mp4")
        try TestMedia.video(at: src)

        let model = AppModel()
        model.add(paths: [src, src], to: .auto)
        #expect(model.files.count == 2)

        let settled = try await TestMedia.waitUntil("both duplicates finish") {
            model.files.allSatisfy { [.done, .error].contains($0.state) }
        }
        #expect(settled && model.files.allSatisfy { $0.state == .done },
                "errors: \(model.files.compactMap(\.errorReason))")

        let outs = model.files.compactMap(\.outputPath)
        #expect(outs.count == 2)
        #expect(outs[0] != outs[1], "collision-renamed: \(outs)")
        #expect(FileManager.default.fileExists(atPath: src), "source survives")
    }

    // F01-E3: cancel mid-run — process dies, no partial output is left behind.
    @Test func e3_cancelMidRunLeavesNoOutput() async throws {
        let dir = try TestMedia.tempDir("f01e3")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let src = try TestMedia.longClip(as: "movie.mp4", in: dir)
        let out = (dir as NSString).appendingPathComponent("movie 2.mp4") // source is taken

        let model = AppModel()
        model.add(paths: [src], to: .auto)

        let writing = try await TestMedia.waitUntil(timeout: 20, "ffmpeg starts writing output") {
            FileManager.default.fileExists(atPath: out)
        }
        #expect(writing, "conversion should be under way")
        #expect(model.files.first?.state == .running, "caught mid-run")

        model.cancel(fileID: model.files[0].id)
        #expect(model.files[0].state == .canceled)

        // SIGTERM → exit, SIGKILL grace 2s
        try await Task.sleep(nanoseconds: 3_500_000_000)
        #expect(!FileManager.default.fileExists(atPath: out),
                "cancel must not leave a partial/finished output on disk")
        #expect(model.files[0].progress == 0, "canceled card resets progress")
    }

    // F01-E4: pause freezes progress, resume completes the conversion.
    @Test func e4_pauseFreezesThenResumeCompletes() async throws {
        let dir = try TestMedia.tempDir("f01e4")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let src = try TestMedia.longClip(as: "movie.mp4", in: dir)
        let out = (dir as NSString).appendingPathComponent("movie 2.mp4")

        let model = AppModel()
        model.add(paths: [src], to: .auto)
        let writing = try await TestMedia.waitUntil(timeout: 20, "ffmpeg under way") {
            FileManager.default.fileExists(atPath: out)
        }
        #expect(writing)

        let id = model.files[0].id
        model.pauseOrResume(fileID: id)
        #expect(model.files[0].state == .paused, "pause engages")

        let p1 = model.files[0].progress
        try await Task.sleep(nanoseconds: 800_000_000)
        let p2 = model.files[0].progress
        #expect(p2 <= p1 + 0.02, "progress frozen while paused: \(p1) -> \(p2)")
        #expect(model.files[0].state == .paused, "still paused")

        model.pauseOrResume(fileID: id)
        #expect(model.files[0].state == .running, "resume engages")

        let settled = try await TestMedia.waitUntil(timeout: 60, "conversion completes after resume") {
            [.done, .error].contains(model.files[0].state)
        }
        #expect(settled && model.files[0].state == .done,
                "after resume: \(model.files[0].state), error: \(model.files[0].errorReason ?? "-")")
        #expect(FileManager.default.fileExists(atPath: out))
    }

    // F01-E5: remove mid-run — card gone, leftover cleaned, name freed for the
    // next file with the same output stem.
    @Test func e5_removeMidRunFreesTheOutputName() async throws {
        let dir = try TestMedia.tempDir("f01e5")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let long = try TestMedia.longClip(as: "clip.mov", in: dir)
        let out = (dir as NSString).appendingPathComponent("clip.mp4")

        let model = AppModel()
        model.add(paths: [long], to: .auto)
        let writing = try await TestMedia.waitUntil(timeout: 20, "first conversion under way") {
            FileManager.default.fileExists(atPath: out)
        }
        #expect(writing)

        model.remove(fileID: model.files[0].id)
        #expect(model.files.isEmpty, "card removed")
        try await Task.sleep(nanoseconds: 2_500_000_000) // process exit + cleanup

        // New file with the same output stem must get the name back.
        let second = (dir as NSString).appendingPathComponent("clip.mkv")
        try TestMedia.video(at: second)
        model.add(paths: [second], to: .auto)
        let settled = try await TestMedia.waitUntil(timeout: 60, "second conversion finishes") {
            model.files.first.map { [.done, .error].contains($0.state) } ?? false
        }
        #expect(settled && model.files.first?.state == .done,
                "error: \(model.files.first?.errorReason ?? "-")")
        #expect(model.files.first?.outputPath == out,
                "expected name clip.mp4 freed, got \(model.files.first?.outputPath ?? "nil")")
        #expect(!TestMedia.names(in: dir).contains("clip 2.mp4"),
                "no spurious ' 2' rename: \(TestMedia.names(in: dir))")
    }

    // F01-E6: emoji, accents and a very long filename.
    @Test func e6_emojiAndLongFilenameConverts() async throws {
        let dir = try TestMedia.tempDir("f01e6")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let name = "🎬 vídeo café " + String(repeating: "x", count: 150) + ".mov"
        let src = (dir as NSString).appendingPathComponent(name)
        try TestMedia.video(at: src)

        let model = AppModel()
        model.add(paths: [src], to: .auto)
        #expect(model.files.count == 1, "long emoji name accepted")

        let settled = try await TestMedia.waitUntil("long-name conversion finishes") {
            [.done, .error].contains(model.files[0].state)
        }
        #expect(settled && model.files[0].state == .done,
                "error: \(model.files[0].errorReason ?? "-")")
        #expect(FileManager.default.fileExists(atPath: model.files[0].outputPath ?? ""))
    }

    // F01-E7: clear finished removes only terminal cards.
    @Test func e7_clearFinishedKeepsActiveCards() throws {
        let dir = try TestMedia.tempDir("f01e7")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let model = AppModel()
        let g = model.createGroup(name: "Video", mediaType: .video)
        var done = MediaFile(groupID: g.id, sourcePath: (dir as NSString).appendingPathComponent("a.mp4"),
                             mediaType: .video)
        done.state = .done
        done.progress = 1
        let waiting = MediaFile(groupID: g.id, sourcePath: (dir as NSString).appendingPathComponent("b.mp4"),
                                mediaType: .video)
        let running = MediaFile(groupID: g.id, sourcePath: (dir as NSString).appendingPathComponent("c.mp4"),
                                mediaType: .video, state: .running)
        model.files = [done, waiting, running]

        model.clearFinished()
        #expect(model.files.count == 2, "done card cleared")
        #expect(model.files.allSatisfy { $0.state == .waiting || $0.state == .running })
        #expect(model.groups.count == 1, "group survives")
    }
}
