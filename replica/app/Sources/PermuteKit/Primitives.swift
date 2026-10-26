import SwiftUI

// Primitives — replica/design/components.md translated to SwiftUI.
// Tokens only; a11y labels included.

// MARK: - Buttons

public struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Tokens.Typography.xs.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(height: 28)
            .background(Tokens.Color.accent)
            .foregroundStyle(Tokens.Color.onAccent)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.md))
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.8 : 1)
    }
}

public struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Tokens.Typography.xs.weight(.semibold))
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(configuration.isPressed ? Tokens.Color.border : Tokens.Color.surfaceHeader)
            .foregroundStyle(Tokens.Color.text)
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.sm)
                .stroke(Tokens.Color.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.sm))
            .opacity(enabled ? 1 : 0.4)
    }
}

public struct GhostButtonStyle: ButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Tokens.Typography.xs)
            .foregroundStyle(Tokens.Color.textMuted)
            .frame(width: 24, height: 24)
            .background(configuration.isPressed ? Tokens.Color.surfaceHeader : .clear)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.sm))
    }
}

// MARK: - Progress bar

public struct TokenProgressBar: View {
    var value: Double          // 0...1
    var state: FileState

    public init(value: Double, state: FileState = .running) {
        self.value = value
        self.state = state
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(Tokens.Color.bg)
                Rectangle()
                    .fill(fill)
                    .frame(width: max(2, geo.size.width * value))
            }
        }
        .frame(height: 4)
        .clipShape(Capsule())
        .animation(.easeOut(duration: Tokens.Motion.fast), value: value)
    }

    private var fill: Color {
        switch state {
        case .done: return Tokens.Color.success
        case .error: return Tokens.Color.danger
        case .paused: return Tokens.Color.accent.opacity(0.4)
        default: return Tokens.Color.accent
        }
    }
}

// MARK: - File card (S01/S06)

