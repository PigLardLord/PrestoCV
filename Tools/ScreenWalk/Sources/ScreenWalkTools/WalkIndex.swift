import Foundation

/// `screen-walk index`: a walk folder holds `png/<stop>-<device>-<light|dark>.png` and, for each device, the list of
/// stops the walk took, `stops-<device>.txt`, one a line. Every listed stop must have a light and a dark picture, each
/// of its own appearance; the page `index.html` shows them all, beside the folder `png`.
///
/// - **Appearance.** A picture is judged by the mean luminance of its top 3% (the status bar's band, at least one row),
///   where the screen's own ground shows: a white page in the middle of a dark screen lifts the mean of the whole
///   picture, never of that band. A dark picture over 60 and a light one under 120 are wrong. The luminance is
///   Pillow's grey: (19,595 R + 38,470 G + 7,471 B + 32,768) / 65,536, rounded down.
/// - **Output.** A line per problem: `MISSING <picture>`, `WRONG <picture>: …`, then `NOT LISTED <picture>` for a
///   picture of no listed stop (a stop the list lost, or a picture left from another walk), which is no failure; then
///   the counts.
struct WalkIndex {
    let walk: URL

    struct Report {
        var missing: [String] = []
        var wrong: [String] = []
        var notListed: [String] = []
        var pictures = 0
        var stops: [(device: String, count: Int)] = []

        var lines: [String] {
            let problems = missing.map { "MISSING \($0)" } + wrong.map { "WRONG \($0)" }
            return problems + notListed.map { "NOT LISTED \($0)" } + [summary]
        }

        var summary: String {
            let total = stops.reduce(0) { $0 + $1.count }
            let devices = stops.map { "\($0.device) \($0.count)" }.joined(separator: ", ")
            let counted = "\(pictures) picture\(pictures == 1 ? "" : "s") of \(total) stop\(total == 1 ? "" : "s")"
            return "checked \(counted): \(devices)"
        }

        /// A listed picture is missing or of the wrong appearance.
        var failed: Bool { !missing.isEmpty || !wrong.isEmpty }
    }

    /// A stop as a list names it, and what is wrong with each of its two pictures, by appearance.
    private struct Stop {
        let name: String
        let device: String
        var problems: [String: String] = [:]

        func picture(_ look: String) -> String { "\(name)-\(device)-\(look).png" }
    }

    func run() throws(WalkFailure) -> Report {
        let lists = try Folder.files(in: walk, endingIn: ".txt")
            .filter { $0.hasPrefix("stops-") && $0.count > "stops-.txt".count }
        guard !lists.isEmpty else { throw .noStopsList(walk.path) }
        let png = walk.appendingPathComponent("png")
        let pictures = Set(try Folder.files(in: png, endingIn: ".png"))
        var report = Report()
        var stopsByDevice: [(device: String, stops: [Stop])] = []
        var listed: Set<String> = []
        for list in lists {
            let device = String(list.dropFirst("stops-".count).dropLast(".txt".count))
            var stops: [Stop] = []
            for name in try stopNames(in: walk.appendingPathComponent(list)) {
                var stop = Stop(name: name, device: device)
                for look in Self.looks {
                    let picture = stop.picture(look)
                    listed.insert(picture)
                    guard pictures.contains(picture) else {
                        report.missing.append(picture)
                        stop.problems[look] = "MISSING"
                        continue
                    }
                    report.pictures += 1
                    let file = png.appendingPathComponent(picture)
                    let luminance = try Self.topBandLuminance(Folder.read(file), file)
                    if let wrong = Self.wrongAppearance(look: look, luminance: luminance) {
                        report.wrong.append("\(picture): \(wrong)")
                        stop.problems[look] = "WRONG: \(wrong)"
                    }
                }
                stops.append(stop)
            }
            report.stops.append((device, stops.count))
            stopsByDevice.append((device, stops))
        }
        report.notListed = pictures.subtracting(listed).sorted()
        try Folder.write(Data(page(report, stopsByDevice).utf8), to: walk.appendingPathComponent("index.html"))
        return report
    }

    // MARK: The lists

