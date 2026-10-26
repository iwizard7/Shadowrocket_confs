import SwiftUI

// Secondary surfaces: S02 popover, S04 presets, S05 file detail, history, settings.
// Presets/S05 are thin on purpose — see build-log.

// MARK: - S02 group customization popover

/// Pure-SwiftUI inline format dropdown (no native Menu: ImageRenderer seam).
public struct FormatDropdownRow: View {
    let current: String
    let formats: [String]
    var title = "Output format"
    let onPick: (String) -> Void
    @StateObject private var expanded = ObservableBox(false)

    public init(current: String, formats: [String], title: String = "Output format",
                onPick: @escaping (String) -> Void) {
        self.current = current
        self.formats = formats
        self.title = title
        self.onPick = onPick
    }

    public var body: some View {
        VStack(spacing: 0) {
            Button {
                expanded.value.toggle()
            } label: {
                HStack {
                    Text(title)
                    Spacer()
                    Text(current.uppercased())
                        .foregroundStyle(Tokens.Color.textMuted)
                    Image(systemName: expanded.value ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Tokens.Color.textMuted)
                }
                .font(Tokens.Typography.sm)
                .foregroundStyle(Tokens.Color.text)
                .padding(.horizontal, 8)
                .frame(height: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title), currently \(current), expand")
            .accessibilityValue(expanded.value ? "expanded" : "collapsed")

            if expanded.value {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 4),
                                     GridItem(.flexible(), spacing: 4)],
                          spacing: 2) {
                    ForEach(formats, id: \.self) { f in
                        Button {
                            onPick(f)
                            expanded.value = false
                        } label: {
                            HStack(spacing: 4) {
                                if f == current {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(Tokens.Color.accent)
                                }
                                Text(f.uppercased())
                                    .font(Tokens.Typography.xs)
                            }
                            .foregroundStyle(Tokens.Color.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Set format to \(f)")
                    }
                }
                .padding(8)
                .background(Tokens.Color.surface)
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.sm))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.sm)
                    .stroke(Tokens.Color.border, lineWidth: 1))
            }
        }
    }
}

public struct GroupCustomizationPopover: View {
    @ObservedObject var model: AppModel
    let group: Group

    public init(model: AppModel, group: Group) {
        self.model = model
        self.group = group
    }

    private let formats = ["mp4", "mov", "mkv", "webm", "m4v",
                           "mp3", "aac", "wav", "flac", "ogg",
                           "png", "jpg", "webp", "gif", "tiff"]

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FormatDropdownRow(current: group.outputFormat, formats: formats) { f in
                if let i = model.groups.firstIndex(where: { $0.id == group.id }) {
                    model.groups[i].outputFormat = f
                }
            }
            .padding(.horizontal, 8)

            Divider().overlay(Tokens.Color.border)

            toggleRow("Stitch together", kind: .stitch, params: ["order": "name"])
            toggleRow("Restrict size", kind: .restrictSize, params: ["size": "1280:-2"])

            Divider().overlay(Tokens.Color.border)

            // F03: apply a saved preset to this group.
            let matching = model.presets.filter {
                group.mediaType == .auto || $0.mediaType == group.mediaType
            }
            if !matching.isEmpty {
                Text("Presets")
                    .font(Tokens.Typography.xs)
                    .foregroundStyle(Tokens.Color.textMuted)
                    .padding(.horizontal, 8)
                    .padding(.top, 5)
                ForEach(matching) { preset in
                    presetRow(preset)
                }
                Divider().overlay(Tokens.Color.border)
            }

