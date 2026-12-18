import Foundation

/// `screen-walk compare`: the pictures of a "before" walk against those of an "after" walk with the same names, pixel
/// by pixel. A pixel changed when its red, green or blue differs, by any amount; alpha is not compared.
///
/// - **Noise.** Given a second walk of the "before" commit, the pixels that differ between the two "before" walks are
///   noise (a caret, the glass of a bar button, a scroll that stops a few points away). They are masked, with every
///   pixel up to 2 px from them, before "before" and "after" are compared. A picture equal to its twin in that walk is
///   the same. A missing twin, or one of another size, is said on the picture's line.
/// - **Output.** A line per picture that is not the same: `CHANGED` (its count of pixels, their share and their box, or
///   the two sizes), `NOISE ONLY`, `MISSING` (not in "after"), `ONLY AFTER`; then `same N`.
/// - **Diff pictures.** Given an output folder, each changed picture of one size gets `<name>.diff.png` there: the
///   "after" picture faded towards white, with its changed pixels and those around them in red.
/// - **Shortcut.** Two files with equal bytes are equal without being decoded.
struct WalkComparison {
    let before: URL
    let after: URL
    let noise: URL?
    let out: URL?

    /// What the comparison found: one line per picture that is not the same, and the count of the same ones.
    struct Report {
        var changed: [(name: String, text: String)] = []
        var noiseOnly: [(name: String, unstable: Int)] = []
        var missing: [String] = []
        var onlyAfter: [String] = []
        var same = 0

        var lines: [String] {
            changed.map { "CHANGED \($0.name): \($0.text)" }
                + noiseOnly.map { "NOISE ONLY \($0.name): the two before walks differ in \(Self.pixels($0.unstable))" }
                + missing.map { "MISSING \($0)" } + onlyAfter.map { "ONLY AFTER \($0)" } + ["same \(same)"]
        }

        /// A file changed or is missing.
        var failed: Bool { !changed.isEmpty || !missing.isEmpty }

        static func pixels(_ count: Int) -> String { "\(count) pixel\(count == 1 ? "" : "s")" }
    }

    /// What one picture of "before" is in "after".
    private enum Verdict {
        case same
        case noiseOnly(unstable: Int)
        case changed(String)
        case missing
    }

    func run() throws(WalkFailure) -> Report {
        let names = try Folder.files(in: before, endingIn: ".png")
        let afterNames = Set(try Folder.files(in: after, endingIn: ".png"))
        let noiseNames = try noise.map { folder throws(WalkFailure) in
            Set(try Folder.files(in: folder, endingIn: ".png"))
        }
        if let out {
            do {
                try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
            } catch {
                throw .unwritableFile(out.path)
            }
        }
        var report = Report()
        for name in names {
            switch try verdict(of: name, inAfter: afterNames.contains(name), inNoise: noiseNames?.contains(name)) {
            case .same: report.same += 1
            case .noiseOnly(let unstable): report.noiseOnly.append((name, unstable))
            case .changed(let text): report.changed.append((name, text))
            case .missing: report.missing.append(name)
            }
        }
        report.onlyAfter = afterNames.subtracting(names).sorted()
        return report
    }

