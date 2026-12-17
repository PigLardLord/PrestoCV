import Foundation

// MARK: - The families of the look

/// A kind of look value that `LookValuesTests` refuses outside its home (docs/design/design-system.md, "What the checks
/// hold"). The order is the order of `families` in docs/design/look-pending.json.
enum LookFamily: String, CaseIterable, Sendable {
    case type, colour, number, motion, surface, control, textSize, clamp, colourSet, symbol, tone, tapTarget, label
    case systemControl
}

/// A file and a family: the key of an entry of the exception files.
struct LookPair: Hashable, Comparable, Sendable {
    let file: String
    let family: String

    static func < (left: LookPair, right: LookPair) -> Bool {
        (left.file, left.family) < (right.file, right.family)
    }
}

/// The rules of the families, read on the skeleton of each file. A hit is one line that matches at least one pattern of a
/// family. What the rules read from the sources themselves: the type roles (the names of `static var <name>: Font` in
/// `Typography.swift`), the names the build makes for the colour sets, the modifiers of the folder whose name ends in
/// `Style`, the components of the folder that take a tap or a label and its open slots, and the views of the screens.
struct LookRules: Sendable {
    let sources: LookSources
    /// The type roles of `Typography.swift`
    let roles: [String]
    /// The names the build makes for the colour sets: the name with its first letter lowered, and without a trailing
    /// `Color` too
    let generatedNames: [String]
    /// The modifiers the folder declares in an extension of `View` whose name ends in `Style`
    let styleModifiers: Set<String>
    /// The set of pieces of the folder that take a tap, read by pattern 2 of the family `tapTarget`. A file of the
    /// folder gives its view types to the set when it holds a control of the closed list, or a call of a view already
    /// in the set: its name, then `(` or `{`. The set is read again until it stops growing. A control is read by
    /// `ControlLabels.heldControl(in:)`, and a call on the skeleton, as a whole word; the declaration of a view
    /// (`struct PageRow: View {`) is no call of it (`piecesThatTakeATap(in:)`). The set is read by file: every view of
    /// such a file is in it, also one that takes no tap, such as `FieldLabel`. A view that takes no tap and needs a
    /// smallest height in a screen gets a file of its own.
    let tappableComponents: Set<String>
    /// The label takers of the folder, with their argument labels (`ControlLabels.labelTakers(inFolder:)`)
    let labelTakers: [String: Set<String>]
    /// The types of the folder that take any content under another name than `label:`
    let openSlots: Set<String>
    /// The types declared in a screen that conform to `View`
    let screenViews: Set<String>
    /// Pattern 5 of the family `label`: an open slot, followed by a bracket or a brace
    private let openSlot: NSRegularExpression?
    /// Pattern 3 of the family `label`: a view declared in a screen, followed by a bracket
    private let screenView: NSRegularExpression?

    static let typography = LookSources.folder + "Typography.swift"
    static let colours = LookSources.folder + "Colours.swift"
    static let filledControl = LookSources.folder + "FilledControl.swift"
    static let surfaces = LookSources.folder + "Surfaces.swift"
    static let motion = LookSources.folder + "Motion.swift"
    static let tokens = LookSources.folder + "Tokens.swift"
    static let symbols = LookSources.folder + "Symbols.swift"
    /// The second home of the family `type`: the size of a large symbol, `.font(.system(size:`
    static let glyph = LookSources.folder + "Glyph.swift"
    /// The file the family `tone` reads (`aToneNeverDiffersByColourAlone`)
    static let tone = LookSources.folder + "Tone.swift"

