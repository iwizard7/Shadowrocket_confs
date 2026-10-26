import Foundation
import Testing
@testable import PermuteKit

@Suite("Engine")
struct EngineTests {

    // buildArgs: deterministic reduction of group format + customizations (architecture "parts that bite")
    @Test func plainArgs() {
        let args = FFmpeg.buildArgs(input: "/in/a.mov", output: "/out/a.mp4")
        #expect(args.first == "-y")
        #expect(args.last == "/out/a.mp4")
        #expect(!args.contains("-vf"))
    }

    @Test func sizeFromCustomizationAndOverrideWins() {
        let cust = [Customization(groupID: UUID(), kind: .restrictSize, params: ["size": "640:-2"])]
        var args = FFmpeg.buildArgs(input: "/in/a.mov", output: "/out/a.mp4", customizations: cust)
        #expect(args[args.firstIndex(of: "-vf")! + 1] == "scale=640:-2")

        args = FFmpeg.buildArgs(input: "/in/a.mov", output: "/out/a.mp4", customizations: cust,
                                overrides: ["size": "1920:-2"])
        #expect(args[args.firstIndex(of: "-vf")! + 1] == "scale=1920:-2")
    }

    @Test func trimSeeksAroundInputFlag() {
        let cust = [Customization(groupID: UUID(), kind: .trim, params: ["start": "00:00:05", "end": "00:00:10"])]
        let args = FFmpeg.buildArgs(input: "/in/a.mov", output: "/out/a.mp4", customizations: cust)
        #expect(args[args.firstIndex(of: "-ss")! + 1] == "00:00:05")
        #expect(args[args.firstIndex(of: "-to")! + 1] == "00:00:10")
        // fast seek must precede -i, accurate seek must follow it
        #expect(args.firstIndex(of: "-ss")! < args.firstIndex(of: "-i")!)
        #expect(args.firstIndex(of: "-to")! > args.firstIndex(of: "-i")!)
    }

    // ProgressParser: `-progress pipe:1` key=value lines
    @Test func progressMicroseconds() {
        var p = ProgressParser(totalSeconds: 100)
        #expect(p.feed(line: "out_time_us=50000000") == 50)
        #expect(p.fraction(completed: 50) == 0.5)
    }

    @Test func progressClockAndJunk() {
        var p = ProgressParser(totalSeconds: 3660)
        #expect(p.feed(line: "out_time=00:01:00.000000") == 60)
        #expect(p.feed(line: "frame=12") == nil)
        #expect(p.fraction(completed: 9999) == 1.0, "fraction clamps to 1")
    }

    // OutputNaming: collision rename, never overwrite source
    @Test func outputCollisionRenames() {
        let taken: Set<String> = ["/m/cat.mp4"]
        let out = OutputNaming.outputPath(source: "/m/cat.mov", format: "mp4", taken: taken)
        #expect(out == "/m/cat 2.mp4")
        let out3 = OutputNaming.outputPath(source: "/m/cat.mov", format: "mp4",
                                           taken: taken.union(["/m/cat 2.mp4"]))
        #expect(out3 == "/m/cat 3.mp4")
    }

    @Test func outputNeverOverwritesSource() {
        let out = OutputNaming.outputPath(source: "/m/cat.mp4", format: "mp4", taken: [])
        #expect(out == "/m/cat 2.mp4")
    }

    // MediaClassify: drop-target routing (F01 edge: mixed types)
    @Test func classifyByExtension() {
        #expect(MediaClassify.type(ofPath: "/x/y/MOVIE.MKV") == .video)
        #expect(MediaClassify.type(ofPath: "/x/y/song.flac") == .audio)
        #expect(MediaClassify.type(ofPath: "/x/y/pic.JPEG") == .image)
        #expect(MediaClassify.type(ofPath: "/x/y/doc.pdf") == .unknown)
        #expect(MediaClassify.accepts(target: .auto, path: "/x/y/a.mp3"))
        #expect(!MediaClassify.accepts(target: .auto, path: "/x/y/a.pdf"))
        #expect(!MediaClassify.accepts(target: .video, path: "/x/y/a.mp3"))
    }
}
