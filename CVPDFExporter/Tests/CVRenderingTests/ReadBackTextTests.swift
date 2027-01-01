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
        Reading("arabic, system, iOS 27.0", "مهندس برمجيات",
                "\u{FEE3}\u{FEEC}\u{066E},\u{FEAA}س \u{066E}%\u{FEAE}\u{FEE3}\u{FEA4}% \u{066E}#\u{FE8E}ت"),
        Reading("ar cv, system, iOS 27.0", """
                مهندس برمجيات (iOS) في شركة Apple منذ 2019، أعمل مع فريق من 5 أشخاص. الأهداف: الجودة، السلامة وا\
                لالتزام.
                """,
                """
                \u{FEE3}\u{066E},\u{FEAC} 2019، أ\u{FECB}\u{FEE4}\u{FEDE} \u{FEE3}\u{FECA} \u{06A1}, ري\u{FED6} \u{FEE3}\
                \u{FEE6} 5 أ\u{FEB7}\u{FEA4}, \u{FE8E}ص. ا\u{FEF7}\u{FEEB}\u{FEAA}اف: ا\u{FEDF}\u{FEA4}% \u{FEEE}\
                دة، ا\u{FEDF}\u{FEB4}\u{FEFC}\u{FEE3}\u{FE94} Apple \u{06A1},ى1 \u{FEB7}\u{FEAE}\u{FEDB}\u{FE94}\
                 )iOS( \u{FEE3}\u{FEEC}\u{066E},\u{FEAA}س \u{066E}%\u{FEAE}\u{FEE3}\u{FEA4}% \u{066E}#\u{FE8E}ت\
                \n.وا\u{FEFB}\u{FEDF}\u{066E}Mزام
                """),
        Reading("ar cv, serif, iOS 27.0", """
                مهندس برمجيات (iOS) في شركة Apple منذ 2019، أعمل مع فريق من 5 أشخاص. الأهداف: الجودة، السلامة وا\
                لالتزام.
                """,
                """
                .منذ 2019، أعمل مع فريق من 5 أشخاص. ا@هداف: الجودة، الس8مة وا6لتزام Apple في شركة )iOS( مهندس بر\
                مجيات
                """),
        Reading("lam alef, serif, iOS 27.0", "السلام لا",
                "الس#م !"),
        Reading("ar hamza, serif, iOS 27.0", "مسؤول شؤون الموظفين، قراءة، رئيس، آلة، لأن، لإدارة، لآخر",
                "مسؤول شؤون ا8وظف4، قراءة، رئيس، آلة، +ن، )دارة، #خر"),
        Reading("ar words, system, iOS 27.0", """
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
                """),
        Reading("ar latin inside, system, iOS 27.0", "Ho lavorato in مصر e in المغرب (2015 – 2018) con clienti عرب.",
                """
                .\u{FECB}\u{FEAE}ب con clienti ا\u{FEDF}\u{FEE4}\u{FECC}% \u{FEAE}ب )2015 – 2018( e in \u{FEE3}\
                \u{FEBC}\u{FEAE} Ho lavorato in
                """),
        Reading("fa cv, system, iOS 27.0", "کارشناس پشتیبانی، چاپ و گرافیک ژورنال",
                """
                ک\u{FE8E}ر\u{FEB7}\u{066E}#\u{FE8E}س \u{066E}1\u{FEB8}\u{066E}6\u{066E})\u{066E}5\u{FE8E}\
                \u{066E}#\u{FBFD}، \u{FEA3}1 \u{FE8E}پ و \u{FB94}را\u{06A1}# \u{066E})\u{FB8F} ژور\u{066E}#\
                \u{FE8E}ل
                """),
        Reading("urdu, system, iOS 27.0", "سافٹ ویئر انجینئر",
                """
                \u{FEB3}\u{FE8E}\u{06A1}# \u{FB67} وي\u{FE8C}\u{FEAE} ا\u{066E}#\u{FEA4}& \u{066E}%\u{066E}#\
                \u{FE8C}\u{FEAE}
                """),
        Reading("arabic vowels, system, iOS 27.0", "مُهَنْدِس",
                "\u{FEE3}ُ\u{FEEC}َ\u{066E}%ْ\u{FEAA}ِس"),
        Reading("he cv, system, iOS 27.0", "מהנדסת תוכנה (iOS) בחברת Apple משנת 2019, ניהול צוות של 5 אנשים.",
                ".משנת 2019, ניהול צוות של 5 אנשים Apple בחברת )iOS( מהנדסת תוכנה"),
        Reading("hebrew points, system, iOS 27.0", "שָׁלוֹם",
                "\u{FB2A}ָ ל\u{FB4B}ם"),
        Reading("hebrew mixed, system, iOS 27.0", "Lingua עברית base",
                "Lingua עברית base"),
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
        Reading("arabic, system, iOS 26.5", "مهندس برمجيات",
                "\u{FEE3}\u{FEEC}\u{066E},\u{FEAA}س \u{066E}%\u{FEAE}\u{FEE3}\u{FEA4} % \u{066E}#\u{FE8E}ت"),
        Reading("ar cv, system, iOS 26.5", """
                مهندس برمجيات (iOS) في شركة Apple منذ 2019، أعمل مع فريق من 5 أشخاص. الأهداف: الجودة، السلامة وا\
                لالتزام.
                """,
                """
                \u{FEE3}\u{066E},\u{FEAC} 2019، أ\u{FECB}\u{FEE4}\u{FEDE} \u{FEE3}\u{FECA} \u{06A1} , ري\u{FED6}\
                 \u{FEE3}\u{FEE6} 5 أ\u{FEB7}\u{FEA4} , \u{FE8E}ص. ا\u{FEF7}\u{FEEB}\u{FEAA}اف: ا\u{FEDF}\
                \u{FEA4} % \u{FEEE}دة، ا\u{FEDF}\u{FEB4}\u{FEFC}\u{FEE3}\u{FE94} Apple \u{06A1},ى 1 \u{FEB7}\
                \u{FEAE}\u{FEDB}\u{FE94} )iOS( \u{FEE3}\u{FEEC}\u{066E},\u{FEAA}س \u{066E}%\u{FEAE}\u{FEE3}\
                \u{FEA4} % \u{066E}#\u{FE8E}ت\n.وا\u{FEFB}\u{FEDF}\u{066E}Mزام
                """),
        Reading("ar words, system, iOS 26.5", """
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
                """),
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
        ("工程师", "工师"), ("日本語", "目本語"), ("한국어", "한국"), ("עברית", "עברת"),
        ("مهندس", "مهدس"), ("مهندس", "مهندم"), ("مهندس", "\u{FEE3}#$%"), ("السلام", "السم"), ("محاسب", "#$"),
        ("شركة Apple", "شركة Aple"), ("منذ 2019", "منذ 201"), ("مصر (2015)", "مصر"), ("\u{F0B7} uno", "\u{0} uno"),
    ])
    func anotherText(printed: String, read: String) {
        #expect(missing(read, [printed]) == [printed])
    }

    @Test("a word of a text written from right to left is looked for anywhere, and needs a place of its own")
    func wordsInAnyOrder() {
        #expect(missing(".שלום Apple עולם", ["עולם Apple שלום."]) == [])
        #expect(missing("Apple עולם", ["עולם Apple שלום."]) == ["עולם Apple שלום."])
        #expect(missing("שלום עולם", ["שלום עולם", "שלום"]) == ["שלום עולם", "שלום"])
        #expect(missing("Apple ב", ["בApple"]) == [])
        // A text written from left to right keeps its order.
        #expect(missing("due uno", ["uno due"]) == ["uno due"])
    }

    @Test("an Arabic word takes the place where most of its letters are read, and all of it")
    func theBestReadPlace() {
        #expect(missing("\u{FEE3}\"\u{FEE6}", ["من", "ن"]) == ["ن"])
        #expect(missing("c\nمن\nAnna", ["c", "من", "Anna", "Ann"]) == ["Ann"])
    }

    /// Printed by the Compact design in the system fonts (iOS 27.0): PDFKit reads the words after a picture on a line of
    /// their own, and the dates beside a title written from right to left in the other order.
    @Test("the words after a picture, and the dates beside a word written from right to left, may come back elsewhere")
    func movedWords() {
        let list = "Saldo telai\n‣ Controllo i giunti ● Leggo i disegni\n▶ © 2019 ™\nogni giorno\n\u{FFFC}"
        let check = "▸ Controllo i giunti ✅ ogni giorno"
        #expect(missing(list, ["Saldo telai", check, "● Leggo i disegni"]) == [])
        #expect(missing(list.replacing("ogni giorno", with: "ogni"), ["Saldo telai", check, "● Leggo i disegni"]) == [check])

        let head = "Present – 03/2019 کارشناس پشتیبانی\nتهران · تهران ACME"
        let nodes = ["کارشناس پشتیبانی", "03/2019 – Present", "ACME تهران", "تهران"]
        #expect(missing(head, nodes) == [])
        #expect(missing(head.replacing("Present", with: ""), nodes) == ["03/2019 – Present"])
        #expect(missing(head.replacing("2019", with: "2018"), nodes) == ["03/2019 – Present"])
    }

    /// Printed by the Compact design in the system fonts, iOS 27.0 and 26.5: PDFKit cuts a line of a title and its dates.
    @Test("a line cut inside a word, its rest on a line further down, is one line", arguments: [
        ("מהנדסת תוכנה (iOS)", "תל אביב", "iOS) 03/2019 – Presתל אביב ACME", "ent( מהנדסת תוכנה"),
        ("مهندس برمجيات (iOS)", "القاهرة", "iOS) 03/2019 – Present( ﻣاﻟڡ%ﺎﻫﺮة ACME", "ﻬٮ,ﺪس ٮ%ﺮﻣﺤ% ٮ#ﺎت"),
        ("مهندس برمجيات", "القاهرة", "Present – 03/2019 ﻣﻬٮاﻟڡ % ﺎﻫﺮة ACME", ", ﺪس ٮ%ﺮﻣﺤ % ٮ#ﺎت"),
    ])
    func aLineCutInTwo(title: String, place: String, head: String, rest: String) {
        let nodes = [title, "03/2019 – Present", "ACME", place]
        #expect(missing("\(head)\nSKILLS\nGit\n\(rest)", nodes + ["Git"]) == [])
        // Two entries: two heads and two rests.
        #expect(missing("\(head)\n\(head)\nGit\n\(rest)\n\(rest)", nodes + nodes) == [])
        #expect(missing("\(head)\n\(head)\nGit\n\(rest)", nodes + nodes) != [])
        #expect(missing("\(head)\nSKILLS\nGit", nodes).contains(title))
        #expect(missing("\(head)\nSKILLS\n\(rest)", nodes + ["Git"]) == ["Git"])
    }

    /// Printed by the Modern design, whose title is letter-spaced, on iOS 26.5.
    @Test("a letter-spaced word is put together too")
    func aSpacedLineCutInTwo() {
        let page = ")IOS( מ ה נ דס ת ת ו marco@example.com\nכ נ ה\nP R O F I L E"
        let nodes = ["מהנדסת תוכנה (iOS)", "marco@example.com", "Profile"]
        #expect(missing(page, nodes) == [])
        #expect(missing(page.replacing("כ נ ה", with: "כ נ"), nodes) == ["מהנדסת תוכנה (iOS)"])
    }

    @Test("a line cut in two is put together where no other word is cut for it")
    func theRightCut() {
        let page = """
            أﺣﻤﺪ اﻟﺴﻼمى!
            )iOS( ﻣﻬٮ,ﺪس ٮ%ﺮﻣﺤ% ٮ#ﺎت
            marco@example.com
            PROFILE
            .ﻣٮ,ﺬ 2019، ﻣﻊ ڡ, ريﻖ ﻣﻦ 5 أﺷﺤ, ﺎص. اﻷﻫﺪاف: اﻟﺤ% ﻮدة، اﻟﺴﻼﻣﺔ واﻻﻟٮ;زام Apple أﻋﻤﻞ ڡ,ى1 ﺷﺮﻛﺔ
            ﺣ, ﺪﻣﺔ اﻟﻌﻤﻼء •
            ﻣﺴؤول ﺷؤون اﻟﻤﻮﻃ, ڡ, ٮ#ﻦ
            WORK EXPERIENCE
            iOS) 03/2019 – Present( ﻣاﻟڡ%ﺎﻫﺮة · اﻟڡ;ﺎﻫﺮة ACME
            .ﻣٮ,ﺬ 2019، ﻣﻊ ڡ, ريﻖ ﻣﻦ 5 أﺷﺤ, ﺎص. اﻷﻫﺪاف: اﻟﺤ% ﻮدة، اﻟﺴﻼﻣﺔ واﻻﻟٮ;زام Apple أﻋﻤﻞ ڡ,ى1 ﺷﺮﻛﺔ
            ﺣ, ﺪﻣﺔ اﻟﻌﻤﻼء •
            ﻣﺴؤول ﺷؤون اﻟﻤﻮﻃ, ڡ, ٮ#ﻦ
            EDUCATION
            iOS) 03/2019 – Present( ﻣاﻟڡ%ﺎﻫﺮة
            SKILLS
            Git اﻟﻤٮ;ڡ;ﺪم 4/5 Excel ﻻ 4/5 إدارة اﻟﻮڡ;ﺖ 4/5
            LANGUAGES
            C1 ﻻ
            ﻬٮ,ﺪس ٮ%ﺮﻣﺤ% ٮ#ﺎت
            ﻬٮ,ﺪس ٮ%ﺮﻣﺤ% ٮ#ﺎت
            """
        let title = "مهندس برمجيات (iOS)", dates = "03/2019 – Present"
        let text = [
            "أعمل في شركة Apple منذ 2019، مع فريق من 5 أشخاص. الأهداف: الجودة، السلامة والالتزام.", "• خدمة العملاء",
            "▪ مسؤول شؤون الموظفين",
        ]
        let entry = [title, dates, "ACME القاهرة", "القاهرة"] + text
        let rest = [title, dates, "القاهرة", "إدارة الوقت", "لا", "Excel المتقدم", "Git", "لا", "C1"]
        let nodes = ["أحمد السلامي", title] + text + entry + rest
        #expect(missing(page + "\n\u{FFFC}\u{FFFC}", nodes) == [])
    }

    @Test("a mark is a whole Arabic word only when it stands alone")
    func aMarkAlone() {
        #expect(missing("الس#م !", ["السلام", "لا"]) == [])
        #expect(missing("أﺣﻤﺪ اﻟﺴﻼمى!\n4/5", ["أحمد", "السلامي", "لا", "4/5"]) == ["لا"])
        #expect(missing("أﺣﻤﺪ اﻟﺴﻼمى !", ["أحمد", "السلامي", "لا"]) == ["لا"])
        #expect(missing("+ن", ["ن", "لا"]) == ["لا"])
        for other in [".", "•", "·"] { #expect(missing("شركة\n\(other)", ["شركة", "لا"]) == ["لا"]) }
        // Nor does a word begin with the end of the text before it.
        #expect(missing("Git\nﻬٮ,ﺪس", ["Git", "مهندس"]) == ["مهندس"])
    }

    @Test("the characters of one glyph are one character, whichever of them is read",
          arguments: [("ț", "ţ"), ("Đ", "Ð"), ("ə", "ǝ"), ("Σ", "Ʃ"), ("к", "ĸ"), ("▸", "‣"), ("‑", "-"), ("黄", "\u{2EE9}"),
                      ("〜", "～"), ("ه", "\u{FBAA}")])
    func oneGlyph(printed: String, read: String) {
        #expect(missing(read, [printed]) == [])
        #expect(missing(printed, [read]) == [])
    }

    @Test("a long text in Arabic is searched in few steps")
    func longArabicText() throws {
        let reading = try #require(Self.readings.first { $0.what.hasPrefix("ar words, system") })
        let nodes = Array(repeating: reading.printed, count: 20)
        let page = Array(repeating: reading.read, count: 20).joined(separator: "\n")
        let report = DocumentCompleteness.report(in: page, expected: nodes)
        #expect(report.missing == [] && report.steps == 360)
        #expect(missing(Array(repeating: reading.read, count: 19).joined(separator: "\n"), nodes) == [reading.printed])
    }
}
