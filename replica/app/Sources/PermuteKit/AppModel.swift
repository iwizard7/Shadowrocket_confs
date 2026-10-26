import Foundation
import AppKit

// The app's single source of truth: data layer + conversion scheduler.
// Data functions mirror replica/architecture.md's API table.
// Persistence is the in-memory store for now (same signatures a SQLite
// store will implement — see schema.sql).

@MainActor
public final class AppModel: ObservableObject {

    @Published public var groups: [Group]
    @Published public var files: [MediaFile]
    @Published public var customizations: [Customization]
    @Published public var presets: [Preset]
    @Published public var history: [HistoryEntry]
    @Published public var isDropTargeted = false
    @Published public var notice: String?

    private var sessions: [UUID: ConversionSession] = [:]
    private var durations: [UUID: Double] = [:]
    private var startedAt: [UUID: Date] = [:]
    private var reservedOutputs: Set<String> = []
    private var canceledIDs: Set<UUID> = []
    /// Seed-only fixtures: shown in the shell, never actually converted.
    private var demoIDs: Set<UUID> = []
    public let maxConcurrent = 2

    public init(groups: [Group] = [], files: [MediaFile] = [],
                customizations: [Customization] = [], presets: [Preset] = [],
                history: [HistoryEntry] = []) {
        self.groups = groups
        self.files = files
        self.customizations = customizations
        self.presets = presets
        self.history = history
    }

    // MARK: - Queries

    public func files(in groupID: UUID) -> [MediaFile] {
        files.filter { $0.groupID == groupID }
    }

    public var runningCount: Int {
        files.filter { $0.state == .running || $0.state == .paused }.count
    }

    public var doneCount: Int {
        files.filter { $0.state == .done }.count
    }

    public var globalProgress: Double {
        let active = files.filter { [.running, .paused, .done].contains($0.state) }
        guard !active.isEmpty else { return 0 }
        return active.map { $0.state == .done ? 1.0 : $0.progress }.reduce(0, +) / Double(active.count)
    }

    public func group(_ id: UUID) -> Group? { groups.first { $0.id == id } }

