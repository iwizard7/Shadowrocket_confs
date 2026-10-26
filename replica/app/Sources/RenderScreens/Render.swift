import AppKit
import SwiftUI
import PermuteKit

// Headless screen renderer: draws the real views (seed data) to PNG for
// replica-diff, without launching the app or touching the user's screen.
//   swift run RenderScreens <output-dir>
//
// ImageRenderer limits found by probing (see build-log): ScrollView renders
// empty, List/Menu render a placeholder, .onDrop draws a stray backing — so
// rendered MainWindows pass renderMode, which swaps only those containers;
// every card, token and state below them is the shipped code.

@main
struct RenderScreens {
    @MainActor
    static func main() {
        let outDir = CommandLine.arguments.count > 1
            ? CommandLine.arguments[1]
            : FileManager.default.currentDirectoryPath
        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        // S01 — queue: done, running (progress + pause), waiting, error card
        let s01 = MainWindow(model: AppModel.seed(), renderMode: true)
        render("S01_queue.png", s01, size: CGSize(width: 640, height: 740), outDir: outDir)

        // S03 — drop overlay forced visible
        var s03 = MainWindow(model: AppModel.seed(), renderMode: true)
        s03.forcedOverlay = true
        render("S03_drop_overlay.png", s03, size: CGSize(width: 640, height: 740), outDir: outDir)

        // S06 — everything finished (reference: completed grid + reveal)
        let doneModel = AppModel.seed()
        for i in doneModel.files.indices {
            doneModel.files[i].state = .done
            doneModel.files[i].progress = 1
            doneModel.files[i].outputPath = "/Users/you/Media/out_" + doneModel.files[i].sourceName
        }
        let s06 = MainWindow(model: doneModel, renderMode: true)
        render("S06_all_finished.png", s06, size: CGSize(width: 640, height: 740), outDir: outDir)

        // S02 — group customization popover
        let s02Model = AppModel.seed()
        if let group = s02Model.groups.first {
            render("S02_group_popover.png",
                   GroupCustomizationPopover(model: s02Model, group: group)
                    .environment(\.colorScheme, .dark),
                   size: CGSize(width: 256, height: 210), outDir: outDir)
        }

        // S04 — presets
        render("S04_presets.png",
               PresetsSheet(model: AppModel.seed()).environment(\.colorScheme, .dark),
               size: CGSize(width: 460, height: 360), outDir: outDir)

        // S05 — file detail
        let s05Model = AppModel.seed()
        if let file = s05Model.files.first {
            render("S05_file_detail.png",
                   FileDetailSheet(model: s05Model, fileID: file.id).environment(\.colorScheme, .dark),
                   size: CGSize(width: 440, height: 220), outDir: outDir)
        }

        print("rendered into \(outDir)")
    }

    @MainActor
    static func render<V: View>(_ name: String, _ view: V, size: CGSize, outDir: String) {
        let renderer = ImageRenderer(content:
            view
                .frame(width: size.width, height: size.height)
                .environment(\.colorScheme, .dark)
        )
        renderer.scale = 2
        guard let nsImage = renderer.nsImage,
              let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            print("FAILED to render \(name)")
            return
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            print("FAILED to encode \(name)")
            return
        }
        let path = (outDir as NSString).appendingPathComponent(name)
        do {
            try data.write(to: URL(fileURLWithPath: path))
            print("wrote \(path)")
        } catch {
            print("FAILED to write \(name): \(error)")
        }
    }
}