    init(_ sources: LookSources) {
        self.sources = sources
        roles = sources.file(Self.typography).map { typography in
            typography.skeleton.matches(Self.role).map { typography.skeleton.slice($0.range(at: 1).location, NSMaxRange($0.range(at: 1))) }
        } ?? []
        generatedNames = sources.colourSets.flatMap { Self.generatedNames(of: LookSources.setName($0)) }.sorted()
        var modifiers: Set<String> = []
        for file in sources.folderFiles {
            let text = file.skeleton
            for found in text.matches(Self.viewExtension) {
                let open = NSMaxRange(found.range) - 1
                let body = text.slice(open, text.blockEnd(from: open) + 1)
                let funcs = try! NSRegularExpression(pattern: #"\bfunc\s+(\w+Style)\s*\("#)
                for function in funcs.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
                    modifiers.insert((body as NSString).substring(with: function.range(at: 1)))
                }
            }
        }
        styleModifiers = modifiers
        let folder = sources.folderFiles.map(\.skeleton)
        tappableComponents = Self.piecesThatTakeATap(in: folder)
        labelTakers = ControlLabels.labelTakers(inFolder: folder)
        openSlots = ControlLabels.openSlots(inFolder: folder)
        screenViews = Set(sources.screens.flatMap { LookStructure.viewTypes(in: $0.skeleton) })
        openSlot = openSlots.isEmpty ? nil : try! NSRegularExpression(
            pattern: #"\b("# + openSlots.sorted().map(NumberedText.escaped).joined(separator: "|") + #")\s*[({]"#
        )
        screenView = screenViews.isEmpty ? nil : try! NSRegularExpression(
            pattern: #"\b("# + screenViews.sorted().map(NumberedText.escaped).joined(separator: "|") + #")\s*\("#
        )
    }

    /// The view types of the files of the folder, given as skeletons, that take a tap (`tappableComponents`). Each step
    /// reads the set of the step before, from an empty set, until a step gives the set it read.
    static func piecesThatTakeATap(in folder: [NumberedText]) -> Set<String> {
        var pieces: Set<String> = []
        while true {
            // A call of a piece of the set: its name as a whole word, then optional spaces and `(` or `{`
            let call = pieces.isEmpty ? nil : try! NSRegularExpression(
                pattern: #"\b("# + pieces.sorted().map(NumberedText.escaped).joined(separator: "|") + #")\s*[({]"#
            )
            var step: Set<String> = []
            for text in folder {
                guard ControlLabels.heldControl(in: text) != nil
                        || call.map({ LookStructure.first($0, in: text.text) != nil }) == true else { continue }
                step.formUnion(LookStructure.viewTypes(in: text))
            }
            if step == pieces { return pieces }
            pieces = step
        }
    }

    /// The names the build makes for a colour set: its name with the first letter lowered; when the name ends in
    /// `Color`, the name without that ending too.
    static func generatedNames(of set: String) -> [String] {
        guard let first = set.first else { return [] }
        let lowered = first.lowercased() + set.dropFirst()
        if set.hasSuffix("Color") && set.count > 5 { return [lowered, String(lowered.dropLast(5))] }
        return [lowered]
    }

    // MARK: Patterns

