import Foundation

// ffmpeg bridge: locate the binary, probe duration, build args, parse
// `-progress` output, and run one conversion with pause/resume/cancel.

public enum FFmpeg {

    /// Where the bundled-or-system ffmpeg lives. Search order:
    /// app bundle (later) -> Homebrew -> /usr/local -> PATH.
    public static func locate(in bundle: Bundle = .main) -> String? {
        var candidates: [String] = []
        if let bundled = bundle.url(forResource: "ffmpeg", withExtension: nil) {
            candidates.append(bundled.path)
        }
        candidates += [
            "/opt/homebrew/bin/ffmpeg",
            "/usr/local/bin/ffmpeg",
            "/opt/local/bin/ffmpeg",
        ]
        for c in candidates where FileManager.default.isExecutableFile(atPath: c) {
            return c
        }
        if let path = ProcessInfo.processInfo.environment["PATH"] {
            for dir in path.split(separator: ":") {
                let c = "\(dir)/ffmpeg"
                if FileManager.default.isExecutableFile(atPath: c) { return c }
            }
        }
        return nil
    }

    public static func probeLocator(in bundle: Bundle = .main) -> String? {
        let ffmpeg = locate(in: bundle)
        if let f = ffmpeg {
            return ((f as NSString).deletingLastPathComponent as NSString)
                .appendingPathComponent("ffprobe")
        }
        let candidates = ["/opt/homebrew/bin/ffprobe", "/usr/local/bin/ffprobe"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Media duration in seconds (ffprobe). Throws when unreadable.
    public static func duration(of url: URL, probe: String? = probeLocator()) throws -> Double {
        guard let probe else { throw EngineError.noFFmpeg }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: probe)
        p.arguments = ["-v", "error", "-show_entries", "format=duration",
                       "-of", "csv=p=0", url.path]
        p.standardOutput = Pipe()
        p.standardError = Pipe()
        try p.run()
        let data = (p.standardOutput as! Pipe).fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let seconds = Double(text), seconds > 0 else {
            throw EngineError.unreadableSource
        }
        return seconds
    }

    /// Argument list for one file. Pure: group format + customizations + overrides
    /// reduce deterministically here (architecture: buildArgs, override wins last).
    public static func buildArgs(input: String, output: String,
                                 customizations: [Customization] = [],
                                 overrides: [String: String] = [:]) -> [String] {
        var args = ["-y", "-nostdin"]
        // Fast seek before -i, accurate end after it.
        let trimStart = overrides["trimStart"]
            ?? customizations.first { $0.kind == .trim }?.params["start"]
        if let start = trimStart {
            args += ["-ss", start]
        }
        args += ["-i", input]

        var vf: [String] = []
        var size: String? = overrides["size"]
        if size == nil {
            size = customizations.first { $0.kind == .restrictSize }?.params["size"]
        }
        if let size { vf.append("scale=\(size)") }
        if let crop = customizations.first(where: { $0.kind == .crop })?.params["rect"] {
            vf.append("crop=\(crop)")
        }
        if !vf.isEmpty {
            args += ["-vf", vf.joined(separator: ",")]
        }
        if let end = overrides["trimEnd"]
            ?? customizations.first(where: { $0.kind == .trim })?.params["end"] {
            args += ["-to", end]
        }
        if let codec = overrides["codec"] {
            args += ["-c:v", codec]
        }
        args.append(output)
        return args
    }
}

/// Parses `-progress pipe:1` key=value lines. Test seam for the engine.
public struct ProgressParser: Sendable {
    public var totalSeconds: Double

    public init(totalSeconds: Double) {
        self.totalSeconds = totalSeconds
    }

    /// Returns completed seconds if the line carries a timestamp.
    public mutating func feed(line: String) -> Double? {
        let kv = line.split(separator: "=", maxSplits: 1)
        guard kv.count == 2 else { return nil }
        switch kv[0].trimmingCharacters(in: .whitespaces) {
        case "out_time_us", "out_time_ms", "out_time":
            // ffmpeg labels out_time_ms as microseconds too — both are 1e-6 units,
            // except out_time which is HH:MM:SS.micro.
            if kv[0] == "out_time" {
                return parseClock(String(kv[1]))
            }
            return Double(kv[1]).map { $0 / 1_000_000 }
        default:
            return nil
        }
    }

    public func fraction(completed: Double) -> Double {
        guard totalSeconds > 0 else { return 0 }
        return min(max(completed / totalSeconds, 0), 1)
    }

    private func parseClock(_ s: String) -> Double? {
        let parts = s.split(separator: ":")
        guard parts.count == 3, let h = Double(parts[0]), let m = Double(parts[1]), let sec = Double(parts[2]) else { return nil }
        return h * 3600 + m * 60 + sec
    }
}

public enum EngineError: Error, LocalizedError {
    case noFFmpeg
    case unreadableSource
    case unsupportedFile
    case noSpace
    case canceled

    public var errorDescription: String? {
        switch self {
        case .noFFmpeg: return "ffmpeg not found — install it or point to it in Settings."
        case .unreadableSource: return "Couldn't read this file."
        case .unsupportedFile: return "Unsupported file type."
        case .noSpace: return "Not enough free disk space."
        case .canceled: return "Canceled."
        }
    }
}

/// One live ffmpeg child process with pause (SIGSTOP) / resume (SIGCONT) /
/// cancel (SIGTERM, then SIGKILL after grace).
public final class ConversionSession: @unchecked Sendable {
    public let process: Process
    private let inputPath: String
    private var terminated = false

    public init(process: Process, inputPath: String) {
        self.process = process
        self.inputPath = inputPath
    }

    public var isRunning: Bool { process.isRunning && !terminated }

    public func pause() {
        guard isRunning else { return }
        kill(process.processIdentifier, SIGSTOP)
    }

    public func resume() {
        guard isRunning else { return }
        kill(process.processIdentifier, SIGCONT)
    }

    public func cancel() {
        guard !terminated, process.isRunning else { return }
        terminated = true
        let pid = process.processIdentifier
        kill(pid, SIGTERM)
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
            kill(pid, SIGKILL)
        }
    }

    /// Launches ffmpeg, streams `-progress` lines to `onProgress` on a background
    /// thread, and returns the session handle immediately.
    public static func launch(
        ffmpegPath: String, input: URL, output: URL,
        customizations: [Customization] = [], overrides: [String: String] = [:],
        onProgress: @escaping @Sendable (Double) -> Void
    ) throws -> ConversionSession {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: ffmpegPath)
        p.arguments = ["-nostdin", "-progress", "pipe:1", "-nostats", "-loglevel", "error"]
            + FFmpeg.buildArgs(input: input.path, output: output.path,
                               customizations: customizations, overrides: overrides)
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        let session = ConversionSession(process: p, inputPath: input.path)
        try p.run()
        let handle = out.fileHandleForReading
        Thread.detachNewThread {
            var parser = ProgressParser(totalSeconds: 0)
            while true {
                let data = handle.availableData
                if data.isEmpty { break }
                guard let text = String(data: data, encoding: .utf8) else { continue }
                for line in text.split(separator: "\n") {
                    if let seconds = parser.feed(line: String(line)) {
                        onProgress(seconds)
                    }
                }
            }
        }
        return session
    }
}
