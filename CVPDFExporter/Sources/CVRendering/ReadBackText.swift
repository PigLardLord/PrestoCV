import Foundation

/// A text in the form `DocumentCompleteness` compares: the same form for a text of the document and for the text read
/// back from its PDF, which are not the same characters even when the page shows every one of them (#1041).
///
/// A PDF keeps glyphs, and a reader works the characters out from them. So a character may come back as another one the
/// font draws with the same glyph (工 as the radical ⼯, ▸ as ‣, é as one character or two), an invisible one does not
/// come back, and a colour sign (an emoji, and "▪" or "✔" when the system draws them as one) is a picture with no text
/// at all. The form undoes the first two, and takes the signs out to be counted.
struct ReadBackText {
    /// What is left to compare: lower case, whitespace kept, one character for all those a font may draw alike.
    var scalars: [Unicode.Scalar] { Array(stretches.joined(separator: [" "])) }
    /// The same, cut at each sign: the words after a picture may come back on another line than those before it.
    private let stretches: [[Unicode.Scalar]]
    /// The signs that may be pictures: each one the text holds, and each picture an inspector reports.
    let signs: Int

    /// Whether the text holds Arabic letters as the shapes a font draws them in (U+FB50 to U+FEFC). Of a font whose letters
    /// come back so, "لا" comes back as a letter too, never as a mark.
    let hasArabicShapes: Bool

    /// What an inspector writes for a picture the page draws (U+FFFC, the object replacement character).
    static let picture: Character = "\u{FFFC}"

    /// A text of the document.
    init(document text: String) { self.init(text, isSign: Self.mayBeAPicture) }

    /// The text read back from a PDF: a sign is there as its character or as a picture, whichever the system drew.
    init(pdf text: String) { self.init(text) { $0 == Self.picture || Self.mayBeAPicture($0) } }

    private init(_ text: String, isSign: (Character) -> Bool) {
        hasArabicShapes = text.unicodeScalars.contains { (0xFB50...0xFDFF).contains($0.value) || (0xFE70...0xFEFC).contains($0.value) }
        var stretches = [""]
        for character in text {
            if isSign(character) { stretches.append("") } else { stretches[stretches.count - 1].append(character) }
        }
        signs = stretches.count - 1
        self.stretches = stretches.map {
            $0.precomposedStringWithCompatibilityMapping.lowercased().unicodeScalars.compactMap(Self.compared)
        }
    }

    /// Whether the system may draw `character` in its colour font: an emoji, alone or joined, or a sign that is one in
    /// some fonts ("▪", "✔", "©"). The digits, "#" and "*" are only inside a keycap.
    static func mayBeAPicture(_ character: Character) -> Bool {
        character.unicodeScalars.contains { ($0.properties.isEmoji && !$0.isASCII) || $0 == "\u{20E3}" }
    }

    /// The scalar that stands for `scalar`, or nil for an invisible one, which leaves no trace in a PDF's text.
    private static func compared(_ scalar: Unicode.Scalar) -> Unicode.Scalar? {
        let properties = scalar.properties
        if properties.isWhitespace { return scalar }
        if properties.isDefaultIgnorableCodePoint { return nil }
        return drawnAlike[scalar] ?? scalar
    }

    /// Whether `scalar` is in the blocks of Hebrew and Arabic (and the scripts between them).
    static func isRightToLeft(_ scalar: Unicode.Scalar) -> Bool { (0x0590...0x08FF).contains(scalar.value) }

