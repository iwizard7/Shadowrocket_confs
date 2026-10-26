import SwiftUI
import UniformTypeIdentifiers

// S01 main window: groups + conversion cards + status bar.
// S03 drop overlay, S02 group-customization popover, sheets for S04/S05/history.

public struct MainWindow: View {
    @ObservedObject var model: AppModel
    /// Render seam: force the S03 drop overlay visible for screenshots.
    public var forcedOverlay = false
    /// Render seam: skip AppKit-backed modifiers (drop destinations, ScrollView)
    /// that ImageRenderer can't draw; subviews and layout stay identical.
    public var renderMode = false
    // No @State on this toolchain (SwiftUIMacros plugin absent) — view state
    // lives in an ObservableObject box instead.
    @StateObject private var ui = MainUIState()

    public init(model: AppModel, renderMode: Bool = false) {
        self.model = model
        self.renderMode = renderMode
    }

    public var body: some View {
        windowContent
            .animation(.easeOut(duration: Tokens.Motion.fast), value: ui.dropTargeted)
            .sheet(item: Binding(get: { ui.selectedFile },
                                 set: { ui.selectedFile = $0 })) { file in
                FileDetailSheet(model: model, fileID: file.id)
            }
            .sheet(isPresented: Binding(get: { ui.showPresets },
                                        set: { ui.showPresets = $0 })) { PresetsSheet(model: model) }
            .sheet(isPresented: Binding(get: { ui.showHistory },
                                        set: { ui.showHistory = $0 })) { HistorySheet(model: model) }
            .sheet(isPresented: Binding(get: { ui.showSettings },
                                        set: { ui.showSettings = $0 })) { SettingsSheet() }
            .alert("Heads up",
                   isPresented: Binding(get: { model.notice != nil },
                                        set: { if !$0 { model.notice = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.notice ?? "")
            }
    }

    @ViewBuilder
    private var windowContent: some View {
        let base = ZStack {
            Tokens.Color.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                groupsScroll
                Divider().overlay(Tokens.Color.border)
                statusBar
            }

            if ui.dropTargeted || forcedOverlay {
                dropOverlay
                    .transition(.opacity.animation(.easeOut(duration: Tokens.Motion.fast)))
            }
        }
        .frame(minWidth: 520, minHeight: 420)

        if renderMode {
            base
        } else {
            base.onDrop(of: [.fileURL], isTargeted: Binding(get: { ui.dropTargeted },
                                                             set: { ui.dropTargeted = $0 })) { providers in
                handleDrop(providers, target: .auto)
            }
        }
    }

    // MARK: - S01 content

    @ViewBuilder
    private var groupsScroll: some View {
        let content = VStack(alignment: .leading, spacing: Tokens.Space.s3) {
            if model.groups.isEmpty {
                EmptyStateView(icon: "arrow.down.doc",
                               text: "Drop media here — video, audio or images — to start.")
                    .padding(.top, 60)
            }
            ForEach(model.groups) { group in
                groupSection(group)
            }
        }
        .padding(Tokens.Space.s3)
        .frame(maxWidth: .infinity, alignment: .top)
        .background(Tokens.Color.bg)
        .onTapGesture { ui.gearGroup = nil }

        if renderMode {
            // ImageRenderer can't draw ScrollView — same content, plain container.
            content
        } else {
            ScrollView { content }
        }
    }

    private func groupSection(_ group: Group) -> some View {
        let files = model.files(in: group.id)
        return VStack(alignment: .leading, spacing: 6) {
            GroupHeaderView(group: group, count: files.count) {
                ui.gearGroup = group
            }
            .popover(isPresented: Binding(
                get: { ui.gearGroup?.id == group.id },
                set: { if !$0 { ui.gearGroup = nil } }
            )) {
                GroupCustomizationPopover(model: model, group: group)
            }

            if files.isEmpty {
                Text("Drop files into this group")
                    .font(Tokens.Typography.xs)
                    .foregroundStyle(Tokens.Color.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Tokens.Space.s4)
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.md)
                        .stroke(Tokens.Color.border, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                    .accessibilityLabel("Empty group — drop files here")
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                                     GridItem(.flexible(), spacing: 10)],
                          spacing: 10) {
                    ForEach(files) { file in
                        FileCard(file: file,
                                 onRemove: { model.remove(fileID: file.id) },
                                 onTogglePause: { model.pauseOrResume(fileID: file.id) },
                                 onReveal: { model.reveal(fileID: file.id) })
                            .onTapGesture { ui.selectedFile = file }
                    }
                }
            }

            HStack {
                Text("\(files.count) Conversion\(files.count == 1 ? "" : "s")")
                    .font(Tokens.Typography.xs)
                    .foregroundStyle(Tokens.Color.textMuted)
                Spacer()
                if files.contains(where: { $0.state == .done }) {
                    Button("Clear finished") { model.clearFinished() }
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityLabel("Clear finished conversions")
                }
            }
            .padding(.horizontal, 4)
        }
        .padding(.bottom, Tokens.Space.s2)
    }

    // MARK: - Status bar

    private var statusBar: some View {
        HStack(spacing: Tokens.Space.s3) {
            Text("\(model.files.count) Conversions · \(model.doneCount) Finished")
                .font(Tokens.Typography.xs)
                .foregroundStyle(Tokens.Color.textMuted)
                .accessibilityLabel("\(model.files.count) conversions, \(model.doneCount) finished")

            if model.runningCount > 0 {
                TokenProgressBar(value: model.globalProgress, state: .running)
                    .frame(width: 120)
                Text(etaLabel)
                    .font(Tokens.Typography.xs)
                    .foregroundStyle(Tokens.Color.textMuted)
            }

            Spacer()

            Button { ui.showPresets = true } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .buttonStyle(GhostButtonStyle())
            .accessibilityLabel("Presets")

            Button { ui.showHistory = true } label: {
                Image(systemName: "clock")
            }
            .buttonStyle(GhostButtonStyle())
            .accessibilityLabel("Conversion history")

            Button { ui.showSettings = true } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(GhostButtonStyle())
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, Tokens.Space.s3)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(Tokens.Color.surfaceHeader)
    }

    private var etaLabel: String {
        let etas = model.files.compactMap(\.etaSeconds)
        guard !etas.isEmpty else { return "" }
        let total = etas.max() ?? 0
        return total > 60 ? "~\(total / 60)m left" : "~\(total)s left"
    }

    // MARK: - S03 drop overlay

    private var dropOverlay: some View {
        ZStack {
            Tokens.Color.bg.opacity(0.72)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()
                VStack(spacing: Tokens.Space.s2) {
                    Text("Add to Group")
                        .font(Tokens.Typography.xs.weight(.medium))
                        .foregroundStyle(Tokens.Color.textMuted)
                        .accessibilityAddTraits(.isHeader)
                    ForEach([MediaType.auto, .video, .image, .audio], id: \.self) { target in
                        DropTargetButton(target: target, renderMode: renderMode) { providers in
                            handleDrop(providers, target: target)
                        }
                    }
                    Button("+ Create New Group") {
                        model.createGroup(name: "Group \(model.groups.count + 1)")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                }
                .padding(Tokens.Space.s4)
                .frame(maxWidth: 420)
                .background(Tokens.Color.surfaceHeader.opacity(0.9))
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.lg))
                .shadow(color: .black.opacity(0.55), radius: 24, y: 12)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityLabel("Add to group: Automatic, Video, Images, Audio")
    }

    // MARK: - Drop plumbing

    private func handleDrop(_ providers: [NSItemProvider], target: MediaType) -> Bool {
        return extractPaths(providers) { paths in
            Task { @MainActor in self.model.add(paths: paths, to: target) }
        }
    }

    private func extractPaths(_ providers: [NSItemProvider], then run: @escaping ([String]) -> Void) -> Bool {
        let eligible = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !eligible.isEmpty else { return false }
        var paths: [String] = []
        let pathsLock = NSLock()
        let group = DispatchGroup()
        for p in eligible {
            group.enter()
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL? = {
                    if let u = item as? URL { return u }
                    if let d = item as? Data { return URL(dataRepresentation: d, relativeTo: nil) }
                    if let s = item as? String { return URL(fileURLWithPath: s) }
                    return nil
                }()
                if let u = url, u.isFileURL {
                    pathsLock.lock()
                    paths.append(u.path)
                    pathsLock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            pathsLock.lock()
            let result = paths.sorted()
            pathsLock.unlock()
            run(result)
        }
        return true
    }
}

