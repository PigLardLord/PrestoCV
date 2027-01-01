import Testing
@testable import CVRendering

/// #1041: what PDFKit reads back from a printed page is not the text that was printed, though the page shows every sign.
/// The readings here were measured on PDFs the real renderer printed in simulators.
@Suite("#1041 · signs and scripts that are not read back as they were printed")
struct ReadBackTextTests {
    /// A text printed as a CV's summary, and what came back for it.
    struct Reading: Sendable, CustomTestStringConvertible {
        let what: String, printed: String, read: String, pictures: Int
        var testDescription: String { what }

        init(_ what: String, _ printed: String, _ read: String, pictures: Int = 0) {
            self.what = what; self.printed = printed; self.read = read; self.pictures = pictures
        }

        /// The document's texts, and the text of its page with `pictures` pictures and `body` for the summary.
        var nodes: [String] { ["Ada Lovelace", "Profile", printed, "Skills", "Mathematics"] }
        func page(body: String? = nil, pictures: Int? = nil) -> String {
            "Ada Lovelace\nPROFILE\n\(body ?? read)\nSKILLS\nMathematics\n"
                + String(repeating: "\u{FFFC}", count: pictures ?? self.pictures)
        }
    }

    static let readings = [
        Reading("small square, system, iOS 27.0", "▪ uno",
                "uno", pictures: 1),
        Reading("small square, serif, iOS 27.0", "▪ uno",
                "▪ uno"),
        Reading("small square middle, system, iOS 27.0", "uno ▪ due ▪ tre",
                "uno due tre", pictures: 2),
        Reading("play, serif, iOS 27.0", "▶ uno",
                "uno", pictures: 1),
        Reading("small triangle, system, iOS 27.0", "▸ uno",
                "‣ uno"),
        Reading("heavy check, system, iOS 27.0", "✔ uno",
                "uno", pictures: 1),
        Reading("copyright FE0F, system, iOS 27.0", "©\u{FE0F} uno",
                "uno", pictures: 1),
        Reading("rocket alone, system, iOS 27.0", "🚀",
                "", pictures: 1),
        Reading("rocket glued, system, iOS 27.0", "uno🚀due",
                "uno due", pictures: 1),
        Reading("three emoji, system, iOS 27.0", "🚀📱🎯 uno",
                "uno", pictures: 3),
        Reading("two flags, system, iOS 27.0", "🇮🇹🇩🇪 uno",
                "uno", pictures: 2),
        Reading("skin tone, system, iOS 27.0", "👍🏽 uno",
                "uno", pictures: 1),
        Reading("family, system, iOS 27.0", "👨\u{200D}👩\u{200D}👧 uno",
                "uno", pictures: 1),
        Reading("technologist, system, iOS 27.0", "👩🏽\u{200D}💻 uno",
                "uno", pictures: 1),
        Reading("keycap two, system, iOS 27.0", "1\u{FE0F}⃣ uno 2\u{FE0F}⃣ due",
                "uno due", pictures: 2),
        Reading("emoji cv, system, iOS 27.0", """
                🎯 Obiettivi raggiunti 💪🏻\n▪ Vendite +20% 📈\n▸ Clienti ❤\u{FE0F} 100 ✅\n1\u{FE0F}⃣ Primo #1 *bell\
                o*
                """,
                "Obiettivi raggiunti\nVendite +20%\n‣ Clienti 100\nPrimo #1 *bello*", pictures: 7),
        Reading("chinese mixed, system, iOS 27.0", "Engineer 软件工程师 in Rome",
                "Engineer 软件\u{2F2F}程师 in Rome"),
        Reading("radicals, system, iOS 27.0", "一 二 人 大 水 火 山 日 月 木 金 土 工 文 方 高 黄 黑 鼻 龍",
                """
                \u{2F00} \u{2F06} \u{2F08} \u{2F24} \u{2F54} \u{2F55} \u{2F2D} \u{2F47} \u{2F49} \u{2F4A} \u{2FA6}\
                 \u{2F1F} \u{2F2F} \u{2F42} \u{2F45} \u{2FBC} \u{2EE9} \u{2FCA} \u{2FD0} \u{2FD3}
                """),
        Reading("japanese mixed, system, iOS 27.0", "Lingua 日本語 base",
                "Lingua \u{2F47}本語 base"),
        Reading("ja cv, system, iOS 27.0", "株式会社日立製作所で経理を担当（2015年〜2018年）。Excel・簿記２級、TOEIC 800点。",
                "株式会社\u{2F47}\u{2F74}製作所で経理を担当（2015年〜2018年）。Excel・簿記２級、TOEIC 800点。"),
        Reading("korean mixed, system, iOS 27.0", "Lingua 한국어 base",
                "Lingua 한국어 base"),
        Reading("decomposed, system, iOS 27.0", "perche\u{0301} Mu\u{0308}ller",
                "perché Müller"),
        Reading("ligature fi, system, iOS 27.0", "\u{FB01}ne o\u{FB03}ce",
                "fine o\u{FB03}ce\nSK"),
        Reading("soft hyphen, system, iOS 27.0", "soft\u{00AD}ware",
                "software"),
        Reading("zwsp, system, iOS 27.0", "zero\u{200B}width",
                "zerowidth"),
        Reading("rare latin, system, iOS 27.0", "Łódź ðə ŋ Ǆ ŉ",
                "Łódź ðǝ ŋ Ǆ ŉ\nS"),
    ]

