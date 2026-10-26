import Foundation
import Testing
@testable import PermuteKit

// Vertical slice, end to end: add -> classify -> ffmpeg convert -> progress ->
// done + history (recon F01). Runs only when ffmpeg is installed.
@Suite("Vertical slice")
struct ConversionE2E {

    @Test
    @MainActor
    func dropToDone() async throws {
        guard let ffmpeg = FFmpeg.locate() else {
            return // environment without ffmpeg: slice proven by unit tests only
        }

        let dir = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("permute-e2e-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: dir) }

        let source = (dir as NSString).appendingPathComponent("sample.mp4")
        try generateSample(at: source, using: ffmpeg)

        let model = AppModel()
        model.add(paths: [source], to: .auto)

        // One auto-routed video group with one waiting/running card.
        #expect(model.groups.contains { $0.mediaType == .video })

        var state = FileState.waiting
        for _ in 0..<300 { // 60s timeout
            state = model.files.first?.state ?? .waiting
            if state == .done || state == .error { break }
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        let lastError = model.files.first?.errorReason ?? "-"
        #expect(state == .done, "conversion should finish, was: \(state), error: \(lastError)")

        let file = try #require(model.files.first)
        #expect(file.progress == 1)
        let output = try #require(file.outputPath)
        #expect(FileManager.default.fileExists(atPath: output))
        #expect(output != source, "never overwrite the source")
        #expect(model.history.first?.outputPath == output)
    }

    @Test
    @MainActor
    func unsupportedDropIsRefusedWithNotice() throws {
        guard FFmpeg.locate() != nil else { return }
        let model = AppModel()
        let dir = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("permute-e2e-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let pdf = (dir as NSString).appendingPathComponent("doc.pdf")
        try Data("x".utf8).write(to: URL(fileURLWithPath: pdf))

        model.add(paths: [pdf], to: .auto)
        #expect(model.files.isEmpty, "unknown type is refused, not queued")
        #expect(model.notice?.contains("unsupported") == true, "user gets told why")

        // Explicit target mismatch becomes a visible error card instead.
        let jpg = (dir as NSString).appendingPathComponent("pic.jpg")
        try Data("x".utf8).write(to: URL(fileURLWithPath: jpg))
        model.add(paths: [jpg], to: .video)
        #expect(model.files.first?.state == .error)
    }

    private func generateSample(at path: String, using ffmpeg: String) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: ffmpeg)
        p.arguments = ["-y", "-f", "lavfi", "-i", "testsrc=duration=1:size=320x240:rate=10",
                       "-pix_fmt", "yuv420p", path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw EngineError.unreadableSource }
    }
}
