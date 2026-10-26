import Foundation
@testable import PermuteKit

/// Shared media fixtures + polling helpers for the flow specs (F01–F04).
/// Everything runs real ffmpeg/ffprobe on temp files — no fixtures shipped.
@MainActor
enum TestMedia {

    // MARK: - polling

    /// Polls `cond` on the main actor until true or timeout. Returns the final value.
    static func waitUntil(timeout: Double = 30, _ label: String = "",
                          _ cond: () -> Bool) async throws -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if cond() { return true }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        if !label.isEmpty { print("TIMEOUT waiting for: \(label)") }
        return cond()
    }

    // MARK: - directories

    static func tempDir(_ tag: String) throws -> String {
        let dir = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("permute-\(tag)-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        return dir
    }

    static func names(in dir: String) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [])
    }

    // MARK: - generation

    static func video(at path: String, duration: Int = 1,
                      size: String = "320x240", rate: Int = 10) throws {
        let ff = try ffmpeg()
        try run(ff, ["-y", "-f", "lavfi", "-i",
                     "testsrc=duration=\(duration):size=\(size):rate=\(rate)",
                     "-pix_fmt", "yuv420p", path])
    }

    static func audio(at path: String) throws {
        let ff = try ffmpeg()
        try run(ff, ["-y", "-f", "lavfi", "-i",
                     "sine=frequency=440:duration=1", path])
    }

    static func image(at path: String) throws {
        let ff = try ffmpeg()
        try run(ff, ["-y", "-f", "lavfi", "-i", "color=c=red:s=320x240",
                     "-frames:v", "1", path])
    }

    /// A 30s clip generated straight into the test's own directory — long
    /// enough that pause/cancel/remove can catch it mid-conversion, unique
    /// per test so parallel suites never share a file.
    static func longClip(as name: String, in dir: String) throws -> String {
        let dst = (dir as NSString).appendingPathComponent(name)
        try video(at: dst, duration: 30, size: "960x540", rate: 25)
        return dst
    }

    // MARK: - probing / running

    static func ffprobeWidth(_ path: String) throws -> Int {
        guard let probe = FFmpeg.probeLocator() else { throw EngineError.noFFmpeg }
        let out = Pipe()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: probe)
        p.arguments = ["-v", "error", "-select_streams", "v:0",
                       "-show_entries", "stream=width", "-of", "csv=p=0", path]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let w = Int(text.split(separator: "\n").first.map(String.init) ?? "") else {
            throw EngineError.unreadableSource
        }
        return w
    }

    private static func ffmpeg() throws -> String {
        guard let ff = FFmpeg.locate() else { throw EngineError.noFFmpeg }
        return ff
    }

    private static func run(_ exe: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw EngineError.unreadableSource }
    }
}