    /// The verdict of one picture. `inNoise` is nil when no noise walk is given.
    private func verdict(of name: String, inAfter: Bool, inNoise: Bool?) throws(WalkFailure) -> Verdict {
        guard inAfter else { return .missing }
        let beforeFile = before.appendingPathComponent(name), afterFile = after.appendingPathComponent(name)
        let beforeBytes = try Folder.read(beforeFile), afterBytes = try Folder.read(afterFile)
        if beforeBytes == afterBytes { return .same }
        let beforeHeader = try Self.header(beforeBytes, beforeFile)
        let afterHeader = try Self.header(afterBytes, afterFile)
        guard beforeHeader.width == afterHeader.width, beforeHeader.height == afterHeader.height else {
            let sizes = "\(beforeHeader.width)x\(beforeHeader.height) -> \(afterHeader.width)x\(afterHeader.height)"
            return .changed("size " + sizes)
        }
        var noiseBytes: Data?
        if let noise, inNoise == true { noiseBytes = try Folder.read(noise.appendingPathComponent(name)) }
        if noiseBytes == afterBytes { return .same }
        let beforePicture = try Self.picture(beforeBytes, beforeFile)
        let afterPicture = try Self.picture(afterBytes, afterFile)
        var changes = PixelMask(differencesOf: beforePicture, afterPicture)
        guard changes.count > 0 else { return .same }
        let total = beforePicture.width * beforePicture.height
        var note = ""
        if let noise {
            let noiseFile = noise.appendingPathComponent(name)
            if let noiseBytes {
                let noiseHeader = try Self.header(noiseBytes, noiseFile)
                if noiseHeader.width != beforePicture.width || noiseHeader.height != beforePicture.height {
                    let sizes = "\(noiseHeader.width)x\(noiseHeader.height), "
                        + "not \(beforePicture.width)x\(beforePicture.height)"
                    note = "; the noise picture is \(sizes)"
                } else {
                    let noisePicture = try Self.picture(noiseBytes, noiseFile)
                    if PixelMask(differencesOf: noisePicture, afterPicture).count == 0 { return .same }
                    let unstable = PixelMask(differencesOf: beforePicture, noisePicture)
                    let unstableCount = unstable.count
                    if unstableCount > 0 {
                        changes.remove(unstable.grown(by: Self.noiseMargin))
                        guard changes.count > 0 else { return .noiseOnly(unstable: unstableCount) }
                        let share = Self.share(unstableCount, of: total)
                        note = "; unstable stop: the two before walks differ in \(share) of the pixels"
                    }
                }
            } else {
                note = "; no noise picture"
            }
        }
        let count = changes.count
        guard let box = changes.box else { return .same }
        if let out {
            let diff = Self.diffPicture(after: afterPicture, changes: changes)
            try Folder.write(diff, to: out.appendingPathComponent(String(name.dropLast(".png".count)) + ".diff.png"))
        }
        return .changed(
            "\(Report.pixels(count)), \(Self.share(count, of: total)) of the pixels, "
                + "box (\(box.left), \(box.top), \(box.right), \(box.bottom))\(note)"
        )
    }

    // MARK: Pictures

    private static func header(_ bytes: Data, _ file: URL) throws(WalkFailure) -> PNGHeader {
        do {
            return try PNGHeader.read(bytes)
        } catch {
            throw .picture(file.path, error)
        }
    }

    private static func picture(_ bytes: Data, _ file: URL) throws(WalkFailure) -> PNGPicture {
        do {
            return try PNGPicture.read(bytes)
        } catch {
            throw .picture(file.path, error)
        }
    }

    /// The "after" picture faded 60% towards white, as Pillow's `Image.blend(after, white, 0.6)` makes it, with the
    /// changed pixels and every pixel next to one, across or along a diagonal, in red.
    static func diffPicture(after: PNGPicture, changes: PixelMask) -> Data {
        let red = changes.grown(by: 1)
        var samples = [UInt8](repeating: 255, count: after.width * after.height * 4)
        for y in 0..<after.height {
            for x in 0..<after.width {
                let index = y * after.width + x
                if red.bits[index] != 0 {
                    samples[index * 4] = diffRed.red
                    samples[index * 4 + 1] = diffRed.green
                    samples[index * 4 + 2] = diffRed.blue
                } else {
                    let pixel = after.pixel(x: x, y: y)
                    samples[index * 4] = faded(pixel.red)
                    samples[index * 4 + 1] = faded(pixel.green)
                    samples[index * 4 + 2] = faded(pixel.blue)
                }
            }
        }
        return PNGWriter.rgba(width: after.width, height: after.height, samples: samples)
    }

    /// A channel 60% of the way to white, rounded down.
    private static func faded(_ value: UInt8) -> UInt8 {
        value + UInt8((3 * (255 - Int(value))) / 5)
    }

    private static func share(_ count: Int, of total: Int) -> String {
        String(format: "%.3f%%", 100 * Double(count) / Double(total))
    }

    /// The pixels around a noisy one that are noise too, on each side.
    static let noiseMargin = 2
    static let diffRed = Pixel(220, 0, 0)
}