            Button("Remove all files") {
                model.files.removeAll { $0.groupID == group.id }
            }
            .foregroundStyle(Tokens.Color.danger)
            .font(Tokens.Typography.sm)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.clear)
            .buttonStyle(.plain)
            .accessibilityLabel("Remove all files from \(group.name)")
        }
        .padding(.vertical, 4)
        .frame(width: 240)
        .background(Tokens.Color.surfaceHeader)
        .foregroundStyle(Tokens.Color.text)
        .accessibilityLabel("Group settings for \(group.name)")
    }

    private func toggleRow(_ title: String, kind: Customization.Kind,
                           params: [String: String]) -> some View {
        Button {
            model.applyCustomization(kind, to: group.id,
                                     params: model.hasCustomization(kind, for: group.id) ? [:] : params)
        } label: {
            HStack {
                Image(systemName: model.hasCustomization(kind, for: group.id)
                      ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(model.hasCustomization(kind, for: group.id)
                                     ? Tokens.Color.accent : Tokens.Color.textMuted)
                Text(title)
                Spacer()
            }
            .font(Tokens.Typography.sm)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(model.hasCustomization(kind, for: group.id) ? .isSelected : [])
    }

    private func presetRow(_ preset: Preset) -> some View {
        Button {
            model.applyPreset(preset, to: group.id)
        } label: {
            HStack(spacing: 6) {
                if group.outputFormat == preset.format {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Tokens.Color.accent)
                } else {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 9))
                        .foregroundStyle(Tokens.Color.textMuted)
                }
                Text(preset.name)
                Spacer()
                Text(preset.format.uppercased())
                    .font(Tokens.Typography.xs)
                    .foregroundStyle(Tokens.Color.textMuted)
            }
            .font(Tokens.Typography.sm)
            .padding(.horizontal, 8)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Apply preset \(preset.name) to \(group.name), format \(preset.format)")
    }
}

// MARK: - S04 presets

public struct PresetsSheet: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Presets")
                    .font(Tokens.Typography.lg)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    model.presets.append(Preset(name: "Custom \(model.presets.count + 1)",
                                                mediaType: .video, format: "mp4"))
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(GhostButtonStyle())
                .accessibilityLabel("Add preset")
                Button("Done") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle())
            }
            .padding(Tokens.Space.s3)

            Divider().overlay(Tokens.Color.border)

            if model.presets.isEmpty {
                EmptyStateView(icon: "slider.horizontal.3",
                               text: "No presets yet — use + to save one.")
            } else {
                // Plain VStack: ImageRenderer can't draw ScrollView (build-log),
                // and presets fit without scrolling.
                VStack(spacing: 0) {
                    ForEach(model.presets) { preset in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.name)
                                        .font(Tokens.Typography.sm)
                                        .foregroundStyle(Tokens.Color.text)
                                    Text("\(preset.category.uppercased()) · \(preset.format.uppercased())")
                                        .font(Tokens.Typography.xs)
                                        .foregroundStyle(Tokens.Color.textMuted)
                                }
                                Spacer()
                                if preset.isBuiltin {
                                    Text("built in")
                                        .font(Tokens.Typography.xs)
                                        .foregroundStyle(Tokens.Color.textMuted)
                                        .accessibilityLabel("built in, cannot delete")
                                } else {
                                    Button {
                                        model.presets.removeAll { $0.id == preset.id }
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(GhostButtonStyle())
                                    .accessibilityLabel("Delete preset \(preset.name)")
                                }
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, Tokens.Space.s3)
                            .contentShape(Rectangle())
                            Divider().overlay(Tokens.Color.border)
                        }
                }
            }
        }
        .frame(width: 460, height: 360, alignment: .top)
        .background(Tokens.Color.bg)
    }
}

// MARK: - History

public struct HistorySheet: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("History").font(Tokens.Typography.lg)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(PrimaryButtonStyle())
            }
            .padding(Tokens.Space.s3)
            Divider().overlay(Tokens.Color.border)
            if model.history.isEmpty {
                EmptyStateView(icon: "clock", text: "Nothing converted yet.")
            } else {
                // Plain VStack (ImageRenderer can't draw ScrollView — build-log).
                VStack(spacing: 0) {
                    ForEach(model.history) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text((entry.outputPath as NSString).lastPathComponent)
                                        .font(Tokens.Typography.sm)
                                        .foregroundStyle(Tokens.Color.text)
                                    Text("from \((entry.sourcePath as NSString).lastPathComponent) · \(entry.finishedAt.formatted(date: .abbreviated, time: .shortened))")
                                        .font(Tokens.Typography.xs)
                                        .foregroundStyle(Tokens.Color.textMuted)
                                }
                                Spacer()
                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.outputPath)])
                                } label: {
                                    Image(systemName: "magnifyingglass")
                                }
                                .buttonStyle(GhostButtonStyle())
                                .accessibilityLabel("Reveal \((entry.outputPath as NSString).lastPathComponent) in Finder")
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, Tokens.Space.s3)
                            .contentShape(Rectangle())
                            Divider().overlay(Tokens.Color.border)
                        }
                }
            }
        }
        .frame(width: 520, height: 380, alignment: .top)
        .background(Tokens.Color.bg)
    }
}

