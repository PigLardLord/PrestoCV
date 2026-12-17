import Foundation

// MARK: - The sources the checks of the look read

/// The Swift files of the app and the colour sets of its catalogue, as the checks of the look read them (ADR 0044). Each
/// file comes with its code (comments blanked) and its skeleton (comments and the text of strings blanked), lines and
/// columns kept (`SwiftCode`). The checks read the files git tracks; a planted sample is a file laid over them.
struct LookSources: Sendable {
    static let app = "PrestoCVNext/"
    static let folder = "PrestoCVNext/DesignSystem/"
    static let platform = "PrestoCVNext/Platform/"
    static let catalogue = "PrestoCV/Assets.xcassets/"

    /// One Swift file of the app.
    struct File: Sendable {
        let path: String
        let source: String
        /// The source with its comments blanked: the text of a string stays.
        let code: String
        /// The source with its comments and the text of its strings blanked, read by regular expressions with the number
        /// of each line.
        let skeleton: NumberedText

        init(path: String, source: String) {
            self.path = path
            self.source = source
            let read = SwiftCode(source)
            code = read.code.joined(separator: "\n")
            skeleton = NumberedText(read.skeleton.joined(separator: "\n"))
            outsideDebug = read.linesOutsideDebug
        }

        /// The lines, counted from 0, that are not inside `#if DEBUG … #endif`.
        let outsideDebug: Set<Int>

        /// The line `number` of the source, counted from 1, trimmed.
        func sourceLine(_ number: Int) -> String {
            let lines = source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            guard number >= 1, number <= lines.count else { return "" }
            return lines[number - 1].trimmingCharacters(in: .whitespaces)
        }
    }

    /// The Swift files under `PrestoCVNext`, sorted by path.
    let files: [File]
    /// The folders of the colour sets of the catalogue, such as `PrestoCV/Assets.xcassets/AccentColor.colorset`, sorted.
    let colourSets: [String]

    init(sources: [String: String], colourSets: [String]) {
        files = sources.keys.sorted().map { File(path: $0, source: sources[$0] ?? "") }
        self.colourSets = colourSets.sorted()
    }

    private init(files: [File], colourSets: [String]) {
        self.files = files
        self.colourSets = colourSets
    }

    /// These sources with `planted` laid over them: a file of the same path is replaced, another is added.
    func planting(_ planted: [String: String]) -> LookSources {
        let kept = files.filter { planted[$0.path] == nil }
        let added = planted.map { File(path: $0.key, source: $0.value) }
        return LookSources(files: (kept + added).sorted { $0.path < $1.path }, colourSets: colourSets)
    }

    /// These sources with other colour sets.
    func with(colourSets: [String]) -> LookSources {
        LookSources(files: files, colourSets: colourSets.sorted())
    }

    func file(_ path: String) -> File? {
        files.first { $0.path == path }
    }

    /// The name of a colour set folder: `AccentColor` for `PrestoCV/Assets.xcassets/AccentColor.colorset`.
    static func setName(_ folder: String) -> String {
        String(folder.split(separator: "/").last ?? "").replacingOccurrences(of: ".colorset", with: "")
    }

    // MARK: Screens and the folder

    /// A file of the folder `PrestoCVNext/DesignSystem`.
    static func isFolder(_ path: String) -> Bool {
        path.hasPrefix(folder)
    }

    /// A screen: every Swift file of the app outside the folder. A file in a new folder of the app is a screen from its
    /// first day.
    static func isScreen(_ path: String) -> Bool {
        path.hasPrefix(app) && path.hasSuffix(".swift") && !isFolder(path)
    }

    var screens: [File] { files.filter { Self.isScreen($0.path) } }
    var folderFiles: [File] { files.filter { Self.isFolder($0.path) } }

    // MARK: The repository

    /// The tracked Swift files under `PrestoCVNext` and the tracked colour sets, read once per run.
    static func repository() throws -> LookSources {
        try tracked.get()
    }

    private static let tracked = Result { try readRepository() }

    private static func readRepository() throws -> LookSources {
        let present = try Repository.presentFiles()
        var sources: [String: String] = [:]
        for path in present where path.hasPrefix(app) && path.hasSuffix(".swift") {
            sources[path] = try Repository.text(path)
        }
        var sets: Set<String> = []
        for path in present where path.hasPrefix(catalogue) {
            let parts = path.split(separator: "/")
            if let last = parts.firstIndex(where: { $0.hasSuffix(".colorset") }) {
                sets.insert(parts[...last].joined(separator: "/"))
            }
        }
        return LookSources(sources: sources, colourSets: Array(sets))
    }
}

// MARK: - A text read by regular expressions

