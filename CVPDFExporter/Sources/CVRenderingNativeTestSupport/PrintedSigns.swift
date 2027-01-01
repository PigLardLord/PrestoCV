#if canImport(WebKit) && canImport(PDFKit)   // Apple platforms only (R11)
import Foundation
import CVDocumentModel
import CVDesignCatalog
import CVRendering
import CVRenderingPDFKitInspector
import CVBundledHeadings
import CVBundledDesigns

/// CVs with signs and scripts that PDFKit does not read back as they were printed (#1041), each in every kind of text a
/// CV has: alone in a skill, beside dates in an entry's head, in a list, in a long text.
public enum PrintedSigns: String, Sendable, CaseIterable {
    case signs, chinese, japanese, korean, arabic, persian, hebrew, cyrillic

    private var words: (name: String, role: String, place: String, skills: [String], description: String) {
        switch self {
        case .signs:
            ("Marco Invento 🚀", "👩🏽‍💻 Saldatore", "🇮🇹 Roma", ["🎯", "✔ Saldatura", "1️⃣ Primo"],
             "▪ Saldo telai 💪🏻\n▸ Controllo i giunti ✅ ogni giorno\n● Leggo i disegni\n👨‍👩‍👧 ❤️ ▶ ☎ © 2019 ™")
        case .chinese:
            ("王小明", "高级工程师", "上海 (中国)", ["项目管理", "工", "Java 开发"], "负责项目管理；熟悉 Python、Java。\n工作经验：10 年，日文、英文、黄金")
        case .japanese:
            ("山田 太郎", "経理担当", "東京都", ["簿記２級", "日本語", "Excel・会計"], "株式会社日立製作所で経理を担当（2015年〜2018年）。\nTOEIC 800点。")
        case .korean:
            ("김민수", "회계 담당자", "서울", ["엑셀", "영어", "SAP 회계"], "회계 담당자 (2015년~2018년), 엑셀 및 영어 가능\n월간 보고서 20건")
        case .arabic:
            ("أحمد السلامي", "مهندس برمجيات (iOS)", "القاهرة", ["إدارة الوقت", "لا", "Excel المتقدم"],
             "أعمل في شركة Apple منذ 2019، مع فريق من 5 أشخاص. الأهداف: الجودة، السلامة والالتزام.\n• خدمة العملاء 🎯\n▪ مسؤول شؤون الموظفين")
        case .persian:
            ("سارا محمدی", "کارشناس پشتیبانی", "تهران", ["چاپ و گرافیک", "نرم‌افزار"], "پاسخ‌گویی به مشتریان، 12 سال تجربه\nژورنال")
        case .hebrew:
            ("דנה לוי", "מהנדסת תוכנה (iOS)", "תל אביב", ["ניהול צוות", "עברית", "Excel מתקדם"], "ניהול צוות של 5 אנשים בחברת Apple משנת 2019.\nשָׁלוֹם")
        case .cyrillic:
            ("Кирилл Кузнецов", "Токарь", "Київ", ["Сварка", "к"], "Работаю с 2019 года: станки, контроль качества.\nҐанок, їжак")
        }
    }

    /// Whether the CV has words written from right to left, which are compared as they are (ADR 0051).
    var isRightToLeft: Bool { [.arabic, .persian, .hebrew].contains(self) }

    public var document: CVDocument {
        let period = DocumentPeriod(start: DocumentDate(year: 2019, month: 3), end: .present)
        let person = Person(name: words.name, professionalTitle: words.role, email: "marco@example.com")
        return CVDocument(language: "en", person: person, sections: [
            .summary(words.description),
            .experience([ExperienceItem(role: words.role, company: "ACME \(words.place)", location: words.place, period: period,
                                        description: words.description)]),
            .education([EducationItem(degree: words.role, school: words.place, period: period)]),
            .skills(words.skills.map { SkillItem(name: $0, rating: 4) } + [SkillItem(name: "Git")]),
            .languages([LanguageItem(language: words.skills[1], level: .c1)]),
        ])
    }
}

/// The checks of a native renderer on `PrintedSigns`, in every bundled design and every font scheme of the first one.
@MainActor
public struct PrintedSignsChecks<Renderer: PDFRendering> {
    /// What a print of `signs` got wrong: texts reported missing though the page shows them, a text taken out of the page
    /// and not reported, or the geometry.
    public struct Fault: Error, Equatable, CustomStringConvertible {
        public let print: String, found: String
        public var description: String { "\(print): \(found)" }
    }