    public func customizations(for groupID: UUID) -> [Customization] {
        customizations.filter { $0.groupID == groupID }.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    // MARK: - Queue.add (F01/F02/F04)

    public func add(paths: [String], to target: MediaType) {
        for path in paths {
            let type = MediaClassify.type(ofPath: path)
            guard let group = resolvedGroup(for: target, type: type) else {
                notice = "Can't add \"\((path as NSString).lastPathComponent)\" — unsupported file type."
                continue
            }
            let file = MediaFile(groupID: group.id, sourcePath: path, mediaType: type)
            if target != .auto && type != target {
                files.append(annotated(file, reason: "Wrong type for the \(group.name) group."))
            } else {
                files.append(file)
            }
        }
        pump()
    }

    private func annotated(_ file: MediaFile, reason: String) -> MediaFile {
        var f = file
        f.state = .error
        f.errorReason = reason
        return f
    }

    /// Explicit target uses (or creates) its typed group; automatic routes by
    /// classification, keeping a per-type group when one exists.
    private func resolvedGroup(for target: MediaType, type: MediaType) -> Group? {
        if target != .auto {
            if let g = groups.first(where: { $0.mediaType == target }) { return g }
            let g = Group(name: target.displayTitle, mediaType: target,
                          outputFormat: defaultFormat(for: target),
                          sortOrder: groups.count)
            groups.append(g)
            return g
        }
        guard type != .unknown else { return nil }
        if let g = groups.first(where: { $0.mediaType == type }) { return g }
        let g = Group(name: type.displayTitle, mediaType: type,
                      outputFormat: defaultFormat(for: type), sortOrder: groups.count)
        groups.append(g)
        return g
    }

    public func defaultFormat(for type: MediaType) -> String {
        switch type {
        case .video: return "mp4"
        case .audio: return "mp3"
        case .image: return "png"
        default: return "mp4"
        }
    }

    // MARK: - Group.* (F02/F04)

    @discardableResult
    public func createGroup(name: String? = nil, mediaType: MediaType = .auto,
                            outputFormat: String? = nil) -> Group {
        let g = Group(name: name ?? mediaType.displayTitle,
                      mediaType: mediaType,
                      outputFormat: outputFormat ?? defaultFormat(for: mediaType),
                      sortOrder: groups.count)
        groups.append(g)
        return g
    }

    public func deleteGroup(_ id: UUID) {
        groups.removeAll { $0.id == id }
        files.removeAll { $0.groupID == id }
        customizations.removeAll { $0.groupID == id }
    }

    public func applyCustomization(_ kind: Customization.Kind, to groupID: UUID,
                                   params: [String: String] = [:]) {
        if let existing = customizations.first(where: { $0.groupID == groupID && $0.kind == kind }) {
            customizations.removeAll { $0.id == existing.id }
        } else {
            customizations.append(Customization(groupID: groupID, kind: kind, params: params))
        }
    }

    public func hasCustomization(_ kind: Customization.Kind, for groupID: UUID) -> Bool {
        customizations.contains { $0.groupID == groupID && $0.kind == kind }
    }

    // MARK: - Presets (F03)

    /// Copies a preset's settings onto a group — by value, so deleting the
    /// preset later cannot change what the group does.
    public func applyPreset(_ preset: Preset, to groupID: UUID) {
        guard let i = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[i].outputFormat = preset.format
        if let size = preset.params["size"] {
            applyCustomization(.restrictSize, to: groupID, params: ["size": size])
        }
    }

    /// Applies a preset to a single file (S05): the file's override wins over
    /// the group for this conversion only.
    public func applyPreset(_ preset: Preset, toFile fileID: UUID) {
        setOverride(fileID: fileID, key: "format", value: preset.format)
    }

    // MARK: - Queue controls (S01)

    public func pauseOrResume(fileID: UUID) {
        guard let i = files.firstIndex(where: { $0.id == fileID }) else { return }
        switch files[i].state {
        case .running:
            sessions[fileID]?.pause()
            files[i].state = .paused
        case .paused:
            sessions[fileID]?.resume()
            files[i].state = .running
            startedAt[fileID] = Date()
        default: break
        }
    }

    public func cancel(fileID: UUID) {
        canceledIDs.insert(fileID)
        sessions[fileID]?.cancel()
        if let i = files.firstIndex(where: { $0.id == fileID }) {
            files[i].state = .canceled
            files[i].progress = 0
        }
        sessions[fileID] = nil
        pump()
    }

    public func remove(fileID: UUID) {
        cancel(fileID: fileID)
        files.removeAll { $0.id == fileID }
        durations[fileID] = nil
        startedAt[fileID] = nil
    }

    public func clearFinished() {
        files.removeAll { $0.state == .done || $0.state == .canceled }
    }

    public func setOverride(fileID: UUID, key: String, value: String?) {
        guard let i = files.firstIndex(where: { $0.id == fileID }) else { return }
        if let value { files[i].overrides[key] = value } else { files[i].overrides.removeValue(forKey: key) }
    }

    public func reveal(fileID: UUID) {
        guard let path = files.first(where: { $0.id == fileID })?.outputPath else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    // MARK: - ConversionRunner

    /// Starts waiting files while slots are free.
    public func pump() {
        guard let ffmpeg = FFmpeg.locate() else {
            if files.contains(where: { $0.state == .waiting }) {
                notice = EngineError.noFFmpeg.errorDescription
            }
            return
        }
        while runningCount < maxConcurrent,
              let idx = files.firstIndex(where: { $0.state == .waiting && !demoIDs.contains($0.id) }) {
            start(files[idx].id, ffmpegPath: ffmpeg)
        }
    }

    private func start(_ fileID: UUID, ffmpegPath: String) {
        guard let i = files.firstIndex(where: { $0.id == fileID }),
              let group = group(files[i].groupID) else { return }
        let source = files[i].sourcePath
        guard FileManager.default.fileExists(atPath: source) else {
            files[i].state = .error
            files[i].errorReason = EngineError.unreadableSource.errorDescription
            return
        }
        guard hasSpace(for: source) else {
            files[i].state = .error
            files[i].errorReason = EngineError.noSpace.errorDescription
            return
        }

        files[i].state = .running
        files[i].progress = 0
        startedAt[fileID] = Date()
        let mediaType = files[i].mediaType
        let formatOverride = files[i].overrides["format"]

        Task {
            var total = 0.0
            if mediaType != .image {
                // Stills report no duration; probing one would fail the whole
                // conversion before ffmpeg runs (BUG-002). Images convert frame
                // by frame — progress simply jumps 0 → done.
                do {
                    total = try await Task.detached(priority: .userInitiated) {
                        try FFmpeg.duration(of: URL(fileURLWithPath: source))
                    }.value
                } catch {
                    self.fail(fileID, error)
                    return
                }
            }
            self.durations[fileID] = total

            let taken = self.reservedOutputs.union(self.diskEntries(for: source))
            // Per-file override wins over the group format (BUG-001).
            let format = formatOverride ?? group.outputFormat
            let outPath = OutputNaming.outputPath(source: source, format: format, taken: taken)
            self.reservedOutputs.insert(outPath)

            let session: ConversionSession
            do {
                session = try ConversionSession.launch(
                    ffmpegPath: ffmpegPath,
                    input: URL(fileURLWithPath: source),
                    output: URL(fileURLWithPath: outPath),
                    customizations: self.customizations(for: group.id),
                    onProgress: { [weak self] seconds in
                        Task { @MainActor in self?.progress(fileID, completed: seconds, total: total) }
                    }
                )
            } catch {
                self.fail(fileID, error)
                return
            }
            self.sessions[fileID] = session
            if self.canceledIDs.contains(fileID) {
                // Cancelled while probing: kill it now — finish() below still
                // runs on exit and cleans up reservation/output (BUG-004).
                session.cancel()
            }

            Task.detached(priority: .userInitiated) {
                session.process.waitUntilExit()
                await MainActor.run { self.finish(fileID, session: session, outputPath: outPath) }
            }
        }
    }

    private func progress(_ fileID: UUID, completed: Double, total: Double) {
        guard let i = files.firstIndex(where: { $0.id == fileID }),
              files[i].state == .running || files[i].state == .paused else { return }
        let frac = ProgressParser(totalSeconds: total).fraction(completed: completed)
        files[i].progress = frac
        if let started = startedAt[fileID], frac > 0.02 {
            let elapsed = Date().timeIntervalSince(started)
            let rate = max(completed, 0.001) / elapsed
            let eta = (total - completed) / rate
            files[i].etaSeconds = eta > 0 && eta < 86_400 ? Int(eta) : nil
        }
    }

    private func finish(_ fileID: UUID, session: ConversionSession, outputPath: String) {
        sessions[fileID] = nil
        startedAt[fileID] = nil
        // Cleanup must run even if the card was already removed from the queue:
        // free the name reservation and never leave a cancelled output on disk.
        let wasCanceled = canceledIDs.remove(fileID) != nil
        if wasCanceled {
            reservedOutputs.remove(outputPath)
            try? FileManager.default.removeItem(atPath: outputPath)
        }
        guard let i = files.firstIndex(where: { $0.id == fileID }) else { return }
        defer { pump() }
        if wasCanceled {
            return
        }
        if session.process.terminationStatus == 0,
           FileManager.default.fileExists(atPath: outputPath) {
            files[i].state = .done
            files[i].progress = 1
            files[i].outputPath = outputPath
            history.insert(HistoryEntry(sourcePath: files[i].sourcePath, outputPath: outputPath), at: 0)
        } else {
            files[i].state = .error
            files[i].errorReason = "Conversion failed — the source may use an unsupported codec."
            reservedOutputs.remove(outputPath)
        }
    }

    private func fail(_ fileID: UUID, _ error: Error) {
        guard let i = files.firstIndex(where: { $0.id == fileID }) else { return }
        files[i].state = .error
        files[i].errorReason = error.localizedDescription
        pump()
    }

    private func hasSpace(for source: String) -> Bool {
        let dir = (source as NSString).deletingLastPathComponent
        let attrs = (try? FileManager.default.attributesOfFileSystem(forPath: dir)) ?? [:]
        if let free = attrs[.systemFreeSize] as? Int64 {
            let size = ((try? FileManager.default.attributesOfItem(atPath: source))?[.size] as? Int64) ?? 0
            return free > size + 200_000_000
        }
        return true
    }

    private func diskEntries(for source: String) -> Set<String> {
        let dir = (source as NSString).deletingLastPathComponent
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
        let base = (dir as NSString)
        return Set(names.map { base.appendingPathComponent($0) })
    }

    // MARK: - Seed (shell data for empty app / screen renders)

    public static func seed() -> AppModel {
        let video = Group(name: "Video", mediaType: .video, outputFormat: "mp4", sortOrder: 0)
        let images = Group(name: "Images", mediaType: .image, outputFormat: "png", sortOrder: 1)
        let samples: [(String, MediaType, UUID, FileState, Double)] = [
            ("Lumberjack.mp4", .video, video.id, .done, 1),
            ("Cat.mkv", .video, video.id, .done, 1),
            ("Skiing.mov", .video, video.id, .running, 0.62),
            ("Yacht.avi", .video, video.id, .waiting, 0),
            ("Autumn.jpg", .image, images.id, .waiting, 0),
            ("Hiking.jpeg", .image, images.id, .waiting, 0),
        ]
        let files = samples.map { name, type, gid, state, frac in
            MediaFile(groupID: gid, sourcePath: "/Users/you/Media/\(name)", mediaType: type,
                      state: state, progress: frac)
        }
        let presets = [
            Preset(name: "MP4 · H264", category: "Video", mediaType: .video, format: "mp4", isBuiltin: true),
            Preset(name: "MP3", category: "Audio", mediaType: .audio, format: "mp3", isBuiltin: true),
            Preset(name: "PNG", category: "Images", mediaType: .image, format: "png", isBuiltin: true),
        ]
        let model = AppModel(groups: [video, images], files: files, presets: presets)
        model.demoIDs = Set(files.map(\.id))
        model.history = [
            HistoryEntry(sourcePath: "/Users/you/Media/Winry.mp4",
                         outputPath: "/Users/you/Media/Winry 2.mp4"),
        ]
        return model
    }
}

extension MediaType {
    public var displayTitle: String {
        switch self {
        case .auto: return "Automatic"
        case .video: return "Video"
        case .audio: return "Audio"
        case .image: return "Images"
        case .unknown: return "Other"
        }
    }
}