    private func missing(_ page: String, _ nodes: [String]) -> [String] {
        DocumentCompleteness.missing(in: page, expected: nodes)
    }

    @Test("a page that shows the whole text is complete, however it is read back", arguments: readings)
    func complete(_ reading: Reading) {
        #expect(missing(reading.page(), reading.nodes) == [])
    }

    @Test("a page without the text is incomplete", arguments: readings)
    func withoutTheText(_ reading: Reading) {
        #expect(missing(reading.page(body: "", pictures: 0), reading.nodes) == [reading.printed])
    }

    @Test("a text the document holds twice and the page once is missing", arguments: readings)
    func heldTwice(_ reading: Reading) {
        #expect(missing(reading.page(), reading.nodes + [reading.printed]) == [reading.printed])
    }

    @Test("a page with a picture less than the signs is incomplete", arguments: readings.filter { $0.pictures > 0 })
    func aPictureLess(_ reading: Reading) {
        #expect(missing(reading.page(pictures: reading.pictures - 1), reading.nodes) == [reading.printed])
    }

    @Test("every text with a sign is named when a picture is missing, and only those")
    func namesTheTextsWithASign() {
        #expect(missing("Uno\nDue\nTre\n\u{FFFC}", ["Uno 🚀", "Due", "🎯 Tre"]) == ["Uno 🚀", "🎯 Tre"])
        #expect(missing("Uno\nTre\n\u{FFFC}", ["Uno 🚀", "Due", "Tre"]) == ["Due"])
        #expect(missing("Uno\nTre", ["Uno 🚀", "Due", "Tre"]) == ["Uno 🚀", "Due"])
    }

    @Test("a picture stands for a sign only, never for a letter, a digit or a list mark the system writes")
    func picturesStandForSignsOnly() {
        for text in ["a", "1", "#", "*", "●", "→", "→ uno", "中"] {
            #expect(missing("\u{FFFC}", [text]) == [text])
        }
    }

    @Test("a letter less, or another letter, is not the same text", arguments: [
        ("perché", "perche"), ("casa", "cassa"), ("Straße", "Strase"), ("Łódź", "Lodz"), ("иней", "инеи"),
        ("工程师", "工师"), ("日本語", "目本語"), ("한국어", "한국"), ("\u{F0B7} uno", "\u{0} uno"),
    ])
    func anotherText(printed: String, read: String) {
        #expect(missing(read, [printed]) == [printed])
    }

    /// Printed by the Compact design in the system fonts (iOS 27.0): the words after a picture, on a line of their own.
    @Test("the words after a picture may come back further down, and all of them are needed")
    func wordsAfterAPicture() {
        let list = "Saldo telai\n‣ Controllo i giunti ● Leggo i disegni\n▶ © 2019 ™\nogni giorno\n\u{FFFC}"
        let check = "▸ Controllo i giunti ✅ ogni giorno"
        #expect(missing(list, ["Saldo telai", check, "● Leggo i disegni"]) == [])
        #expect(missing(list.replacing("ogni giorno", with: "ogni"), ["Saldo telai", check, "● Leggo i disegni"]) == [check])
    }

