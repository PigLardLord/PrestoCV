import Foundation
import Testing
@testable import ScreenWalkTools

/// `screen-walk compare`: two folders of a walk's pictures, file by file, pixel by pixel, with the noise of a second walk
/// of the "before" commit masked out. Every picture is planted, 12 by 10 pixels.
@Suite("Comparing two walks")
struct CompareTests {

    static let grey = Pixel(128, 128, 128)
    static let base = Planted(width: 12, height: 10, fill: grey)

    static func file(_ picture: Planted, filters: [UInt8] = [0]) -> Data {
        PlantedPNG.file(picture, filters: filters)
    }

    /// `base` with the pixels at `points` set to `pixel`.
    static func changed(_ points: [(Int, Int)], to pixel: Pixel = Pixel(250, 10, 10), in picture: Planted = base) -> Planted {
        var copy = picture
        for (x, y) in points { copy[x, y] = pixel }
        return copy
    }

    /// Runs `compare` on the folders `before` and `after` planted with these files, and `noise` when it is given.
    static func compare(
        before: [String: Data], after: [String: Data], noise: [String: Data]? = nil, out: Bool = false,
        check: (CommandResult, URL) throws -> Void
    ) throws {
        try withFolder { folder in
            var arguments = try ["compare", plant(before, in: folder, "before").path, plant(after, in: folder, "after").path]
            if let noise { arguments += ["--noise", try plant(noise, in: folder, "noise").path] }
            if out { arguments += ["--out", folder.appendingPathComponent("out").path] }
            try check(ScreenWalkCommand.run(arguments), folder)
        }
    }

    // MARK: Same and changed

    @Test("Two sets of equal pictures, one with equal bytes and one encoded otherwise, are the same: exit 0, same 2")
    func equalSets() throws {
        let picture = Self.file(Self.base), other = Self.changed([(1, 1)])
        try Self.compare(
            before: ["a.png": picture, "b.png": Self.file(other)],
            after: ["a.png": picture, "b.png": Self.file(other, filters: [4, 1])]
        ) { result, _ in
            #expect(result.output == ["same 2"])
            #expect(result.errors == [])
            #expect(result.code == 0)
        }
    }

    @Test("Two files with equal bytes are the same without being decoded, even in a form the reader does not read")
    func equalBytesNotDecoded() throws {
        let paletted = PlantedPNG.file(Self.base, header: PlantedPNG.Header(colourType: 3))
        try Self.compare(before: ["a.png": paletted], after: ["a.png": paletted]) { result, _ in
            #expect(result.output == ["same 1"])
            #expect(result.code == 0)
        }
    }

    @Test("One changed pixel is CHANGED with its count, its share and its box, and the exit is 1")
    func oneChangedPixel() throws {
        try Self.compare(
            before: ["a.png": Self.file(Self.base), "b.png": Self.file(Self.base)],
            after: ["a.png": Self.file(Self.changed([(5, 3)])), "b.png": Self.file(Self.base)]
        ) { result, _ in
            #expect(result.output == ["CHANGED a.png: 1 pixel, 0.833% of the pixels, box (5, 3, 6, 4)", "same 1"])
            #expect(result.code == 1)
        }
    }

    @Test("A change of one level in blue alone is a change: any of red, green or blue counts, not a rounded grey")
    func blueAlone() throws {
        try Self.compare(
            before: ["a.png": Self.file(Self.base)],
            after: ["a.png": Self.file(Self.changed([(0, 0), (11, 9)], to: Pixel(128, 128, 129)))]
        ) { result, _ in
            #expect(result.output == ["CHANGED a.png: 2 pixels, 1.667% of the pixels, box (0, 0, 12, 10)", "same 0"])
            #expect(result.code == 1)
        }
    }

    @Test("A change of alpha alone is no change, and an RGB picture equals the RGBA picture of its colours")
    func alphaIgnored() throws {
        let rgb = Planted(width: 12, height: 10, channels: 3, fill: Self.grey)
        try Self.compare(
            before: ["a.png": Self.file(Self.base), "b.png": Self.file(rgb)],
            after: ["a.png": Self.file(Self.changed([(2, 2)], to: Pixel(128, 128, 128, 0))), "b.png": Self.file(Self.base)]
        ) { result, _ in
            #expect(result.output == ["same 2"])
            #expect(result.code == 0)
        }
    }

    @Test("An RGB picture compared with an RGBA one shows its changed pixel")
    func rgbAgainstRGBA() throws {
        let rgb = Planted(width: 12, height: 10, channels: 3, fill: Self.grey)
        try Self.compare(
            before: ["a.png": Self.file(rgb)], after: ["a.png": Self.file(Self.changed([(4, 6)]))]
        ) { result, _ in
            #expect(result.output == ["CHANGED a.png: 1 pixel, 0.833% of the pixels, box (4, 6, 5, 7)", "same 0"])
        }
    }