// MARK: - Drop target button (each button of the overlay accepts its own drop)

struct DropTargetButton: View {
    let target: MediaType
    let onDrop: ([NSItemProvider]) -> Bool
    var renderMode = false
    @StateObject private var targeted = ObservableBox(false)

    private var title: String {
        target == .auto ? "Automatic" : target.displayTitle
    }

    var body: some View {
        let base = Button(title) {}
            .buttonStyle(PlainButtonStyle())
            .font(Tokens.Typography.base.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(targeted.value ? Tokens.Color.accent : Tokens.Color.surfaceHeader)
            .foregroundStyle(targeted.value ? Tokens.Color.onAccent : Tokens.Color.text)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.lg))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.lg)
                .stroke(targeted.value ? Tokens.Color.accent : Tokens.Color.border, lineWidth: 1))
            .accessibilityLabel("\(title) group drop target")

        if renderMode {
            base
        } else {
            base.onDrop(of: [.fileURL],
                        isTargeted: Binding(get: { targeted.value },
                                            set: { targeted.value = $0 })) { providers in
                onDrop(providers)
            }
        }
    }
}

// MARK: - State boxes (no @State on this toolchain)

public final class ObservableBox<T>: ObservableObject {
    @Published public var value: T
    public init(_ value: T) { self.value = value }
}

final class MainUIState: ObservableObject {
    @Published var gearGroup: Group?
    @Published var dropTargeted = false
    @Published var showPresets = false
    @Published var showHistory = false
    @Published var showSettings = false
    @Published var selectedFile: MediaFile?
}