    @Test("the words of a text keep their order, with a sign between them too")
    func theOrderOfTheWords() {
        #expect(missing("due uno", ["uno due"]) == ["uno due"])
        #expect(missing("due\nuno\n\u{FFFC}", ["uno 🚀 due"]) == ["uno 🚀 due"])
        #expect(missing("costs fell sales grew\n\u{FFFC}", ["sales grew 🚀 costs fell"]) == ["sales grew 🚀 costs fell"])
        // No two texts share a letter.
        #expect(missing("abcd", ["bcd", "ab"]) == ["ab"])
        #expect(missing("uno\ndue\nuno\nuno\ndue\nuno\n\(String(repeating: "\u{FFFC}", count: 4))",
                        ["uno 🚀 due 🚀 uno", "uno 🚀 due 🚀 uno"]) == [])
        // Two equal texts, and two that share their words in another order.
        #expect(missing("uno\nuno\ndue\ndue\n\u{FFFC}\u{FFFC}", ["uno 🚀 due", "uno 🚀 due"]) == [])
        #expect(missing("a\nx\nx\na\n\u{FFFC}\u{FFFC}", ["x 🚀 a", "a 🚀 x"]) == [])
        #expect(missing("a\nx\na\nx\n\u{FFFC}\u{FFFC}", ["x 🚀 a", "x 🚀 a"]) == ["x 🚀 a"])
    }

    @Test("a sign that is always text needs its character, whatever pictures the page has",
          arguments: ["©", "®", "™", "↔", "♀", "♂", "♠", "♣", "♥", "♦", "⚕", "➡"])
    func aSignThatIsText(_ sign: String) {
        #expect(missing("abc\n\u{FFFC}", ["abc", sign]) == [sign])
        #expect(missing("abc\n\(sign)", ["abc", sign]) == [])
    }

    @Test("a sign read as its character needs no picture, and leaves none to another sign")
    func aSignReadAsText() {
        #expect(missing("▪ uno\ndue\n\u{FFFC}", ["▪ uno", "due 🚀"]) == [])
        #expect(missing("▪ uno\ndue", ["▪ uno", "due 🚀"]) == ["due 🚀"])
        #expect(missing("▪ uno\n▪ tre\ndue", ["▪ uno", "tre", "due 🚀"]) == ["due 🚀"])
        #expect(missing("▪ uno", ["▪\u{FE0E} uno"]) == [])
        #expect(missing("▪ uno\ntre\n", ["▪ uno", "▪ tre"]) == ["▪ uno", "▪ tre"])
    }

    @Test("an object character in the document is a picture, as it was read before")
    func anObjectCharacter() {
        #expect(missing("uno \u{FFFC} due", ["uno \u{FFFC} due"]) == [])
        #expect(missing("uno due", ["uno \u{FFFC} due"]) == ["uno \u{FFFC} due"])
    }

    @Test("the characters of one glyph are one character, whichever of them is read",
          arguments: [("ț", "ţ"), ("Đ", "Ð"), ("ə", "ǝ"), ("Σ", "Ʃ"), ("к", "ĸ"), ("▸", "‣"), ("‑", "-"), ("黄", "\u{2EE9}"),
                      ("〜", "～")])
    func oneGlyph(printed: String, read: String) {
        #expect(missing(read, [printed]) == [])
        #expect(missing(printed, [read]) == [])
    }
}