    @Test("A picture of another size is CHANGED with both sizes, and the exit is 1")
    func otherSize() throws {
        try Self.compare(
            before: ["a.png": Self.file(Self.base)],
            after: ["a.png": Self.file(Planted(width: 12, height: 11, fill: Self.grey))]
        ) { result, _ in
            #expect(result.output == ["CHANGED a.png: size 12x10 -> 12x11", "same 0"])
            #expect(result.code == 1)
        }
    }

    // MARK: Missing and extra files

    @Test("A picture missing after is MISSING with exit 1; a picture only after is ONLY AFTER with exit 0")
    func missingAndOnlyAfter() throws {
        let picture = Self.file(Self.base)
        try Self.compare(before: ["a.png": picture, "b.png": picture], after: ["a.png": picture]) { result, _ in
            #expect(result.output == ["MISSING b.png", "same 1"])
            #expect(result.code == 1)
        }
        try Self.compare(before: ["a.png": picture], after: ["a.png": picture, "c.png": picture]) { result, _ in
            #expect(result.output == ["ONLY AFTER c.png", "same 1"])
            #expect(result.code == 0)
        }
    }

    @Test("A file that is not a .png is no picture of the walk")
    func otherFiles() throws {
        let picture = Self.file(Self.base)
        try Self.compare(
            before: ["a.png": picture, "notes.txt": Data("x".utf8)], after: ["a.png": picture, "index.html": Data()]
        ) { result, _ in
            #expect(result.output == ["same 1"])
            #expect(result.code == 0)
        }
    }

    // MARK: Noise

    @Test("Pixels that differ between the two before walks, and those up to 2 px from them, are noise: NOISE ONLY, exit 0")
    func noiseMasked() throws {
        try Self.compare(
            before: ["a.png": Self.file(Self.base)],
            after: ["a.png": Self.file(Self.changed([(5, 3), (7, 5), (3, 1)], to: Pixel(0, 0, 255)))],
            noise: ["a.png": Self.file(Self.changed([(5, 3)]))]
        ) { result, _ in
            #expect(result.output == ["NOISE ONLY a.png: the two before walks differ in 1 pixel", "same 0"])
            #expect(result.code == 0)
        }
    }

