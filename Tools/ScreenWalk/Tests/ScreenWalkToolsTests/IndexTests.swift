import Foundation
import Testing
@testable import ScreenWalkTools

/// `screen-walk index`: every stop a walk lists in `stops-<device>.txt` has a light and a dark picture, each of its own
/// appearance by the brightness of its top 3%, and the walk's page lists them. Every picture is planted, 4 by 40 pixels,
/// so that its top band is its first row.
@Suite("Indexing a walk")
struct IndexTests {

    static let light = Pixel(240, 240, 240)
    static let dark = Pixel(20, 20, 20)

    /// A picture whose first row is `band` and the rest `rest`.
    static func picture(band: Pixel, rest: Pixel? = nil) -> Data {
        var planted = Planted(width: 4, height: 40, fill: rest ?? band)
        for x in 0..<4 { planted[x, 0] = band }
        return PlantedPNG.file(planted)
    }

    /// The light and the dark picture of each stop, on one device.
    static func pictures(_ stops: [String], device: String) -> [String: Data] {
        var files: [String: Data] = [:]
        for stop in stops {
            files["\(stop)-\(device)-light.png"] = picture(band: light)
            files["\(stop)-\(device)-dark.png"] = picture(band: dark)
        }
        return files
    }

    /// Runs `index` on a walk planted with these lists and pictures.
    static func index(
        lists: [String: String], pictures: [String: Data], check: (CommandResult, URL) throws -> Void
    ) throws {
        try withFolder { walk in
            try plant(pictures, in: walk, "png")
            for (device, list) in lists { try Data(list.utf8).write(to: walk.appendingPathComponent("stops-\(device).txt")) }
            try check(ScreenWalkCommand.run(["index", walk.path]), walk)
        }
    }