/// A document with words written from right to left is compared as it was before signs and scripts were (ADR 0051): case
/// and whitespace apart, character by character.
@Suite("#1041 · a document written from right to left is compared as it is")
struct RightToLeftTextTests {
    /// What PDFKit read for a CV's summary, and whether the plain comparison finds it.
    static let readings: [(reading: ReadBackTextTests.Reading, isFound: Bool)] = [
        (ReadBackTextTests.Reading("arabic, system, iOS 27.0", "مهندس برمجيات",
                "\u{FEE3}\u{FEEC}\u{066E},\u{FEAA}س \u{066E}%\u{FEAE}\u{FEE3}\u{FEA4}% \u{066E}#\u{FE8E}ت"), isFound: false),
        (ReadBackTextTests.Reading("ar cv, system, iOS 27.0", """
                مهندس برمجيات (iOS) في شركة Apple منذ 2019، أعمل مع فريق من 5 أشخاص. الأهداف: الجودة، السلامة وا\
                لالتزام.
                """,
                """
                \u{FEE3}\u{066E},\u{FEAC} 2019، أ\u{FECB}\u{FEE4}\u{FEDE} \u{FEE3}\u{FECA} \u{06A1}, ري\u{FED6} \u{FEE3}\
                \u{FEE6} 5 أ\u{FEB7}\u{FEA4}, \u{FE8E}ص. ا\u{FEF7}\u{FEEB}\u{FEAA}اف: ا\u{FEDF}\u{FEA4}% \u{FEEE}\
                دة، ا\u{FEDF}\u{FEB4}\u{FEFC}\u{FEE3}\u{FE94} Apple \u{06A1},ى1 \u{FEB7}\u{FEAE}\u{FEDB}\u{FE94}\
                 )iOS( \u{FEE3}\u{FEEC}\u{066E},\u{FEAA}س \u{066E}%\u{FEAE}\u{FEE3}\u{FEA4}% \u{066E}#\u{FE8E}ت\
                \n.وا\u{FEFB}\u{FEDF}\u{066E}Mزام
                """), isFound: false),
        (ReadBackTextTests.Reading("ar cv, serif, iOS 27.0", """
                مهندس برمجيات (iOS) في شركة Apple منذ 2019، أعمل مع فريق من 5 أشخاص. الأهداف: الجودة، السلامة وا\
                لالتزام.
                """,
                """
                .منذ 2019، أعمل مع فريق من 5 أشخاص. ا@هداف: الجودة، الس8مة وا6لتزام Apple في شركة )iOS( مهندس بر\
                مجيات
                """), isFound: false),
        (ReadBackTextTests.Reading("lam alef, serif, iOS 27.0", "السلام لا",
                "الس#م !"), isFound: false),
        (ReadBackTextTests.Reading("ar hamza, serif, iOS 27.0", "مسؤول شؤون الموظفين، قراءة، رئيس، آلة، لأن، لإدارة، لآخر",
                "مسؤول شؤون ا8وظف4، قراءة، رئيس، آلة، +ن، )دارة، #خر"), isFound: false),
        (ReadBackTextTests.Reading("ar words, system, iOS 27.0", """
                طبيب ممرض سائق طباخ معلم مهندس كهربائي نجار حداد بائع محاسب موظف استقبال مترجم صحفي ظابط ضابط غو\
                اص
                """,
                """
                \u{FEC3}\u{066E}\"\u{066E}J\u{FE90} \u{FEE3}\u{FEE4}\u{FEAE}ض \u{FEB3}\u{FE8E}\u{FE8B}\u{FED6} \u{FEC3}\
                \u{066E}\"\u{FE8E}خ \u{FEE3}\u{FECC}\u{FEE0}\u{FEE2} \u{FEE3}\u{FEEC}\u{066E}&\u{FEAA}س \u{FEDB}\
                \u{FEEC}ر\u{066E}\"\u{FE8E}\u{FE8B}ى( \u{066E}&\u{FEA4}\" \u{FE8E}ر \u{FEA3}\u{FEAA}اد \u{066E}\
                \"\u{FE8E}\u{FE8B}\u{FECA} \u{FEE3}\u{FEA4}\u{FE8E}\u{FEB3}\u{FE90} \u{FEE3}\u{FEEE}\u{FEC3}& \u{FED2}\
                 ا\u{FEB3}\u{066E}0\u{06A1}0\u{066E}\"\u{FE8E}ل \u{FEE3}\u{066E}0\u{FEAE}\u{FEA3}\" \u{FEE2} \u{FEBB}\
                \u{FEA4}\u{06A1}& ى( \u{FEC3}& \u{FE8E}\u{066E}\"\u{FEC2} \u{FEBF}\u{FE8E}\u{066E}\"\u{FEC2}\n\
                \u{FECB}& واص
                """), isFound: false),
        (ReadBackTextTests.Reading("ar latin inside, system, iOS 27.0", "Ho lavorato in مصر e in المغرب (2015 – 2018) con clienti عرب.",
                """
                .\u{FECB}\u{FEAE}ب con clienti ا\u{FEDF}\u{FEE4}\u{FECC}% \u{FEAE}ب )2015 – 2018( e in \u{FEE3}\
                \u{FEBC}\u{FEAE} Ho lavorato in
                """), isFound: false),
        (ReadBackTextTests.Reading("fa cv, system, iOS 27.0", "کارشناس پشتیبانی، چاپ و گرافیک ژورنال",
                """
                ک\u{FE8E}ر\u{FEB7}\u{066E}#\u{FE8E}س \u{066E}1\u{FEB8}\u{066E}6\u{066E})\u{066E}5\u{FE8E}\
                \u{066E}#\u{FBFD}، \u{FEA3}1 \u{FE8E}پ و \u{FB94}را\u{06A1}# \u{066E})\u{FB8F} ژور\u{066E}#\
                \u{FE8E}ل
                """), isFound: false),
        (ReadBackTextTests.Reading("urdu, system, iOS 27.0", "سافٹ ویئر انجینئر",
                """
                \u{FEB3}\u{FE8E}\u{06A1}# \u{FB67} وي\u{FE8C}\u{FEAE} ا\u{066E}#\u{FEA4}& \u{066E}%\u{066E}#\
                \u{FE8C}\u{FEAE}
                """), isFound: false),
        (ReadBackTextTests.Reading("arabic vowels, system, iOS 27.0", "مُهَنْدِس",
                "\u{FEE3}ُ\u{FEEC}َ\u{066E}%ْ\u{FEAA}ِس"), isFound: false),
        (ReadBackTextTests.Reading("he cv, system, iOS 27.0", "מהנדסת תוכנה (iOS) בחברת Apple משנת 2019, ניהול צוות של 5 אנשים.",
                ".משנת 2019, ניהול צוות של 5 אנשים Apple בחברת )iOS( מהנדסת תוכנה"), isFound: false),
        (ReadBackTextTests.Reading("hebrew points, system, iOS 27.0", "שָׁלוֹם",
                "\u{FB2A}ָ ל\u{FB4B}ם"), isFound: false),
        (ReadBackTextTests.Reading("hebrew mixed, system, iOS 27.0", "Lingua עברית base",
                "Lingua עברית base"), isFound: true),
        (ReadBackTextTests.Reading("arabic, system, iOS 26.5", "مهندس برمجيات",
                "\u{FEE3}\u{FEEC}\u{066E},\u{FEAA}س \u{066E}%\u{FEAE}\u{FEE3}\u{FEA4} % \u{066E}#\u{FE8E}ت"), isFound: false),
        (ReadBackTextTests.Reading("ar cv, system, iOS 26.5", """
                مهندس برمجيات (iOS) في شركة Apple منذ 2019، أعمل مع فريق من 5 أشخاص. الأهداف: الجودة، السلامة وا\
                لالتزام.
                """,
                """
                \u{FEE3}\u{066E},\u{FEAC} 2019، أ\u{FECB}\u{FEE4}\u{FEDE} \u{FEE3}\u{FECA} \u{06A1} , ري\u{FED6}\
                 \u{FEE3}\u{FEE6} 5 أ\u{FEB7}\u{FEA4} , \u{FE8E}ص. ا\u{FEF7}\u{FEEB}\u{FEAA}اف: ا\u{FEDF}\
                \u{FEA4} % \u{FEEE}دة، ا\u{FEDF}\u{FEB4}\u{FEFC}\u{FEE3}\u{FE94} Apple \u{06A1},ى 1 \u{FEB7}\
                \u{FEAE}\u{FEDB}\u{FE94} )iOS( \u{FEE3}\u{FEEC}\u{066E},\u{FEAA}س \u{066E}%\u{FEAE}\u{FEE3}\
                \u{FEA4} % \u{066E}#\u{FE8E}ت\n.وا\u{FEFB}\u{FEDF}\u{066E}Mزام
                """), isFound: false),
        (ReadBackTextTests.Reading("ar words, system, iOS 26.5", """
                طبيب ممرض سائق طباخ معلم مهندس كهربائي نجار حداد بائع محاسب موظف استقبال مترجم صحفي ظابط ضابط غو\
                اص
                """,
                """
                \u{FEC3}\u{066E}\"\u{066E}J\u{FE90} \u{FEE3}\u{FEE4}\u{FEAE}ض \u{FEB3}\u{FE8E}\u{FE8B}\u{FED6} \u{FEC3}\
                \u{066E}\"\u{FE8E}خ \u{FEE3}\u{FECC}\u{FEE0}\u{FEE2} \u{FEE3}\u{FEEC}\u{066E}&\u{FEAA}س \u{FEDB}\
                \u{FEEC}ر\u{066E}\"\u{FE8E}\u{FE8B}ى ( \u{066E}&\u{FEA4} \" \u{FE8E}ر \u{FEA3}\u{FEAA}اد \u{066E}\
                \"\u{FE8E}\u{FE8B}\u{FECA} \u{FEE3}\u{FEA4}\u{FE8E}\u{FEB3}\u{FE90} \u{FEE3}\u{FEEE}\u{FEC3} & \u{FED2}\
                 ا\u{FEB3}\u{066E}0\u{06A1} 0 \u{066E}\"\u{FE8E}ل \u{FEE3}\u{066E}0\u{FEAE}\u{FEA3} \" \u{FEE2} \u{FEBB}\
                \u{FEA4}\u{06A1} & ى ( \u{FEC3} & \u{FE8E}\u{066E}\"\u{FEC2} \u{FEBF}\u{FE8E}\u{066E}\"\u{FEC2}\
                \n\u{FECB} & واص
                """), isFound: false),
    ]