public struct FileCard: View {
    let file: MediaFile
    var onRemove: () -> Void
    var onTogglePause: () -> Void
    var onReveal: () -> Void

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(file.sourceName)
                    .font(Tokens.Typography.xs.weight(.semibold))
                    .foregroundStyle(Tokens.Color.text)
                    .lineLimit(1)
                Spacer()
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Tokens.Color.textMuted)
                }
                .buttonStyle(GhostButtonStyle())
                .accessibilityLabel("Remove \(file.sourceName) from queue")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Tokens.Color.surfaceHeader)

            metaLine
                .padding(.horizontal, 8)
                .padding(.vertical, 4)

            thumbnail
                .frame(height: 68)
                .frame(maxWidth: .infinity)
                .clipped()

            switch file.state {
            case .running, .paused:
                TokenProgressBar(value: file.progress, state: file.state)
                HStack {
                    Button(action: onTogglePause) {
                        Image(systemName: file.state == .paused ? "play.fill" : "pause.fill")
                            .font(.system(size: 9))
                    }
                    .buttonStyle(GhostButtonStyle())
                    .accessibilityLabel(file.state == .paused ? "Resume \(file.sourceName)" : "Pause \(file.sourceName)")
                    Text(statusText)
                        .font(Tokens.Typography.xs)
                        .foregroundStyle(Tokens.Color.textMuted)
                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Tokens.Color.surfaceHeader)
            case .done:
                HStack {
                    Text("Done").font(Tokens.Typography.xs).foregroundStyle(Tokens.Color.textMuted)
                    Spacer()
                    Button(action: onReveal) {
                        Image(systemName: "magnifyingglass").font(.system(size: 10))
                    }
                    .buttonStyle(GhostButtonStyle())
                    .accessibilityLabel("Reveal \(file.sourceName) in Finder")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Tokens.Color.surfaceHeader)
            case .error:
                Text(file.errorReason ?? "Something went wrong.")
                    .font(Tokens.Typography.xs)
                    .foregroundStyle(Tokens.Color.danger)
                    .lineLimit(2)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Tokens.Color.surfaceHeader)
            case .waiting:
                HStack {
                    Image(systemName: "clock").font(.system(size: 9))
                    Text("Waiting").font(Tokens.Typography.xs)
                    Spacer()
                }
                .foregroundStyle(Tokens.Color.textMuted)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Tokens.Color.surfaceHeader)
            case .canceled:
                EmptyView()
            }
        }
        .background(Tokens.Color.surface)
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.sm)
            .stroke(file.state == .error ? Tokens.Color.danger : Tokens.Color.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.sm))
        .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
        .opacity(file.state == .waiting ? 0.75 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(file.sourceName), \(file.mediaType.displayTitle), \(statusText)")
    }

    private var metaLine: some View {
        Text(metaText)
            .font(Tokens.Typography.xs)
            .foregroundStyle(Tokens.Color.textMuted)
            .lineLimit(1)
    }

    private var thumbnail: some View {
        ZStack {
            Rectangle().fill(Tokens.Color.surface.opacity(0.6))
            if file.state == .done {
                ZStack {
                    Circle().fill(Tokens.Color.text)
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Tokens.Color.bg)
                }
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
            } else if file.mediaType == .image {
                Image(systemName: "photo").font(.system(size: 20))
                    .foregroundStyle(Tokens.Color.textMuted)
            } else {
                Image(systemName: file.mediaType == .audio ? "waveform" : "film")
                    .font(.system(size: 20))
                    .foregroundStyle(Tokens.Color.textMuted)
            }
        }
    }

    private var metaText: String {
        switch file.mediaType {
        case .video: return "Video · \(file.sourceName)"
        case .audio: return "Audio · \(file.sourceName)"
        case .image: return "Image · \(file.sourceName)"
        case .auto, .unknown: return "File · \(file.sourceName)"
        }
    }

    private var statusText: String {
        switch file.state {
        case .running:
            let pct = Int(file.progress * 100)
            if let eta = file.etaSeconds {
                return "\(pct)% · about \(eta.formatted())s left"
            }
            return "\(pct)%"
        case .paused: return "Paused · \(Int(file.progress * 100))%"
        case .waiting: return "Waiting"
        case .done: return "Done"
        case .error: return file.errorReason ?? "Error"
        case .canceled: return "Canceled"
        }
    }
}

// MARK: - Group header (S01, popover anchor S02)

public struct GroupHeaderView: View {
    let group: Group
    var count: Int
    var onGear: () -> Void

    public var body: some View {
        HStack(spacing: 6) {
            Text(group.name)
                .font(Tokens.Typography.sm.weight(.semibold))
                .foregroundStyle(Tokens.Color.text)
            Text("—").foregroundStyle(Tokens.Color.textMuted)
            HStack(spacing: 4) {
                Text(group.outputFormat.uppercased())
                    .font(Tokens.Typography.xs)
                Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.sm)
                .stroke(Tokens.Color.borderInput, lineWidth: 1))
            .foregroundStyle(Tokens.Color.text)
            .accessibilityLabel("Output format \(group.outputFormat), change")

            Spacer()
            Text("\(count)")
                .font(Tokens.Typography.xs)
                .foregroundStyle(Tokens.Color.textMuted)
            Button(action: onGear) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Tokens.Color.textMuted)
            }
            .buttonStyle(GhostButtonStyle())
            .accessibilityLabel("Settings for \(group.name) group")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Tokens.Color.surfaceHeader)
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.sm))
    }
}

// MARK: - Empty state

public struct EmptyStateView: View {
    let icon: String
    let text: String

    public init(icon: String, text: String) {
        self.icon = icon
        self.text = text
    }

    public var body: some View {
        VStack(spacing: Tokens.Space.s2) {
            Image(systemName: icon)
                .font(.system(size: 26))
                .foregroundStyle(Tokens.Color.textMuted.opacity(0.7))
            Text(text)
                .font(Tokens.Typography.sm)
                .foregroundStyle(Tokens.Color.textMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Tokens.Space.s8)
        .accessibilityElement(children: .combine)
    }
}