    @Test("A walk with both pictures of every listed stop, each of its appearance, passes and its page shows each picture")
    func completeWalk() throws {
        let pictures = Self.pictures(["01a-first", "02b-list-ax"], device: "iphone")
            .merging(Self.pictures(["01a-first"], device: "ipad")) { first, _ in first }
        try Self.index(lists: ["iphone": "01a-first\n02b-list-ax\n", "ipad": "01a-first\n"], pictures: pictures) { result, walk in
            #expect(result.output == ["checked 6 pictures of 3 stops: ipad 1, iphone 2"])
            #expect(result.code == 0)
            let page = try String(contentsOf: walk.appendingPathComponent("index.html"), encoding: .utf8)
            for name in pictures.keys { #expect(page.contains("src=\"png/\(name)\""), "\(name)") }
        }
    }

    @Test("A listed stop with no picture, or with one of its two, is MISSING and the exit is 1")
    func missingPictures() throws {
        var pictures = Self.pictures(["a", "b"], device: "iphone")
        pictures["b-iphone-dark.png"] = nil
        try Self.index(lists: ["iphone": "a\nb\nc\n"], pictures: pictures) { result, walk in
            #expect(result.output == [
                "MISSING b-iphone-dark.png",
                "MISSING c-iphone-light.png",
                "MISSING c-iphone-dark.png",
                "checked 3 pictures of 3 stops: iphone 3",
            ])
            #expect(result.code == 1)
            let page = try String(contentsOf: walk.appendingPathComponent("index.html"), encoding: .utf8)
            #expect(page.contains("MISSING c-iphone-light.png"))
        }
    }

    @Test("A dark picture with a light top band, and a light one with a dark top band, are WRONG and the exit is 1")
    func wrongAppearance() throws {
        var pictures = Self.pictures(["a"], device: "ipad")
        pictures["a-ipad-dark.png"] = Self.picture(band: Self.light)
        // Pure red has a luminance of 76 by Pillow's weights; a plain mean of the channels would give 85
        pictures["a-ipad-light.png"] = Self.picture(band: Pixel(255, 0, 0))
        try Self.index(lists: ["ipad": "a\n"], pictures: pictures) { result, _ in
            #expect(result.output == [
                "WRONG a-ipad-light.png: a light picture whose top band has a mean luminance of 76, under 120",
                "WRONG a-ipad-dark.png: a dark picture whose top band has a mean luminance of 240, over 60",
                "checked 2 pictures of 1 stop: ipad 1",
            ])
            #expect(result.code == 1)
        }
    }

    @Test("The limits: a dark top band up to 60 and a light one from 120 pass; 61 and 119 do not")
    func limits() throws {
        let pictures = [
            "a-iphone-dark.png": Self.picture(band: Pixel(60, 60, 60)), "a-iphone-light.png": Self.picture(band: Pixel(120, 120, 120)),
            "b-iphone-dark.png": Self.picture(band: Pixel(61, 61, 61)), "b-iphone-light.png": Self.picture(band: Pixel(119, 119, 119)),
        ]
        try Self.index(lists: ["iphone": "a\nb\n"], pictures: pictures) { result, _ in
            #expect(result.output == [
                "WRONG b-iphone-light.png: a light picture whose top band has a mean luminance of 119, under 120",
                "WRONG b-iphone-dark.png: a dark picture whose top band has a mean luminance of 61, over 60",
                "checked 4 pictures of 2 stops: iphone 2",
            ])
        }
    }

    @Test("Only the top 3% counts: a dark screen showing a white page below its bar is dark")
    func onlyTheTopBand() throws {
        let pictures = [
            "a-iphone-dark.png": Self.picture(band: Self.dark, rest: Pixel(255, 255, 255)),
            "a-iphone-light.png": Self.picture(band: Self.light, rest: Pixel(0, 0, 0)),
        ]
        try Self.index(lists: ["iphone": "a\n"], pictures: pictures) { result, _ in
            #expect(result.output == ["checked 2 pictures of 1 stop: iphone 1"])
            #expect(result.code == 0)
        }
    }

    @Test("A stop listed twice, as a piece taken again lists it, is one stop; blank lines are no stop; CRLF ends a line")
    func repeatedStops() throws {
        try Self.index(lists: ["iphone": "a\n\nb\r\na\r\n"], pictures: Self.pictures(["a", "b"], device: "iphone")) { result, _ in
            #expect(result.output == ["checked 4 pictures of 2 stops: iphone 2"])
            #expect(result.code == 0)
        }
    }

    @Test("A picture of no listed stop is NOT LISTED, on the page too, and does not fail the walk")
    func notListed() throws {
        var pictures = Self.pictures(["a"], device: "iphone")
        pictures["x<y>-iphone-light.png"] = Self.picture(band: Self.light)
        try Self.index(lists: ["iphone": "a\n"], pictures: pictures) { result, walk in
            #expect(result.output == ["NOT LISTED x<y>-iphone-light.png", "checked 2 pictures of 1 stop: iphone 1"])
            #expect(result.code == 0)
            let page = try String(contentsOf: walk.appendingPathComponent("index.html"), encoding: .utf8)
            #expect(page.contains("x&lt;y&gt;-iphone-light.png"))
            #expect(!page.contains("x<y>"))
        }
    }

    @Test("A walk with no stops list, or a list with a name that is no stop's, is refused with exit 2")
    func refusedWalks() throws {
        try Self.index(lists: [:], pictures: Self.pictures(["a"], device: "iphone")) { result, walk in
            #expect(result.code == 2)
            #expect(result.errors.first?.contains("stops-") == true)
            #expect(!FileManager.default.fileExists(atPath: walk.appendingPathComponent("index.html").path))
        }
        for name in ["../a", "a b", ".hidden", "a/b"] {
            try Self.index(lists: ["iphone": "\(name)\n"], pictures: [:]) { result, _ in
                #expect(result.code == 2, "\(name)")
                #expect(result.errors.first?.contains("stops-iphone.txt") == true, "\(name)")
            }
        }
    }
}