    @Test("a reading is found or missing as before", arguments: readings)
    func asBefore(_ reading: ReadBackTextTests.Reading, isFound: Bool) {
        #expect(DocumentCompleteness.missing(in: reading.page(), expected: reading.nodes) == (isFound ? [] : [reading.printed]))
    }

    @Test("no sign or script of the document is compared another way beside a word written from right to left")
    func theWholeDocument() {
        func missing(_ page: String, _ nodes: [String]) -> [String] { DocumentCompleteness.missing(in: page, expected: nodes) }
        #expect(missing("שלום\nuno\n\u{FFFC}", ["שלום", "uno 🚀"]) == ["uno 🚀"])
        #expect(missing("שלום\n‣ uno", ["שלום", "▸ uno"]) == ["▸ uno"])
        #expect(missing("Present – 03/2019 שלום", ["שלום", "03/2019 – Present"]) == ["03/2019 – Present"])
        #expect(missing("שלום\ncosts fell and sales grew", ["שלום", "sales grew and costs fell"]) == ["sales grew and costs fell"])
        #expect(missing("- قيادة الفريق\n- خدمة العملاء", ["- قيادة الفريق\n- خدمة العملاء", "طبخ"]) == ["طبخ"])
        #expect(missing("שלום\nuno", ["שלום", "UNO"]) == [])
    }
}