    /// The characters a system font draws with one glyph, or an Arabic letter with the glyph of its dotless shape, each
    /// with the one that stands for it. Measured with PDFKit on iOS 26.5, iOS 27.0 and macOS 27 in the three font schemes, over the
    /// Latin, Greek, Cyrillic, Arabic and CJK blocks; the radicals that Unicode's compatibility mapping already turns into
    /// their characters are not here.
    private static let drawnAlike: [Unicode.Scalar: Unicode.Scalar] = {
        let alike: [(Unicode.Scalar, String)] = [
            // Letters.
            ("đ", "ð"), ("ț", "ţ"), ("ə", "ǝә"), ("σ", "ςʃ"), ("к", "ĸ"), ("ӡ", "ʒ"), ("δ", "∆"),
            // Punctuation and list marks.
            ("'", "’ʼ"), ("-", "‐"), ("/", "⁄∕"), ("·", "∙⋅"), ("*", "✽"), ("~", "〜"), ("‣", "▸"), ("▷", "▹"), ("◁", "◃"), ("△", "▵"),
            ("▽", "▿"), ("◆", "⬥⬩"), ("◇", "⬦"), ("‹", "❮"), ("›", "❯"), ("(", "❨"), (")", "❩"), ("{", "❴"), ("}", "❵"),
            ("↵", "↲"),
            // The characters of the supplement of CJK radicals.
            ("丬", "⺦"), ("乚", "⺃"), ("亀", "⻲"), ("兀", "⺎"), ("卤", "⻧"), ("尢", "⺐"), ("尣", "⺏"), ("巳", "⺒"), ("幺", "⺓"),
            ("彐", "⺕"), ("彑", "⺔"), ("攵", "⺙"), ("斉", "⻫"), ("旡", "⺛"), ("歯", "⻭"), ("歺", "⺞"), ("民", "⺠"), ("氺", "⺢"),
            ("爫", "⺤"), ("犭", "⺨"), ("糹", "⺯"), ("罒", "⺫"), ("罓", "⺱"), ("耂", "⺹"), ("肀", "⺺"), ("艹", "⺾"), ("虎", "⻁"),
            ("西", "⻄"), ("覀", "⻃"), ("见", "⻅"), ("角", "⻆"), ("贝", "⻉"), ("车", "⻋"), ("辶", "⻌"), ("長", "⻑"), ("镸", "⻒"),
            ("长", "⻓"), ("门", "⻔"), ("阝", "⻖"), ("青", "⻘"), ("韦", "⻙"), ("页", "⻚"), ("风", "⻛"), ("飞", "⻜"), ("食", "⻝"),
            ("飠", "⻟"), ("马", "⻢"), ("骨", "⻣"), ("鬼", "⻤"), ("鱼", "⻥"), ("鸟", "⻦"), ("麦", "⻨"), ("黄", "⻩"), ("黾", "⻪"),
            ("齐", "⻬"), ("齿", "⻮"), ("龙", "⻰"), ("龜", "⻱"), ("幐", "㬺"), ("槩", "㮣"), ("胶", "㬵"),
            // Arabic letters by their dotless shape: the dots are glyphs of their own, with no character.
            ("\u{066E}", "بتثپٹٺٻټٽٿڀنںيىیې"), ("ح", "جخچڃڄځڂڅڇ"), ("ط", "ظ"), ("ه", "ھ"), ("ع", "غ"), ("\u{06A1}", "فقڤٯ"),
        ]
        let pairs = alike.flatMap { one, others in others.unicodeScalars.map { ($0, one) } }
        return Dictionary(pairs, uniquingKeysWith: { one, _ in one })
    }()
}

// MARK: - The needles of a document's text

extension ReadBackText {
    /// Whether the text has a letter of a script written from right to left.
    var isRightToLeft: Bool { stretches.contains(where: Self.isRightToLeft) }

    private static func isRightToLeft(_ stretch: [Unicode.Scalar]) -> Bool {
        stretch.contains { isRightToLeft($0) && isLetter($0) }
    }

