import Foundation

/// A text in the form `DocumentCompleteness` compares: the same form for a text of the document and for the text read
/// back from its PDF, which are not the same characters even when the page shows every one of them (ADR 0051).
///
/// A PDF keeps glyphs, and a reader works the characters out from them. So a character may come back as another one the
/// font draws with the same glyph (工 as the radical ⼯, ▸ as ‣, é as one character or two), an invisible one does not
/// come back, and an emoji, or "▪" in some fonts, is a picture with no text at all. The form undoes the first two, and
/// takes the signs out to be counted. A design's capitals are the font's, and some letters have none of their own ("Weiß"
/// prints as "WEISS"), so the form takes a text through its capitals.
struct ReadBackText {
    /// What is left to compare, cut at each sign: the words after a picture may come back on another line than those
    /// before it. Lower case, one character for all those a font may draw alike; whitespace is kept.
    let stretches: [[Unicode.Scalar]]
    /// How often the text has each sign that may be a picture, without its variation selector.
    let signs: [Character: Int]

    /// What an inspector writes for a picture the page draws (U+FFFC, the object replacement character).
    static let picture: Character = "\u{FFFC}"

    init(_ text: String) {
        var stretches = [""], signs: [Character: Int] = [:]
        for character in text {
            if Self.mayBeAPicture(character) {
                signs[Self.withoutSelector(character), default: 0] += 1
                stretches.append("")
            } else {
                stretches[stretches.count - 1].append(character)
            }
        }
        self.signs = signs
        self.stretches = stretches.map {
            Self.inOneCase($0.precomposedStringWithCompatibilityMapping).precomposedStringWithCanonicalMapping
                .unicodeScalars.compactMap(Self.compared)
        }
    }

    /// The text in one case and nothing else: what a document with words written from right to left is compared by.
    init(asItIs text: String) {
        stretches = [Array(Self.inOneCase(text).unicodeScalars)]
        signs = [:]
    }

    /// The form that a document of `texts` and the text of its PDF are compared in: one for all of them.
    static func form(for texts: [String]) -> (String) -> ReadBackText {
        texts.contains(where: isRightToLeft) ? { ReadBackText(asItIs: $0) } : { ReadBackText($0) }
    }

    /// The words of each stretch.
    var words: [[ArraySlice<Unicode.Scalar>]] { stretches.map { $0.split(whereSeparator: \.properties.isWhitespace) } }

    private static func inOneCase(_ text: String) -> String { text.uppercased().lowercased() }

    /// Whether `text` has a letter of a script written from right to left.
    static func isRightToLeft(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in rightToLeft.contains { $0.contains(scalar.value) } }
    }

    /// The blocks of Hebrew, Arabic and the scripts like them, with the shapes of their letters.
    private static let rightToLeft: [ClosedRange<UInt32>] = [
        0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFC, 0x10800...0x10FFF, 0x1E800...0x1EFFF,
    ]

    /// Whether the system may draw `character` in its colour font: an emoji, alone or joined, or a sign that is one in
    /// some fonts ("▪", "✔"). The digits, "#" and "*" are only inside a keycap.
    static func mayBeAPicture(_ character: Character) -> Bool {
        if character == picture { return true }
        let scalars = character.unicodeScalars
        if scalars.contains("\u{20E3}") { return true }
        return scalars.contains { $0.properties.isEmoji && !$0.isASCII }
            && (scalars.contains("\u{FE0F}") || !alwaysText.contains(character))
    }

    /// The emoji characters that every font scheme drew as text, and PDFKit read back, on iOS 26.5 and 27.0.
    private static let alwaysText: Set<Character> = [
        "©", "®", "™", "↔", "♀", "♂", "♠", "♣", "♥", "♦", "⚕", "➡",
    ]

    private static func withoutSelector(_ character: Character) -> Character {
        let scalars = character.unicodeScalars.filter { $0 != "\u{FE0F}" && $0 != "\u{FE0E}" }
        return scalars.isEmpty ? character : Character(String(String.UnicodeScalarView(scalars)))
    }

    /// The scalar that stands for `scalar`, or nil for an invisible one, which leaves no trace in a PDF's text.
    private static func compared(_ scalar: Unicode.Scalar) -> Unicode.Scalar? {
        let properties = scalar.properties
        if properties.isWhitespace { return scalar }
        if properties.isDefaultIgnorableCodePoint { return nil }
        return drawnAlike[scalar] ?? scalar
    }

    /// The characters a system font draws with one glyph, each with the one that stands for it. Measured with PDFKit on
    /// iOS 26.5, iOS 27.0 and macOS 27 in the three font schemes, over the Latin, Greek, Cyrillic and CJK blocks; the
    /// radicals that Unicode's compatibility mapping already turns into their characters are not here.
    private static let drawnAlike: [Unicode.Scalar: Unicode.Scalar] = {
        let alike: [(Unicode.Scalar, String)] = [
            // Letters.
            ("đ", "ð"), ("ț", "ţ"), ("ə", "ǝә"), ("σ", "ςʃ"), ("к", "ĸ"), ("ӡ", "ʒ"), ("δ", "∆"),
            // Punctuation and list marks.
            ("'", "’ʼ"), ("-", "‐"), ("/", "⁄∕"), ("·", "∙⋅"), ("*", "✽"), ("~", "〜"), ("‣", "▸"), ("▷", "▹"),
            ("◁", "◃"), ("△", "▵"), ("▽", "▿"), ("◆", "⬥⬩"), ("◇", "⬦"), ("‹", "❮"), ("›", "❯"), ("(", "❨"), (")", "❩"), ("{", "❴"), ("}", "❵"),
            ("↵", "↲"),
            // The characters of the supplement of CJK radicals.
            ("丬", "⺦"), ("乚", "⺃"), ("亀", "⻲"), ("兀", "⺎"), ("卤", "⻧"), ("尢", "⺐"), ("尣", "⺏"), ("巳", "⺒"), ("幺", "⺓"),
            ("彐", "⺕"), ("彑", "⺔"), ("攵", "⺙"), ("斉", "⻫"), ("旡", "⺛"), ("歯", "⻭"), ("歺", "⺞"), ("民", "⺠"), ("氺", "⺢"),
            ("爫", "⺤"), ("犭", "⺨"), ("糹", "⺯"), ("罒", "⺫"), ("罓", "⺱"), ("耂", "⺹"), ("肀", "⺺"), ("艹", "⺾"), ("虎", "⻁"),
            ("西", "⻄"), ("覀", "⻃"), ("见", "⻅"), ("角", "⻆"), ("贝", "⻉"), ("车", "⻋"), ("辶", "⻌"), ("長", "⻑"), ("镸", "⻒"),
            ("长", "⻓"), ("门", "⻔"), ("阝", "⻖"), ("青", "⻘"), ("韦", "⻙"), ("页", "⻚"), ("风", "⻛"), ("飞", "⻜"), ("食", "⻝"),
            ("飠", "⻟"), ("马", "⻢"), ("骨", "⻣"), ("鬼", "⻤"), ("鱼", "⻥"), ("鸟", "⻦"), ("麦", "⻨"), ("黄", "⻩"), ("黾", "⻪"),
            ("齐", "⻬"), ("齿", "⻮"), ("龙", "⻰"), ("龜", "⻱"), ("幐", "㬺"), ("槩", "㮣"), ("胶", "㬵"),
        ]
        let pairs = alike.flatMap { one, others in others.unicodeScalars.map { ($0, one) } }
        return Dictionary(pairs, uniquingKeysWith: { one, _ in one })
    }()
}