    private let renderer: Renderer
    private let inspector = PDFKitInspector()

    public init(renderer: Renderer) { self.renderer = renderer }

    /// Every print is complete and passes the geometry (one with words from right to left misses what a plain comparison
    /// misses), and those of the first design are incomplete once their page lacks
    /// one of its texts.
    public func faults(of signs: PrintedSigns) async throws -> [Fault] {
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "en")
        var faults: [Fault] = []
        for (number, package) in try await BundleDesignSource().bundledPackages().enumerated() {
            let design = try DesignPackageValidator().validate(package.data)
            for fonts in number == 0 ? FontScheme.allCases : [design.manifest.defaultFonts] {
                let print = "\(signs), \(package.name), \(fonts)"
                func rendered(_ document: CVDocument) -> RenderedDocument {
                    DocumentHTMLBuilder().render(document, stylesheet: design.stylesheet,
                                                 palette: design.manifest.defaultPalette.palette, fonts: fonts, headings: headings)
                }
                let document = rendered(signs.document)
                let pdf = try await renderer.render(html: document.html, page: .a4)
                guard let text = inspector.text(of: pdf.data), let layout = inspector.layout(of: pdf.data) else {
                    throw NativeCheckFailure.unreadablePDF
                }
                let missing = DocumentCompleteness.missing(in: text, expected: document.textNodes)
                let expected = signs.isRightToLeft ? Self.missingAsTheyAre(in: text, expected: document.textNodes) : []
                if missing != expected {
                    faults.append(Fault(print: print, found: "missing \(missing), not \(expected), in \(text.debugDescription)"))
                }
                if ![.signs, .arabic].contains(signs), text.contains("\u{FFFC}") {
                    faults.append(Fault(print: print, found: "a picture on the page of a CV without signs"))
                }
                let violations = GeometricCompleteness.violations(
                    in: layout, minimumGlyphHeight: GeometricCompleteness.minimumGlyphHeight)
                if !violations.isEmpty { faults.append(Fault(print: print, found: "\(violations)")) }
                for (what, shorter) in number == 0 && !signs.isRightToLeft ? Self.shortened(signs.document) : [] {
                    let lacking = try await renderer.render(html: rendered(shorter).html, page: .a4)
                    guard let read = inspector.text(of: lacking.data) else { throw NativeCheckFailure.unreadablePDF }
                    if DocumentCompleteness.missing(in: read, expected: document.textNodes).isEmpty {
                        let found = "\(what) is not in the page and not reported, in \(read.debugDescription)"
                        faults.append(Fault(print: print, found: found))
                    }
                }
            }
        }
        return faults
    }

    /// The texts that `text` holds less often than the document does, case and whitespace apart: how every document was
    /// compared before signs and scripts were, each name given once.
    private static func missingAsTheyAre(in text: String, expected nodes: [String]) -> [String] {
        func plain(_ text: String) -> String {
            String(String.UnicodeScalarView(text.lowercased().unicodeScalars.filter { !$0.properties.isWhitespace }))
        }
        let read = plain(text).unicodeScalars.map(\.value)
        func count(_ needle: [UInt32]) -> Int {
            var count = 0, start = 0
            while start + needle.count <= read.count {
                let isHere = read[start..<start + needle.count].elementsEqual(needle)
                count += isHere ? 1 : 0; start += isHere ? needle.count : 1
            }
            return count
        }
        var seen = Set<String>()
        return nodes.filter { node in
            let needle = plain(node).unicodeScalars.map(\.value)
            guard !needle.isEmpty, seen.insert(node).inserted else { return false }
            return count(needle) < nodes.filter { plain($0) == plain(node) }.count
        }
    }

    /// `document` without one of its texts: each of its skills in turn, then the description of its experience.
    private static func shortened(_ document: CVDocument) -> [(what: String, document: CVDocument)] {
        document.sections.enumerated().flatMap { index, section -> [(what: String, document: CVDocument)] in
            func with(_ section: Section) -> CVDocument {
                var shorter = document
                shorter.sections[index] = section
                return shorter
            }
            switch section {
            case .skills(let items):
                return items.indices.map { item in
                    var rest = items
                    rest[item] = SkillItem(name: "", rating: items[item].rating)
                    return ("the skill \(items[item].name)", with(.skills(rest)))
                }
            case .experience(let items):
                var rest = items
                rest[0].description = nil
                return [("the description", with(.experience(rest)))]
            default: return []
            }
        }
    }
}
#endif