    @Test("A pixel 3 px from a noisy one is CHANGED, and the line says the stop is unstable")
    func threePixelsFromNoise() throws {
        try Self.compare(
            before: ["a.png": Self.file(Self.base)],
            after: ["a.png": Self.file(Self.changed([(5, 3), (8, 3)], to: Pixel(0, 0, 255)))],
            noise: ["a.png": Self.file(Self.changed([(5, 3)]))]
        ) { result, _ in
            #expect(result.output == [
                "CHANGED a.png: 1 pixel, 0.833% of the pixels, box (8, 3, 9, 4); unstable stop: the two before walks differ in 0.833% of the pixels",
                "same 0",
            ])
            #expect(result.code == 1)
        }
    }

    @Test("A picture equal to its noise twin, by its bytes or by its pixels, is the same")
    func equalToNoiseTwin() throws {
        let twin = Self.changed([(5, 3), (6, 3)])
        // Equal bytes are not decoded: the pixels of c.png do not read (its IDAT is no zlib stream), its header does
        let header = PlantedPNG.be32(12) + PlantedPNG.be32(10) + Data([8, 6, 0, 0, 0])
        let undecoded = PlantedPNG.signature + PlantedPNG.chunk("IHDR", header) + PlantedPNG.chunk("IDAT", Data([1, 2, 3]))
            + PlantedPNG.chunk("IEND", Data())
        try Self.compare(
            before: ["a.png": Self.file(Self.base), "b.png": Self.file(Self.base), "c.png": Self.file(Self.base)],
            after: ["a.png": Self.file(twin), "b.png": Self.file(twin, filters: [3]), "c.png": undecoded],
            noise: ["a.png": Self.file(twin), "b.png": Self.file(twin, filters: [1]), "c.png": undecoded]
        ) { result, _ in
            #expect(result.output == ["same 3"])
            #expect(result.code == 0)
        }
    }

    @Test("A missing noise picture, or one of another size, is said on the CHANGED line, never skipped in silence")
    func noiseMissingOrOtherSize() throws {
        let after = Self.file(Self.changed([(5, 3)]))
        try Self.compare(
            before: ["a.png": Self.file(Self.base), "b.png": Self.file(Self.base)],
            after: ["a.png": after, "b.png": after],
            noise: ["b.png": Self.file(Planted(width: 4, height: 4, fill: Self.grey))]
        ) { result, _ in
            #expect(result.output == [
                "CHANGED a.png: 1 pixel, 0.833% of the pixels, box (5, 3, 6, 4); no noise picture",
                "CHANGED b.png: 1 pixel, 0.833% of the pixels, box (5, 3, 6, 4); the noise picture is 4x4, not 12x10",
                "same 0",
            ])
            #expect(result.code == 1)
        }
    }

    @Test("The lines come in order: CHANGED, NOISE ONLY, MISSING, ONLY AFTER, each sorted by name, then same N")
    func lineOrder() throws {
        let base = Self.file(Self.base), dot = Self.file(Self.changed([(5, 3)])), beside = Self.file(Self.changed([(6, 3)]))
        try Self.compare(
            before: ["z.png": base, "y.png": base, "x.png": base, "n.png": base, "m2.png": base, "m1.png": base, "s.png": base],
            after: ["z.png": dot, "y.png": dot, "x.png": dot, "n.png": beside, "s.png": base, "o2.png": base, "o1.png": base],
            noise: ["z.png": base, "y.png": base, "x.png": dot, "n.png": dot, "s.png": base]
        ) { result, _ in
            #expect(result.output == [
                "CHANGED y.png: 1 pixel, 0.833% of the pixels, box (5, 3, 6, 4)",
                "CHANGED z.png: 1 pixel, 0.833% of the pixels, box (5, 3, 6, 4)",
                "NOISE ONLY n.png: the two before walks differ in 1 pixel",
                "MISSING m1.png",
                "MISSING m2.png",
                "ONLY AFTER o1.png",
                "ONLY AFTER o2.png",
                "same 2",
            ])
        }
    }

    // MARK: Diff pictures

    @Test("The diff picture reads back: the changed pixel and the pixels around it in red, the rest the after picture faded")
    func diffPicture() throws {
        let after = Self.changed([(5, 3)], to: Pixel(0, 50, 100))
        try Self.compare(
            before: ["a.png": Self.file(Self.base), "b.png": Self.file(Self.base)],
            after: ["a.png": Self.file(after), "b.png": Self.file(Self.base)], out: true
        ) { result, folder in
            #expect(result.code == 1)
            let out = folder.appendingPathComponent("out")
            let diff = try PNGPicture.read(Data(contentsOf: out.appendingPathComponent("a.diff.png")))
            #expect(diff.width == 12)
            #expect(diff.height == 10)
            for y in 0..<10 {
                for x in 0..<12 {
                    // 0.4 of the after picture and 0.6 of white: 128 fades to 204
                    let expected = abs(x - 5) <= 1 && abs(y - 3) <= 1 ? Pixel(220, 0, 0) : Pixel(204, 204, 204)
                    #expect(diff.pixel(x: x, y: y) == expected, "pixel (\(x), \(y))")
                }
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: out.path) == ["a.diff.png"])
        }
    }

    @Test("A diff picture shows only the change left after the noise mask")
    func diffPictureAfterTheMask() throws {
        try Self.compare(
            before: ["a.png": Self.file(Self.base)],
            after: ["a.png": Self.file(Self.changed([(1, 1), (9, 8)], to: Pixel(0, 0, 0)))],
            noise: ["a.png": Self.file(Self.changed([(1, 1)]))], out: true
        ) { _, folder in
            let diff = try PNGPicture.read(Data(contentsOf: folder.appendingPathComponent("out/a.diff.png")))
            #expect(diff.pixel(x: 1, y: 1) == Pixel(0x99, 0x99, 0x99))
            #expect(diff.pixel(x: 9, y: 8) == Pixel(220, 0, 0))
        }
    }

    // MARK: Refusals

    @Test("A paletted or an interlaced picture stops the run with exit 2, naming the file")
    func unreadableFormat() throws {
        let picture = Self.base
        for header in [PlantedPNG.Header(colourType: 3), PlantedPNG.Header(interlace: 1)] {
            try Self.compare(
                before: ["a.png": Self.file(picture)], after: ["a.png": PlantedPNG.file(picture, header: header)]
            ) { result, folder in
                #expect(result.code == 2)
                #expect(result.output == [])
                let message = try #require(result.errors.first)
                #expect(message.hasPrefix("screen-walk: \(folder.appendingPathComponent("after/a.png").path): "))
                #expect(message.contains("only 8-bit RGB and RGBA, not interlaced"))
            }
        }
    }

    @Test("A diff folder that is one of the walks' folders is refused with exit 2, and nothing is written")
    func outIsAnInput() throws {
        try withFolder { folder in
            let before = try plant(["a.png": Self.file(Self.base)], in: folder, "before")
            let after = try plant(["a.png": Self.file(Self.changed([(1, 1)]))], in: folder, "after")

            let result = ScreenWalkCommand.run(["compare", before.path, after.path, "--out", before.path + "/"])

            #expect(result.code == 2)
            #expect(try FileManager.default.contentsOfDirectory(atPath: before.path) == ["a.png"])
        }
    }
}