// MARK: - Settings (shell stub)

public struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s3) {
            HStack {
                Text("Settings").font(Tokens.Typography.lg)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(PrimaryButtonStyle())
            }
            GroupBox {
                HStack {
                    Text("Converter")
                        .font(Tokens.Typography.sm)
                    Spacer()
                    if let path = FFmpeg.locate() {
                        Label(path, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Tokens.Color.success)
                            .font(Tokens.Typography.xs)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else {
                        Label("Not found", systemImage: "xmark.circle.fill")
                            .foregroundStyle(Tokens.Color.danger)
                            .font(Tokens.Typography.xs)
                    }
                }
            }
            Text("Output files are written next to their source, renamed on name clashes.")
                .font(Tokens.Typography.xs)
                .foregroundStyle(Tokens.Color.textMuted)
            Spacer()
        }
        .padding(Tokens.Space.s4)
        .frame(width: 460, height: 240)
        .background(Tokens.Color.bg)
    }
}

// MARK: - S05 file detail (thin: per-file format override)

public struct FileDetailSheet: View {
    @ObservedObject var model: AppModel
    let fileID: UUID
    @Environment(\.dismiss) private var dismiss

    public init(model: AppModel, fileID: UUID) {
        self.model = model
        self.fileID = fileID
    }

    public var body: some View {
        let file = model.files.first { $0.id == fileID }
        VStack(alignment: .leading, spacing: Tokens.Space.s3) {
            HStack {
                Text(file?.sourceName ?? "File")
                    .font(Tokens.Typography.lg)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(PrimaryButtonStyle())
            }
            if let file {
                if let group = model.group(file.groupID) {
                    FormatDropdownRow(
                        current: file.overrides["format"] ?? group.outputFormat,
                        formats: ["mp4", "mov", "mkv", "mp3", "wav", "png", "jpg"],
                        title: "Convert to"
                    ) { f in
                        model.setOverride(fileID: file.id, key: "format", value: f)
                    }
                }
                // F03: apply a saved preset to this one file.
                let matching = model.presets.filter { $0.mediaType == file.mediaType }
                if !matching.isEmpty {
                    Text("Presets")
                        .font(Tokens.Typography.xs)
                        .foregroundStyle(Tokens.Color.textMuted)
                    ForEach(matching) { preset in
                        Button {
                            model.applyPreset(preset, toFile: file.id)
                        } label: {
                            HStack {
                                Text(preset.name)
                                Spacer()
                                Text(preset.format.uppercased())
                                    .font(Tokens.Typography.xs)
                                    .foregroundStyle(Tokens.Color.textMuted)
                            }
                            .font(Tokens.Typography.sm)
                            .frame(height: 24)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Apply preset \(preset.name) to \(file.sourceName)")
                    }
                }
                if let out = file.outputPath {
                    HStack {
                        Text(out).font(Tokens.Typography.xs)
                            .foregroundStyle(Tokens.Color.textMuted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button("Reveal") { model.reveal(fileID: file.id) }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                }
                if let reason = file.errorReason {
                    Label(reason, systemImage: "exclamationmark.triangle")
                        .font(Tokens.Typography.xs)
                        .foregroundStyle(Tokens.Color.danger)
                }
            }
            Spacer()
        }
        .padding(Tokens.Space.s4)
        .frame(width: 440, height: 300, alignment: .top)
        .background(Tokens.Color.bg)
    }
}