    /// The stops of a list in their order, each once: a piece taken again lists its stops again.
    private func stopNames(in list: URL) throws(WalkFailure) -> [String] {
        let text = String(decoding: try Folder.read(list), as: UTF8.self)
        var names: [String] = [], seen: Set<String> = []
        // "\r\n" is one Character, so lines are split on every kind of line end
        for (number, line) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            let name = line.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            guard Self.isStopName(name) else { throw .notAStop(list: list.path, line: number + 1) }
            if seen.insert(name).inserted { names.append(name) }
        }
        return names
    }

    /// A stop's name: ASCII letters, digits, `.`, `_` and `-`, not starting with `.`, so that it names a file in `png`
    /// and nothing outside it.
    static func isStopName(_ name: String) -> Bool {
        name.first != "." && name.unicodeScalars.allSatisfy { nameCharacters.contains($0) }
    }

    // MARK: Appearance

    /// The mean luminance of the top 3% of the picture, at least one row.
    static func topBandLuminance(_ bytes: Data, _ file: URL) throws(WalkFailure) -> Double {
        let picture: PNGPicture
        do {
            let header = try PNGHeader.read(bytes)
            picture = try PNGPicture.readTop(bytes, rows: max(1, header.height * bandPercent / 100))
        } catch {
            throw .picture(file.path, error)
        }
        var sum = 0
        for y in 0..<picture.height {
            for x in 0..<picture.width {
                let pixel = picture.pixel(x: x, y: y)
                sum += (Int(pixel.red) * 19_595 + Int(pixel.green) * 38_470 + Int(pixel.blue) * 7_471 + 32_768) >> 16
            }
        }
        return Double(sum) / Double(picture.width * picture.height)
    }

    /// What is wrong with a picture of `look` whose top band has `luminance`, or nil.
    static func wrongAppearance(look: String, luminance: Double) -> String? {
        let mean = String(format: "%.0f", luminance)
        if look == "dark", luminance > darkMost {
            return "a dark picture whose top band has a mean luminance of \(mean), over \(Int(darkMost))"
        }
        if look == "light", luminance < lightLeast {
            return "a light picture whose top band has a mean luminance of \(mean), under \(Int(lightLeast))"
        }
        return nil
    }

    // MARK: The page

    private func page(_ report: Report, _ devices: [(device: String, stops: [Stop])]) -> String {
        var html = """
            <!DOCTYPE html>
            <html lang="en">
            <head>
            <meta charset="utf-8">
            <title>Screen walk</title>
            <style>
            body { font: 14px system-ui, sans-serif; margin: 24px; }
            table { border-collapse: collapse; }
            th, td { padding: 6px 10px; text-align: left; vertical-align: top; border-bottom: 1px solid #ddd; }
            img { width: 180px; border: 1px solid #ccc; }
            .problem { color: #b00020; }
            </style>
            </head>
            <body>
            <h1>Screen walk</h1>
            <p>\(Self.escaped(report.summary))</p>

            """
        let problems = report.lines.dropLast()
        if !problems.isEmpty {
            html += "<ul class=\"problem\">\n" + problems.map { "<li>\(Self.escaped($0))</li>\n" }.joined() + "</ul>\n"
        }
        for (device, stops) in devices {
            html += "<h2>\(Self.escaped(device))</h2>\n<table>\n<tr><th>Stop</th><th>Light</th><th>Dark</th></tr>\n"
            for stop in stops {
                html += "<tr><td>\(Self.escaped(stop.name))</td>"
                for look in Self.looks {
                    let picture = stop.picture(look)
                    let problem = stop.problems[look].map { "<p class=\"problem\">\(Self.escaped($0))</p>" } ?? ""
                    let image = stop.problems[look] == "MISSING" ? "" : Self.image(picture)
                    html += "<td>\(image)\(problem)</td>"
                }
                html += "</tr>\n"
            }
            html += "</table>\n"
        }
        if !report.notListed.isEmpty {
            let images = report.notListed.map(Self.image).joined(separator: "\n")
            html += "<h2>Pictures of no listed stop</h2>\n<p>" + images + "</p>\n"
        }
        return html + "</body>\n</html>\n"
    }

    private static func image(_ picture: String) -> String {
        let source = "png/" + (picture.addingPercentEncoding(withAllowedCharacters: nameCharacters) ?? "")
        let link = escaped(source)
        return "<a href=\"\(link)\"><img src=\"\(link)\" alt=\"\(escaped(picture))\" loading=\"lazy\"></a>"
    }

    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    // MARK: Constants

    static let looks = ["light", "dark"]
    /// The top band's share of the picture's height, in percent.
    static let bandPercent = 3
    /// The most a dark picture's top band may have, and the least a light one's, in mean luminance.
    static let darkMost = 60.0
    static let lightLeast = 120.0
    /// The characters of a stop's name, which a link to a picture keeps as they are.
    private static let nameCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyz" + "ABCDEFGHIJKLMNOPQRSTUVWXYZ" + "0123456789._-"
    )
}
