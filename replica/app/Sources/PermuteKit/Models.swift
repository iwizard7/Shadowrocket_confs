import Foundation

// Data model — mirror of replica/schema.sql (recon: Group, MediaFile,
// Customization, Preset, HistoryEntry, Schedule).

public enum MediaType: String, Codable, CaseIterable, Sendable {
    case auto, video, audio, image, unknown
}

public enum FileState: String, Codable, Sendable {
    case waiting, running, paused, done, error, canceled
}

public struct Group: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var mediaType: MediaType
    public var outputFormat: String
    public var sortOrder: Int
    public var autoStart: Bool

    public init(id: UUID = UUID(), name: String, mediaType: MediaType = .auto,
                outputFormat: String, sortOrder: Int = 0, autoStart: Bool = true) {
        self.id = id
        self.name = name
        self.mediaType = mediaType
        self.outputFormat = outputFormat
        self.sortOrder = sortOrder
        self.autoStart = autoStart
    }
}

public struct MediaFile: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var groupID: UUID
    public var sourcePath: String
    public var sourceName: String
    public var mediaType: MediaType
    public var state: FileState
    public var progress: Double        // 0...1
    public var etaSeconds: Int?
    public var errorReason: String?
    public var overrides: [String: String]
    public var outputPath: String?

    public init(id: UUID = UUID(), groupID: UUID, sourcePath: String, mediaType: MediaType,
                state: FileState = .waiting, progress: Double = 0, etaSeconds: Int? = nil,
                errorReason: String? = nil, overrides: [String: String] = [:],
                outputPath: String? = nil) {
        self.id = id
        self.groupID = groupID
        self.sourcePath = sourcePath
        self.sourceName = (sourcePath as NSString).lastPathComponent
        self.mediaType = mediaType
        self.state = state
        self.progress = progress
        self.etaSeconds = etaSeconds
        self.errorReason = errorReason
        self.overrides = overrides
        self.outputPath = outputPath
    }
}

public struct Customization: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable { case stitch, restrictSize, crop, trim }
    public let id: UUID
    public var groupID: UUID
    public var kind: Kind
    public var params: [String: String]

    public init(id: UUID = UUID(), groupID: UUID, kind: Kind, params: [String: String] = [:]) {
        self.id = id
        self.groupID = groupID
        self.kind = kind
        self.params = params
    }
}

public struct Preset: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var category: String
    public var mediaType: MediaType
    public var format: String
    public var params: [String: String]
    public var isBuiltin: Bool

    public init(id: UUID = UUID(), name: String, category: String = "Custom",
                mediaType: MediaType, format: String,
                params: [String: String] = [:], isBuiltin: Bool = false) {
        self.id = id
        self.name = name
        self.category = category
        self.mediaType = mediaType
        self.format = format
        self.params = params
        self.isBuiltin = isBuiltin
    }
}

public struct HistoryEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var sourcePath: String
    public var outputPath: String
    public var finishedAt: Date

    public init(id: UUID = UUID(), sourcePath: String, outputPath: String, finishedAt: Date = Date()) {
        self.id = id
        self.sourcePath = sourcePath
        self.outputPath = outputPath
        self.finishedAt = finishedAt
    }
}

// MARK: - Classification & naming helpers (pure functions, unit-tested)

public enum MediaClassify {
    static let video: Set<String> = ["mp4", "mov", "mkv", "avi", "webm", "m4v", "mpg", "mpeg", "wmv", "flv", "ts"]
    static let audio: Set<String> = ["mp3", "aac", "m4a", "wav", "flac", "ogg", "opus", "aiff", "wma", "caf"]
    static let image: Set<String> = ["jpg", "jpeg", "png", "gif", "webp", "tiff", "tif", "bmp", "heic", "avif"]

    public static func type(ofPath path: String) -> MediaType {
        let ext = (path as NSString).pathExtension.lowercased()
        if video.contains(ext) { return .video }
        if audio.contains(ext) { return .audio }
        if image.contains(ext) { return .image }
        return .unknown
    }

    /// Which of the four drop targets (automatic + 3 kinds) can take this path.
    public static func accepts(target: MediaType, path: String) -> Bool {
        let t = type(ofPath: path)
        if target == .auto { return t != .unknown }
        return t == target
    }
}

public enum OutputNaming {
    /// Destination path for a conversion: `<stem>.<format>` next to the source,
    /// renamed to `name 2.ext`, `name 3.ext`… on collision — never overwritten.
    public static func outputPath(source: String, format: String, taken: Set<String>) -> String {
        let dir = (source as NSString).deletingLastPathComponent
        let stem = (source as NSString).deletingPathExtension
        let baseName = (stem as NSString).lastPathComponent
        let dirPath = (stem as NSString).deletingLastPathComponent
        var candidate = (dirPath as NSString).appendingPathComponent("\(baseName).\(format)")
        // Same-path overwrite of the source itself also counts as taken.
        var n = 2
        while taken.contains(candidate) || candidate == source {
            candidate = (dirPath as NSString).appendingPathComponent("\(baseName) \(n).\(format)")
            n += 1
        }
        _ = dir
        return candidate
    }
}