    private static let role = try! NSRegularExpression(pattern: #"static var (\w+): Font\b"#)
    private static let viewExtension = NumberedText.lines(#"^extension\s+View\b[^{]*\{"#)

    static let hues = "red|orange|yellow|green|mint|teal|cyan|blue|indigo|purple|pink|brown|gray|black|white|accentColor"
    /// A hue as a value: the dot is a hit unless the character before it makes the word a member of a value (a word
    /// character, a closing bracket, `>`, a quote, a backtick, a backslash, `!`); after `Color` it is a hit.
    static func hue(_ names: String) -> String { #"(?:(?<![\w)\]}>"`\\!])|(?<=Color))\.("# + names + #")\b"# }
    private static let fontCall = try! NSRegularExpression(pattern: #"\bfont\("#)
    private static let typeModifiers = try! NSRegularExpression(pattern: #"\b(fontWeight|fontDesign|fontWidth|bold|italic|monospaced|monospacedDigit|textCase|kerning|tracking|lineSpacing|imageScale|symbolRenderingMode|symbolVariant|underline|strikethrough|textScale|baselineOffset)\("#)
    static func typeNames(_ roles: String) -> String {
        #"\bFont\.(?!(?:"# + roles + #")\b)|\b(UIFont|NSFont)\b|\\\.font\b|\.font\s*=|(?::|->)\s*Font\b(?!\.)"#
    }
    private static let colourPatterns: [NSRegularExpression] = [
        #"\bColor\(\s*(red|white|hue|uiColor|nsColor|cgColor)\s*:"#,
        #"\bColor\(\s*\.[A-Za-z]"#,
        #"\bColor\(\s*""#,
        #"\b(UIColor|NSColor|CGColor)\b"#,
        #"\.system(?:[A-Z][a-z]+)*(?:Background|Fill|Gray\d?|Red|Orange|Yellow|Green|Mint|Teal|Cyan|Blue|Indigo|Purple|Pink|Brown)\b"#,
        #"\bColorResource\b"#,
        #"\b(colorMultiply|grayscale|saturation|colorInvert|blendMode|preferredColorScheme|accentColor)\(|\\\.colorScheme\b"#,
    ].map { try! NSRegularExpression(pattern: $0) }
    static let number = try! NSRegularExpression(pattern: #"(?<![\w.$])(?:0[xX][0-9A-Fa-f_]+|\d[\d_]*(?:\.\d[\d_]*)?(?:[eE][+-]?\d+)?)\b"#)
    private static let platformContext = try! NSRegularExpression(pattern: #"\b(padding|frame|offset|opacity|shadow|blur|scaleEffect|rotationEffect|lineSpacing|font)\(|\b(EdgeInsets|UIEdgeInsets|NSEdgeInsets|RoundedRectangle|CGSize)\(|\b(spacing|cornerRadius|radius|lineWidth|duration|size|dash|ofSize)\s*:|\bcornerRadius\s*="#)
    private static let motionPattern = try! NSRegularExpression(pattern: #"\bwithAnimation\b|\bwithTransaction\b|\b(animation|transition|transaction|symbolEffect|contentTransition|phaseAnimator|keyframeAnimator|matchedGeometryEffect|navigationTransition|scrollTransition)\(|\bAnimation\.|\.(easeIn|easeOut|easeInOut|linear|spring|bouncy|snappy|smooth|interactiveSpring|interpolatingSpring)\b|accessibilityReduceMotion|\b(TimelineView|PhaseAnimator|KeyframeAnimator)\b|UIView\.animate"#)
    private static let surfacePattern = try! NSRegularExpression(pattern: #"\\\.(?:controlSize|defaultMinListRowHeight)\b|\b(shadow|glassEffect|blur|scaleEffect|rotationEffect|containerShape|listRow\w*|presentationBackground|buttonBorderShape|controlSize|toolbarBackground\w*)\(|\bGlassEffectContainer\b|\.(glass|glassProminent)\b|\.(ultraThin|thin|regular|thick|ultraThick)Material\b|\bMaterial\.|\bCapsule\b|\.capsule\b|\bConcentricRectangle\b|\b(Linear|Radial|Angular|Elliptical|Mesh)Gradient\b|\bGradient\(|\.gradient\b|\.(?:linear|radial|angular|elliptical|conic)Gradient\("#)
    private static let controlStyle = try! NSRegularExpression(pattern: #"\.(\w+Style)\("#)
    private static let controlType = try! NSRegularExpression(pattern: #"\b[A-Z]\w*(?:Button|Label|Toggle|Picker|List|Menu|TextField|GroupBox|Gauge|DatePicker|DisclosureGroup|Form|LabeledContent|ControlGroup|NavigationSplitView|Table|ProgressView)Style\b"#)
    private static let legalStyles: Set<String> = ["foregroundStyle", "backgroundStyle"]
    /// Two styles say what a screen is, and are legal with one value only
    static let pinnedStyles = ["formStyle": ".grouped", "navigationSplitViewStyle": ".balanced"]
    private static let textSizePattern = try! NSRegularExpression(pattern:
        #"\bisAccessibilitySize\b|\bisAccessibilityCategory\b|\.accessibility(?:[1-5]|Medium|Large|ExtraLarge|ExtraExtraLarge|ExtraExtraExtraLarge)\b"#
        + #"|\\\.(?:dynamicTypeSize|sizeCategory)\b|\b(?:DynamicTypeSize|ContentSizeCategory|UIContentSizeCategory)\b"#
        + #"|\.(?:dynamicTypeSize|preferredContentSizeCategory)\b|\b(?:UIFontMetrics|ScaledMetric)\b"#
        + #"|\b(?:AnyLayout|HStackLayout|VStackLayout|ViewThatFits)\b"#
        + #"|\b\w*(?:[tT]extSize|[sS]izeCategory|[dD]ynamicTypeSize)\w*(?:\s*(?:<=|>=)|\s+[<>]\s)"#
        + #"|\b\w*(?:[sS]izeCategory|[dD]ynamicTypeSize)\w*\s*(?:==|!=)"#
        + #"|(?:<=|>=|<|>|==|!=)\s*\.(?:xSmall|xLarge|xxLarge|xxxLarge|extraSmall|extraLarge|extraExtraLarge|extraExtraExtraLarge)\b"#)
    private static let clampPattern = try! NSRegularExpression(pattern: #"\b(lineLimit|dynamicTypeSize|minimumScaleFactor|truncationMode|allowsTightening)\(|\\\.dynamicTypeSize\s*,"#)
    /// The name of a system symbol, handed under one of its labels: only `Symbols.swift` writes one
    private static let symbolPattern = try! NSRegularExpression(
        pattern: #"\b(systemName|systemImage|systemSymbolName)\s*:"#
    )
    /// Pattern 1 of the family `tapTarget`: a tap target, a tap shape, the button trait, a gesture
    private static let tapTargetPattern = try! NSRegularExpression(pattern:
        #"\bTapTarget\b|\bcontentShape\(|\baccessibilityAddTraits\([^)\n]*\.isButton\b"#
        + #"|\b(onTapGesture|onLongPressGesture|gesture|simultaneousGesture|highPriorityGesture)\s*[({]"#
        + #"|\b(TapGesture|LongPressGesture|DragGesture|SpatialTapGesture|MagnifyGesture|RotateGesture"#
        + #"|MagnificationGesture|RotationGesture)\b"#)
    /// Pattern 1 of the family `label`: a view that builds a look
    private static let builtView = try! NSRegularExpression(pattern:
        #"\b(HStack|VStack|ZStack|LazyHStack|LazyVStack|LazyVGrid|LazyHGrid|Grid|GridRow|ViewThatFits|AnyLayout"#
        + #"|HStackLayout|VStackLayout|Spacer|Divider|Image|Circle|Rectangle|RoundedRectangle|UnevenRoundedRectangle"#
        + #"|Capsule|Ellipse|ForEach)\s*[({.]"#)
    /// Pattern 2 of the family `label`: a modifier that dresses or places
    private static let dressing = try! NSRegularExpression(pattern:
        #"\.(frame|padding(?!\(\s*toLength)|contentShape|background|overlay|clipShape|offset|border|opacity"#
        + #"|containerRelativeFrame|safeAreaPadding|scenePadding|fixedSize|layoutPriority|position|mask|badge"#
        + #"|aspectRatio|cornerRadius|clipped|hidden|scaledToFit|scaledToFill|alignmentGuide)\s*[({]"#)
    /// Pattern 4 of the family `label`: texts joined with a plus sign
    private static let joinedTexts = try! NSRegularExpression(pattern: #"\+\s*(?:Text|WholeWordsText)\b"#)
    private static let text = try! NSRegularExpression(pattern: #"\bText\("#)

    // MARK: Hits

    /// The lines of each family in one file, from 1. A file outside the app is read by no family. The family `tone`
    /// counts cases, not lines: `aToneNeverDiffersByColourAlone` reads it.
    func hits(in file: LookSources.File) -> [LookFamily: Set<Int>] {
        let path = file.path
        let screen = LookSources.isScreen(path)
        let folder = LookSources.isFolder(path)
        guard screen || folder else { return [:] }
        let text = file.skeleton
        var found: [LookFamily: Set<Int>] = [:]
        if screen || path != Self.typography {
            found[.type] = typeHits(in: text, sizedSymbolIsLegal: path == Self.glyph)
        }
        if screen || (path != Self.colours && path != Self.filledControl) {
            found[.colour] = colourHits(in: text, blackIsLegal: path == Self.surfaces)
        }
        found[.number] = numberHits(in: text, path: path, screen: screen)
        if screen || path != Self.motion {
            found[.motion] = text.lines(matching: Self.motionPattern)
        }
        if screen {
            found[.surface] = text.lines(matching: Self.surfacePattern)
            found[.control] = controlHits(in: text)
            found[.textSize] = text.lines(matching: Self.textSizePattern)
            found[.clamp] = text.lines(matching: Self.clampPattern)
            found[.tapTarget] = text.lines(matching: Self.tapTargetPattern)
                .union(ControlLabels.framesOnControls(in: text, components: tappableComponents))
            found[.label] = Set(labelHits(in: text).keys)
            found[.systemControl] = Set(ControlLabels.systemControlHits(in: text).map(\.line))
        }
        if path != Self.symbols {
            found[.symbol] = text.lines(matching: Self.symbolPattern)
        }
        return found
    }

    /// Pattern 1 of the family `type`: a `font(` call whose argument is not a role, nor a choice between two roles (in
    /// `Glyph.swift`, nor a size that starts `.system(size:`); then the modifiers of type, and the names of fonts.
    private func typeHits(in text: NumberedText, sizedSymbolIsLegal: Bool) -> Set<Int> {
        let roleNames = roles.map(NumberedText.escaped).joined(separator: "|")
        let names = roleNames.isEmpty ? "(?!x)x" : roleNames
        let role = #"(?:Font)?\.(?:"# + names + ")"
        var lines: Set<Int> = []
        for call in text.matches(Self.fontCall) {
            let argument = text.arguments(after: NSMaxRange(call.range)).trimmingCharacters(in: .whitespacesAndNewlines)
            if NumberedText.whole(argument, matches: role) { continue }
            if NumberedText.whole(argument, matches: #"[^?]+\?\s*"# + role + #"\s*:\s*"# + role) { continue }
            if sizedSymbolIsLegal && argument.hasPrefix(".system(size:") { continue }
            lines.insert(text.line(at: call.range.location))
        }
        lines.formUnion(text.lines(matching: Self.typeModifiers))
        lines.formUnion(text.lines(matching: try! NSRegularExpression(pattern: Self.typeNames(names))))
        return lines
    }

    /// The family `colour`: a hue as a value (not in the pattern of a `case` line), a colour built from numbers or from
    /// a name, a platform colour, a colour resource, an effect on colour, and a name the build makes for a colour set.
    private func colourHits(in text: NumberedText, blackIsLegal: Bool) -> Set<Int> {
        var lines: Set<Int> = []
        let hue = try! NSRegularExpression(pattern: Self.hue(Self.hues))
        for found in text.matches(hue) {
            let word = (text.text as NSString).substring(with: found.range(at: 1))
            if blackIsLegal && word == "black" { continue }
            if inCasePattern(text, found.range.location) { continue }
            lines.insert(text.line(at: found.range.location))
        }
        for pattern in Self.colourPatterns { lines.formUnion(text.lines(matching: pattern)) }
        if !generatedNames.isEmpty {
            let generated = try! NSRegularExpression(pattern: Self.hue(generatedNames.map(NumberedText.escaped).joined(separator: "|")))
            for found in text.matches(generated) where !inCasePattern(text, found.range.location) {
                lines.insert(text.line(at: found.range.location))
            }
        }
        return lines
    }

    /// Whether `location` stands in the pattern of a line that starts with `case`: before the first colon of depth zero
    /// (round, square and curly brackets count). There a hue word is a case of an enum of ours; after that colon it is a
    /// value. A `case` line with no such colon is a pattern whole (`case red, green`).
    private func inCasePattern(_ text: NumberedText, _ location: Int) -> Bool {
        let start = text.lineStart(location)
        let before = text.slice(start, location)
        guard NumberedText.whole(before, matches: #"\s*case\b.*"#) else { return false }
        guard let keyword = before.range(of: "case") else { return false }
        var depth = 0
        var offset = start + before[..<keyword.upperBound].utf16.count
        while offset < text.units.count, text.units[offset] != 10 {
            switch text.units[offset] {
            case 40, 91, 123: depth += 1
            case 41, 93, 125: depth -= 1
            case 58 where depth == 0: return location < offset
            default: break
            }
            offset += 1
        }
        return true
    }

    /// The family `number`: a literal other than 0 and 1. In a screen outside `Platform` every one; in `Platform` one on a
    /// line with a look context; in the folder one that is not on a `static let` line, outside the home files.
    private func numberHits(in text: NumberedText, path: String, screen: Bool) -> Set<Int> {
        var lines: Set<Int> = []
        for found in text.matches(Self.number) {
            let literal = (text.text as NSString).substring(with: found.range)
            if let value = Self.value(ofLiteral: literal), value == 0 || value == 1 { continue }
            let number = text.line(at: found.range.location)
            let line = text.lineText(number)
            if path.hasPrefix(LookSources.platform) {
                if Self.platformContext.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil { lines.insert(number) }
            } else if screen {
                lines.insert(number)
            } else {
                if line.contains("static let") || [Self.tokens, Self.typography, Self.motion].contains(path) { continue }
                lines.insert(number)
            }
        }
        return lines
    }

    /// The value of a numeric literal, read without its underscores; nil when it cannot be read.
    static func value(ofLiteral literal: String) -> Double? {
        let text = literal.replacingOccurrences(of: "_", with: "")
        if text.lowercased().hasPrefix("0x") { return Int(text.dropFirst(2), radix: 16).map(Double.init) }
        return Double(text)
    }

    /// The family `control`: a style of a control, but for the two legal ones, the modifiers of the folder and the two
    /// pinned values; and a style built by its type name.
    private func controlHits(in text: NumberedText) -> Set<Int> {
        var lines: Set<Int> = []
        for found in text.matches(Self.controlStyle) {
            let name = (text.text as NSString).substring(with: found.range(at: 1))
            if Self.legalStyles.contains(name) || styleModifiers.contains(name) { continue }
            if let pinned = Self.pinnedStyles[name],
               text.arguments(after: NSMaxRange(found.range)).trimmingCharacters(in: .whitespacesAndNewlines) == pinned { continue }
            lines.insert(text.line(at: found.range.location))
        }
        return lines.union(text.lines(matching: Self.controlType))
    }

    // MARK: Labels

    /// What a hit of the family `label` is, for its message.
    enum LabelHit: Equatable, Sendable {
        /// A line of the label matches one of the five patterns
        case built(control: String)
        /// The label closure holds more than one view statement
        case views(control: String, count: Int)
        /// The label is a name that the file gives no body to read
        case unreadName(control: String, name: String)
    }

    /// The controls whose labels the family `label` reads: the system's, and the label takers of the folder.
    var labelControls: [String: Set<String>] {
        ControlLabels.systemControls.merging(labelTakers) { _, taker in taker }
    }

    /// The hits of the family `label` in a skeleton, by line from 1: a line of a label that one of the five patterns
    /// refuses, and the first line of a label that holds more than one view or is a name with no body to read. A line
    /// keeps the first reason found.
    func labelHits(in text: NumberedText) -> [Int: LabelHit] {
        var hits: [Int: LabelHit] = [:]
        for label in ControlLabels.labels(in: text, of: labelControls) {
            for (number, line) in label.text.sorted(by: { $0.key < $1.key }) where refuses(line, in: label.control) {
                if hits[number + 1] == nil { hits[number + 1] = .built(control: label.control) }
            }
            if let views = label.views, views > 1, hits[label.firstLine + 1] == nil {
                hits[label.firstLine + 1] = .views(control: label.control, count: views)
            }
            if let name = label.unreadName, hits[label.firstLine + 1] == nil {
                hits[label.firstLine + 1] = .unreadName(control: label.control, name: name)
            }
        }
        return hits
    }

    /// Whether a line of the label of `control` matches one of the five patterns: a view that builds a look, a
    /// modifier that dresses or places, a view declared in a screen, texts joined (with a plus sign, or a `Text` inside
    /// the brackets of a `Text`), an open slot of the folder in the label of a control that is no label taker.
    private func refuses(_ line: String, in control: String) -> Bool {
        let range = NSRange(location: 0, length: line.utf16.count)
        if Self.builtView.firstMatch(in: line, range: range) != nil
            || Self.dressing.firstMatch(in: line, range: range) != nil
            || Self.joinedTexts.firstMatch(in: line, range: range) != nil {
            return true
        }
        for found in Self.text.matches(in: line, range: range) {
            let open = String.Index(utf16Offset: NSMaxRange(found.range), in: line)
            let arguments = SwiftCode.arguments(of: line, from: open)
            if LookStructure.first(Self.text, in: arguments) != nil { return true }
        }
        if labelTakers[control] == nil, let openSlot, openSlot.firstMatch(in: line, range: range) != nil { return true }
        return screenView.map { $0.firstMatch(in: line, range: range) != nil } ?? false
    }

    // MARK: Colour sets

    /// The colour sets that no role reads: the folder holds no `ColorResource(name: "<set>"` in its code. The build's
    /// global accent, `AccentColor`, needs no reader.
    func setsWithoutReader() -> [String] {
        let code = sources.folderFiles.map(\.code).joined(separator: "\n")
        return sources.colourSets.filter { folder in
            let name = LookSources.setName(folder)
            guard name != "AccentColor" else { return false }
            return !Self.reads(colourSet: name, in: code)
        }
    }

    /// Whether `code` (comments blanked, the text of strings kept) reads the colour set `name`:
    /// `ColorResource(name: "<name>"`, written as SPEC.md writes it, one space after the colon. Another spacing is no
    /// reader, so the set is reported and the reader is written in that one form.
    static func reads(colourSet name: String, in code: String) -> Bool {
        NumberedText.contains(code, #"ColorResource\(name: ""# + NumberedText.escaped(name) + #"""#)
    }

    /// Every pair of file and family with a hit, with its lines; a colour set with no reader counts one hit of the family
    /// `colourSet`.
    func allHits() -> [LookPair: [Int]] {
        var all: [LookPair: [Int]] = [:]
        for file in sources.files {
            for (family, lines) in hits(in: file) where !lines.isEmpty {
                all[LookPair(file: file.path, family: family.rawValue)] = lines.sorted()
            }
        }
        for set in setsWithoutReader() {
            all[LookPair(file: set, family: LookFamily.colourSet.rawValue)] = [1]
        }
        return all
    }
}

extension NumberedText {
    /// The UTF-16 offset of the start of the line of `location`.
    func lineStart(_ location: Int) -> Int {
        var start = min(location, units.count)
        while start > 0 && units[start - 1] != 10 { start -= 1 }
        return start
    }
}
