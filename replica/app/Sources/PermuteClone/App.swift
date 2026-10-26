import SwiftUI
import AppKit
import PermuteKit

@main
struct PermuteCloneApp: App {
    @StateObject private var model = AppModel.seed()

    var body: some Scene {
        WindowGroup("Media Converter") {
            MainWindow(model: model)
                .background(Tokens.Color.bg)
                .frame(minWidth: 560, idealWidth: 640, minHeight: 460, idealHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Files…") { addFilesViaPanel() }
                    .keyboardShortcut("o")
            }
            CommandGroup(after: .newItem) {
                Button("Clear Finished") { model.clearFinished() }
                    .keyboardShortcut("k")
            }
        }
    }

    private func addFilesViaPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "Pick media files to convert"
        panel.prompt = "Add"
        if panel.runModal() == .OK {
            let paths = panel.urls.map(\.path)
            Task { @MainActor in model.add(paths: paths, to: .auto) }
        }
    }
}