@Suite("#1041 · the work of the completeness check has a bound")
struct CompletenessWorkTests {
    /// About what the check looked at, for a document the page shows in full.
    @Test("a CV of 1,000 words takes few steps, complete or with a line lost")
    func aLongCV() {
        let lines = (0..<100).map { line in (0..<10).map { "word\(line * 10 + $0)" }.joined(separator: " ") }
        let whole = DocumentCompleteness.report(in: lines.joined(separator: "\n"), expected: lines)
        #expect(whole.missing == [] && whole.steps == 100 && !whole.budgetExhausted)
        let lost = DocumentCompleteness.report(in: lines.dropLast().joined(separator: "\n"), expected: lines)
        #expect(lost.missing == [lines[99]] && !lost.budgetExhausted)
    }

    @Test("20,000 characters with a sign after each are searched or given up within the budget, and never found when short",
          .timeLimit(.minutes(1)), arguments: [true, false])
    func manySigns(_ isWhole: Bool) {
        let texts = (0..<10).map { _ in String(repeating: "a🚀", count: 1_000) }
        let page = String(repeating: "a\n", count: isWhole ? 10_000 : 9_999) + String(repeating: "\u{FFFC}", count: 10_000)
        let report = DocumentCompleteness.report(in: page, expected: texts)
        #expect(isWhole ? report.missing == [] || report.budgetExhausted : report.missing == [texts[0]])
    }

    @Test("a search beyond its work budget names a text")
    func theWorkBudget() {
        let report = DocumentCompleteness.report(in: "uno\ndue", expected: ["", "uno", "due"], stepBudget: 100, workBudget: 1)
        #expect(report.budgetExhausted && report.missing == ["uno"])
    }

    @Test("a cancelled check ends, and finds nothing complete")
    func cancelled() async {
        let report = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return DocumentCompleteness.report(in: "uno", expected: ["uno"])
        }.value
        #expect(report.budgetExhausted && report.missing == ["uno"])
    }
}
