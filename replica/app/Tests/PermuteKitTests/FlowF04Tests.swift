import Foundation
import Testing
@testable import PermuteKit

// F04 — Add files to an existing group.
// recon: S01 (populated) -> S03 (`+ Add to Group` / Create New Group) -> convert.

@Suite("F04 add to existing group")
@MainActor
struct FlowF04Tests {

    // F04-H1: drops on an explicit target reuse the existing typed group.
    @Test func h1_existingGroupReusedAndConverts() async throws {
        let dir = try TestMedia.tempDir("f04h1")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        var paths: [String] = []
        for i in 1...4 {
            let p = (dir as NSString).appendingPathComponent("part\(i).mp4")
            try TestMedia.video(at: p)
            paths.append(p)
        }

        let model = AppModel()
        model.add(paths: Array(paths.prefix(2)), to: .video)
        #expect(model.groups.count == 1)
        let firstGroupID = model.groups[0].id

        model.add(paths: Array(paths.suffix(2)), to: .video)
        #expect(model.groups.count == 1, "no duplicate group for the same target")
        #expect(model.groups[0].id == firstGroupID)
        #expect(model.files(in: firstGroupID).count == 4, "all four land in the group")

        let settled = try await TestMedia.waitUntil("4 conversions finish") {
            model.files.allSatisfy { [.done, .error].contains($0.state) }
        }
        #expect(settled && model.files.allSatisfy { $0.state == .done },
                "errors: \(model.files.compactMap(\.errorReason))")
        #expect(model.history.count == 4)
    }

    // F04-H2: "+ Create New Group" in the S03 overlay.
    @Test func h2_createNewGroupFromOverlay() {
        let model = AppModel()
        model.groups = [Group(name: "Video", mediaType: .video, outputFormat: "mp4")]
        // exactly what the overlay button runs:
        model.createGroup(name: "Group \(model.groups.count + 1)")
        #expect(model.groups.count == 2)
        #expect(model.groups[1].name == "Group 2")
        #expect(!model.groups[1].outputFormat.isEmpty, "new group has a default format")
    }
}
