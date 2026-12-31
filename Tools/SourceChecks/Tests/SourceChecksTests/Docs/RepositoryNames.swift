import Foundation

// MARK: - Claimed Names

/// The names of targets and types a Markdown document claims exist: those of its code spans that are one Swift name,
/// capitalised, with its generic arguments, members and call if it has them, or two with an arrow between. A path, a
/// command, a generic form such as `<name>.cv.json`, a plain word and a name all in capitals (a constant, an
/// abbreviation, an environment variable) claim nothing.
enum ClaimedNames {

    /// A table row of a target that is decided and not built, which the architecture checker passes over too.
    private static let futureRow = "| *(future)* "

    static func read(in markdown: String) -> Set<String> {
        let present = MarkdownText.lines(of: markdown).filter { !$0.hasPrefix(futureRow) }.joined(separator: "\n")
        return Set(MarkdownText.codeSpans(in: present).flatMap(names))
    }

    private static func names(in span: String) -> [String] {
        let name = /(?:any |some )?([A-Z]\w*)(?:<[A-Z\[(].*>)?\??((?:\.\w+)*)(?:\(.*\))?\??/
        return span.split(separator: " → ").flatMap { part -> [String] in
            guard let match = part.wholeMatch(of: name) else { return [] }
            let members = match.output.2.split(separator: ".").filter { $0.first?.isUppercase == true }
            return ([match.output.1] + members).filter { $0.contains(where: \.isLowercase) }.map(String.init)
        }
    }
}

// MARK: - Source Names

/// The names the repository holds: every word of its Swift and Objective-C code, so that the frameworks it imports
/// and the system's types it uses count; every string literal of the code outside the tests that is one name, with a
/// file's extension or without, so that the keys, headers and files the app and its tools read count (tests plant
/// made-up ones); and every folder and file of a tracked path, so that the targets count. Comments and longer texts
/// are no code: a type that was deleted lives on in them.
enum SourceNames {

    private static let codeSuffixes = [".swift", ".h", ".m"]

    /// The names of `claimed` that the repository does not hold.
    static func notHeld(_ claimed: Set<String>, paths: [String], excluding: [String],
                        text: (String) throws -> String) rethrows -> Set<String> {
        let kept = paths.filter { path in !excluding.contains { path.hasPrefix($0 + "/") } }
        var missing = claimed
        for component in kept.flatMap({ $0.split(separator: "/") }) {
            missing.remove(String(component))
            missing.remove(String(component.prefix { $0 != "." }))
        }
        for path in kept where codeSuffixes.contains(where: path.hasSuffix) {
            let isTest = path.split(separator: "/").contains { $0.hasSuffix("Tests") }
            missing.subtract(names(in: SwiftCode(try text(path)), literals: !isTest))
        }
        return missing
    }

    private static func names(in code: SwiftCode, literals: Bool) -> Set<String> {
        let names = words(in: code.skeleton.joined(separator: "\n"))
        guard literals else { return names }
        let whole = /"(\w+)(?:\.[a-z]+)?"/
        return names.union(code.code.flatMap { $0.matches(of: whole).map { String($0.output.1) } })
    }

    private static func words(in text: String) -> Set<String> {
        Set(text.split { !($0.isLetter || $0.isNumber || $0 == "_") }.map(String.init))
    }
}