    private static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isAlphabetic || scalar.properties.numericType != nil
    }

    /// What the PDF's text must hold of a document's text, each needle in one piece and without whitespace.
    ///
    /// A text is one needle, or one for each stretch between its signs. In a document with words written from right to
    /// left (`inAnyOrder`) it is one for each word: a line that mixes directions is read back as the page shows it, from
    /// left to right, so its words come in another order, those of the text beside it included ("03/2019 – Present" as
    /// "Present – 03/2019"). Beside a word written from right to left the brackets and the stops move too, and are not
    /// looked for.
    func needles(inAnyOrder: Bool) -> [Needle] {
        stretches.flatMap { stretch -> [[Unicode.Scalar]] in
            if Self.isRightToLeft(stretch) { return Self.words(of: stretch) }
            let parts = stretch.split { $0.properties.isWhitespace }.map(Array.init)
            return inAnyOrder || parts.isEmpty ? parts : [Array(parts.joined())]
        }.map(Needle.init)
    }

    /// The words and the numbers of a text that mixes directions, without its punctuation.
    private static func words(of stretch: [Unicode.Scalar]) -> [[Unicode.Scalar]] {
        var words: [[Unicode.Scalar]] = [], previous: Unicode.Scalar?
        for scalar in stretch {
            guard isLetter(scalar) || scalar.properties.generalCategory == .nonspacingMark else { previous = nil; continue }
            if let last = previous, isRightToLeft(last) == isRightToLeft(scalar) {
                words[words.count - 1].append(scalar)
            } else {
                words.append([scalar])
            }
            previous = scalar
        }
        return words
    }

    /// A stretch of a document's text to find in the PDF's text, neither with whitespace.
    ///
    /// Only an Arabic word may have letters that cannot be read. Its fonts draw some letters together, and the dots of
    /// others, with glyphs that have no character: each comes back as one meaningless mark. So a mark may follow a letter,
    /// or stand for up to `lettersInAMark` letters; every other letter must be there, in its order.
    struct Needle: Hashable {
        static let lettersInAMark = 3

        let scalars: [Unicode.Scalar]
        /// How many of its letters marks may stand for: none outside Arabic, half of them in an Arabic word, and all of
        /// them in one so short that a single mark may be the whole of it ("لا").
        private let unreadAtMost: Int
        let isArabic: Bool

        init(_ scalars: [Unicode.Scalar]) {
            self.scalars = scalars
            isArabic = scalars.contains { (0x0600...0x08FF).contains($0.value) && $0.properties.isAlphabetic }
            unreadAtMost = scalars.count <= Self.lettersInAMark ? scalars.count : scalars.count / 2
        }

        /// Where the needle ends in `text` when it starts at `start`, and how many of its letters are not read there; nil
        /// when it is not there.
        func match(in text: [Unicode.Scalar], at start: Int) -> (end: Int, unread: Int)? {
            guard isArabic else {
                let end = start + scalars.count
                guard text[start] == scalars[0], end <= text.count, text[start..<end].elementsEqual(scalars) else { return nil }
                return (end, 0)
            }
            // The fewest unread letters for each number of letters placed, after the text read so far.
            var placed = [0: 0], best: (end: Int, unread: Int)?, position = start
            while position < text.count, position - start < 2 * scalars.count, !placed.isEmpty {
                placed = self.placed(after: placed, reading: text[position])
                position += 1
                if let unread = placed[scalars.count], unread < best?.unread ?? .max { best = (position, unread) }
            }
            return best
        }

        private func placed(after placed: [Int: Int], reading scalar: Unicode.Scalar) -> [Int: Int] {
            var next: [Int: Int] = [:]
            func reach(_ count: Int, unread: Int) {
                if unread <= unreadAtMost { next[count] = min(next[count] ?? unread, unread) }
            }
            let isMark = !ReadBackText.isRightToLeft(scalar)
            for (count, unread) in placed where count < scalars.count {
                if scalars[count] == scalar { reach(count + 1, unread: unread) }
                guard isMark else { continue }
                if count > 0 { reach(count, unread: unread) }
                for letters in 1...Self.lettersInAMark where count + letters <= scalars.count {
                    reach(count + letters, unread: unread + letters)
                }
            }
            return next
        }
    }
}