/// A text, with the number of the line (from 1) of each place a regular expression finds in it.
struct NumberedText: Sendable {
    let text: String
    /// The text as UTF-16 units, the unit of the offsets of a regular expression
    let units: [UInt16]
    /// The UTF-16 offset of the start of each line
    private let starts: [Int]

    init(_ text: String) {
        self.text = text
        units = Array(text.utf16)
        var starts = [0]
        for (offset, unit) in units.enumerated() where unit == 10 { starts.append(offset + 1) }
        self.starts = starts
    }

    var whole: NSRange { NSRange(location: 0, length: units.count) }

    /// The line, from 1, of the UTF-16 offset `location`.
    func line(at location: Int) -> Int {
        var low = 0
        var high = starts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if starts[middle] <= location { low = middle } else { high = middle - 1 }
        }
        return low + 1
    }

    /// The text of the line `number`, from 1.
    func lineText(_ number: Int) -> String {
        guard number >= 1, number <= starts.count else { return "" }
        let start = starts[number - 1]
        let end = number < starts.count ? starts[number] - 1 : units.count
        return slice(start, end)
    }

    func matches(_ pattern: NSRegularExpression) -> [NSTextCheckingResult] {
        pattern.matches(in: text, range: whole)
    }

    /// The lines, from 1, where `pattern` starts.
    func lines(matching pattern: NSRegularExpression) -> Set<Int> {
        Set(matches(pattern).map { line(at: $0.range.location) })
    }

    /// The index of the UTF-16 offset `location`.
    func index(_ location: Int) -> String.Index {
        String.Index(utf16Offset: location, in: text)
    }

    /// The arguments of the call whose opening bracket ends at the UTF-16 offset `location` (`SwiftCode.arguments`).
    func arguments(after location: Int) -> String {
        SwiftCode.arguments(of: text, from: index(location))
    }

    /// The UTF-16 offset of the brace that closes the one at `location`, or the end of the text when none does.
    func blockEnd(from location: Int) -> Int {
        var depth = 0
        for offset in location..<units.count {
            if units[offset] == 123 { depth += 1 }
            if units[offset] == 125 { depth -= 1 }
            if depth == 0 { return offset }
        }
        return units.count
    }

    /// The text between two UTF-16 offsets.
    func slice(_ start: Int, _ end: Int) -> String {
        let low = max(0, min(start, units.count))
        let high = max(low, min(end, units.count))
        return String(decoding: units[low..<high], as: UTF16.self)
    }

    /// The text of a body with the bodies of its members blanked, lines and columns kept: only the declarations of its
    /// own level are left to read. `body` starts with its opening brace.
    static func depthOne(_ body: String) -> String {
        var depth = 0
        var units: [UInt16] = []
        units.reserveCapacity(body.utf16.count)
        for unit in body.utf16 {
            if unit == 123 { depth += 1 }
            units.append(depth <= 1 || unit == 10 ? unit : 32)
            if unit == 125 { depth -= 1 }
        }
        return String(decoding: units, as: UTF16.self)
    }

    /// A regular expression whose `^` and `$` match at each line.
    static func lines(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
    }

    /// Whether `pattern` matches the whole of `text`.
    static func whole(_ text: String, matches pattern: String) -> Bool {
        let regex = try! NSRegularExpression(pattern: #"\A(?:"# + pattern + #")\z"#)
        return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// Whether `pattern` matches somewhere in `text`.
    static func contains(_ text: String, _ pattern: String) -> Bool {
        let regex = try! NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
        return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    static func escaped(_ name: String) -> String {
        NSRegularExpression.escapedPattern(for: name)
    }
}

// MARK: - The two exception files

/// The permanent exceptions of the look, `docs/design/look-exceptions.json`.
struct LookExceptionsFile: Decodable, Sendable {
    struct Entry: Decodable, Sendable {
        let file: String
        let family: String
        let hits: Int
        let kind: String?
        let reason: String?
        let adr: String?
    }

    let permanent: [Entry]

    static let path = "docs/design/look-exceptions.json"
}

/// The pending exceptions of the look, `docs/design/look-pending.json`, with the families the check knows.
struct LookPendingFile: Decodable, Sendable, Equatable {
    struct Entry: Decodable, Sendable, Equatable {
        let file: String
        let family: String
        let hits: Int
        let issue: Int?
    }

    let families: [String]
    let pending: [Entry]

    static let path = "docs/design/look-pending.json"

    static func decode(_ text: String) throws -> LookPendingFile {
        try JSONDecoder().decode(LookPendingFile.self, from: Data(text.utf8))
    }
}

extension LookExceptionsFile {
    static func decode(_ text: String) throws -> LookExceptionsFile {
        try JSONDecoder().decode(LookExceptionsFile.self, from: Data(text.utf8))
    }
}
