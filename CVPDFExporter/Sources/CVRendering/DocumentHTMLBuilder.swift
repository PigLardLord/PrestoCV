import Foundation
import CVDocumentModel
import CVDesignCatalog

public struct Headings: Sendable, Equatable {
    public var experience, education, skills, languages, certifications, profiles, interests, summary, present: String
    public var native: String
    public func levelName(_ level: LanguageItem.Level) -> String { level == .native ? native : level.rawValue.uppercased() }
}

/// The builder's output: the HTML and the exact text it contains, one entry per text node. The text is
/// what the PDF must contain, occurrence by occurrence (see `DocumentCompleteness`).
public struct RenderedDocument: Sendable, Equatable {
    public let html: String
    public let textNodes: [String]
    /// The same texts part by part: the header, then the two columns under it. Nil where the document has no side column.
    public let columns: Columns?

    public struct Columns: Sendable, Equatable {
        /// The header's texts, one group for each of its parts that stand side by side; a header whose texts follow each
        /// other is one group. Each group, and each column, reads from top to bottom.
        public let header: [[String]]
        public let side: [String], main: [String]
    }

    init(html: String, textNodes: [String], columns: Columns? = nil) {
        self.html = html; self.textNodes = textNodes; self.columns = columns
    }
}

public struct DocumentHTMLBuilder: Sendable {
    public init() {}

    /// BCP 47-shaped language tags only; anything else becomes "und" (undetermined).
    static func languageTag(_ raw: String) -> String {
        raw.fullyMatches(#"[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8}){0,3}"#) ? raw : "und"
    }

    public func build(_ doc: CVDocument, stylesheet: ValidatedStylesheet, palette: Palette,
                      fonts: FontScheme = .system, headings: Headings) -> String {
        render(doc, stylesheet: stylesheet, palette: palette, fonts: fonts, headings: headings).html
    }

    /// The builder's own rules, which a design cannot override, since it cannot use `!important`:
    /// - Every link prints its destination as text, so completeness covers it even where the PDF drops the clickable
    ///   annotation; the base style lets that text wrap, since designs cannot set overflow-wrap.
    /// - A section's title is never alone at the foot of a page (#467). Neither print path honours `break-after: avoid`,
    ///   so the title, kept whole, holds an empty block that may not break across pages, as tall as what must follow its
    ///   last line: where that room is not left, the title moves to the next page with its section. The block reaches the
    ///   title's bottom padding, bottom border and bottom margin at the markup contract's limits, then the next line
    ///   (2.5em or 30pt; 23pt at most in the bundled designs), or at least 150pt when the first entry has a description,
    ///   for its head (title, organisation, place, dates) and first line (143pt at most). Its negative bottom margin
    ///   gives back all but 1px, which makes a title whose block was pushed cross the page's end, so that it moves whole.
    /// - A forced break between a title and what follows it is ignored: after the title, before what follows it in the
    ///   section's start, and around an inline section's start. A break before a section, or after a first entry, stays.
    /// - A block section's start, its title and first block, never breaks across pages where it fits on one, so a short
    ///   first entry moves with its title; a longer start breaks inside, so the entry starts under its title. A start
    ///   whose first entry has a description breaks inside wherever it falls, since the title's reserve keeps the entry's
    ///   head and first line under the title; moved whole, it could leave most of a page empty above it (#620).
    /// - Nothing follows the last line: no bottom margin along the last elements, on `.cv` or on the body, and no bottom
    ///   padding on `.cv`. Space after the last line makes both print paths push out a blank page when the last page is
    ///   full; the page's own margin is the space at its foot (#467).
    /// - The text keeps the design's sizes. On an iPhone, WebKit's text autosizing enlarges the text of a page wider than
    ///   the screen (a 24px title to 30px), and with it on, the iOS print path left titles alone at a page's foot that
    ///   it keeps with their sections once it is off (#467).
    /// - The document's line height is at least the font scheme's smallest (`lineHeightStyle`).
    /// - Every entry is a block, whatever `display` its design gives it: printed across pages, a flex or grid entry is
    ///   cut through its lines, and its text lost (#638).
    /// - A later entry (not the first of its section) of five descriptions or fewer is kept whole, whatever its design
    ///   says (#638): a design need not keep it whole itself, and split, one of its lines could sit alone on a page.
    ///   A later entry of six descriptions or more breaks between two lines instead of moving whole, which left up to
    ///   most of a page empty: its head, kept whole, holds a reserve for the rest of the head and two lines, and its
    ///   third description from the end holds a reserve for the last two lines, so two lines of the entry sit on each
    ///   side of the break (`PageBreakStyle.splitStyle`). A design cannot change that. The first entry of a section keeps
    ///   the rules above, and the tail reserve.
    /// - A two-line entry head (#644) is kept whole: its title and dates never sit on another page than its
    ///   organisation and place. A stacked head has no such rule, so the designs that keep it print as before.
    /// - A side column's containers are laid out here alone (`ColumnStyle`, #469). One column has no such rule.
    static func baseStyle(for forms: MarkupForms) -> String {
        "html{-webkit-text-size-adjust:none!important}a{overflow-wrap:anywhere}"
        + ".cv-section-start{break-inside:avoid!important}.cv-section-start>*{break-inside:auto!important}"
        + ".cv-section-start:has(>.cv-entry>.cv-entry-description){break-inside:auto!important}"
        + ".cv-section-start>.cv-section-title{display:flow-root!important;break-inside:avoid!important}"
        + ".cv-section-title::after{content:\"\";display:block;height:\(PageBreakStyle.reserve);margin-bottom:calc(1px - \(PageBreakStyle.reserve));break-inside:avoid}"
        + ".cv-section-start:has(>.cv-entry>.cv-entry-description)>.cv-section-title::after"
        + "{height:\(PageBreakStyle.descriptionReserve);margin-bottom:calc(1px - \(PageBreakStyle.descriptionReserve))}"
        + ".cv-section-title{break-after:auto!important}.cv-section-title~*,.cv-section-title~* *{break-before:auto!important}"
        + ".cv-section-start:has(>.cv-section-title:only-child){break-after:auto!important}"
        + ".cv-section-start:has(>.cv-section-title:only-child)+*{break-before:auto!important}"
        + PageBreakStyle.entryStyle + PageBreakStyle.splitStyle(forms.layout) + headStyle(forms.entryHead)
        + HeaderMarkup.style(for: forms.header) + titleStyle(forms.sectionTitle)
        + DescriptionMarkup.style(for: forms.descriptions) + columnStyle(forms.layout)
        + "body,.cv{margin-bottom:0!important}.cv{padding-bottom:0!important}"
        + (1...maxDepth(forms)).map { ".cv" + String(repeating: ">:last-child", count: $0) }.joined(separator: ",")
        + "{margin-bottom:0!important}"
    }

    /// The rule that raises the document's line height to what the letters of `fonts` need (#1052). None for a design
    /// that gives them enough, or for a scheme that needs none.
    static func lineHeightStyle(_ stylesheet: ValidatedStylesheet, _ fonts: FontScheme) -> String {
        stylesheet.raisedLineHeight(for: fonts).map { ".cv{line-height:\($0)!important}" } ?? ""
    }

    /// The rule of a two-line head: it is kept whole. A stacked head adds nothing.
    static func headStyle(_ head: EntryHead) -> String {
        switch head {
        case .stacked: ""
        case .twoLines: ".cv-entry-head{break-inside:avoid!important}"
        }
    }

    /// The rule of a marked section title: its words are a box as wide as they are, whose own bottom border lies on the
    /// line under the title. The 1px the title's reserve keeps would part the two, so the box reaches past it.
    static func titleStyle(_ form: SectionTitleForm) -> String {
        switch form {
        case .plain: ""
        case .marked: ".cv-section-title-text{display:inline-block;margin-bottom:-1.5px}"
        }
    }

    /// The rules of a side column. Its entries are stacked whatever the design's head, so it is as deep as a stacked one.
    static func columnStyle(_ layout: PageLayout) -> String {
        switch layout {
        case .single: ""
        case .sideColumn: ColumnStyle.rules(sectionDepth: maxDepth(MarkupForms()))
        }
    }

    /// How deep the builder nests elements below `main.cv`: a section, its start, an entry, then a line of the entry
    /// (`p.cv-language > span` is as deep); a two-line head adds the head and its line around the title, the dates, the
    /// organisation and the place, and a side column its containers. The builder tests measure it on a document with every
    /// kind of section, in each form.
    static func maxDepth(_ forms: MarkupForms) -> Int {
        let section = switch forms.entryHead {
        case .stacked: 4
        case .twoLines: 6
        }
        return section + (forms.layout == .single ? 0 : ColumnStyle.depth)
    }

    public func render(_ doc: CVDocument, stylesheet: ValidatedStylesheet, palette: Palette,
                       fonts: FontScheme = .system, headings: Headings) -> RenderedDocument {
        let (content, columns) = content(doc, forms: stylesheet.forms, headings: headings)
        let body = el(.main, "cv", [(.dataSchema, "\(doc.schemaVersion)")], content)
        let tree = HTML.element(.html, attributes: [(.lang, Self.languageTag(doc.language))], children: [
            .element(.head, children: [
                .element(.meta, attributes: [(.charset, "utf-8")]),
                .element(.title, children: [.text(doc.person.name)]),
                .trustedStyle(Self.baseStyle(for: stylesheet.forms)),
                .trustedStyle(palette.customProperties + (stylesheet.readsTones ? palette.toneProperties : "")
                              + fonts.customProperties + Self.lineHeightStyle(stylesheet, fonts)),
                .trustedStyle(stylesheet.css),
            ]),
            .element(.body, children: [body]),
        ])
        return RenderedDocument(html: "<!DOCTYPE html>" + tree.rendered, textNodes: body.textNodes, columns: columns)
    }

    /// The header, then the sections in the design's layout, with the texts of each part where there is a side column. That
    /// column holds the sections `SectionPlacement` puts there; with none it is left out. An entry there has a stacked head
    /// whatever form the design has: with a name and its year on one line, a name that wraps is read back with the year in
    /// its middle (#469).
    private func content(_ doc: CVDocument, forms: MarkupForms,
                         headings: Headings) -> (elements: [HTML], columns: RenderedDocument.Columns?) {
        let markup = HeaderMarkup(person: doc.person, form: forms.header), header = markup.html
        switch forms.layout {
        case .single:
            let sections = doc.sections.compactMap { section($0, headings, forms: forms, keepsStarts: false) }
            return ([header] + sections, nil)
        case .sideColumn(let kinds):
            let placement = SectionPlacement(of: doc, beside: kinds, under: forms.header)
            var stacked = forms
            stacked.entryHead = .stacked
            let side = placement.side.compactMap { section($0, headings, forms: stacked, keepsStarts: true) }
            let main = placement.main.compactMap { section($0, headings, forms: forms, keepsStarts: true) }
            if side.isEmpty && main.isEmpty { return ([header], nil) }
            let cells = (side.isEmpty ? [] : [el(.aside, "cv-side", [], side)]) + [el(.div, "cv-main", [], main)]
            let columns = RenderedDocument.Columns(header: markup.textGroups, side: side.flatMap(\.textNodes),
                                                   main: main.flatMap(\.textNodes))
            return ([header, el(.div, "cv-columns", [], cells)], side.isEmpty ? nil : columns)
        }
    }

    /// `keepsStarts`: a long entry's head and first two descriptions are one element, which the base style keeps whole.
    private func section(_ s: Section, _ h: Headings, forms: MarkupForms, keepsStarts: Bool) -> HTML? {
        /// A section starts with `div.cv-section-start`, its title and `start`, which the base style keeps together (#467);
        /// `rest` follows it. A section with no entry is left out.
        func wrap(_ kind: String, _ title: String, _ items: [HTML], start: [HTML], rest: [HTML]) -> HTML? {
            items.isEmpty ? nil : el(.section, "cv-section", [(.dataSection, kind)],
                                     [el(.div, "cv-section-start", [], [heading(title)] + start)] + rest)
        }
        func heading(_ title: String) -> HTML {
            switch forms.sectionTitle {
            case .plain: el(.h2, "cv-section-title", [], [.text(title)])
            case .marked: el(.h2, "cv-section-title", [], [el(.span, "cv-section-title-text", [], [.text(title)])])
            }
        }
        func blocks(_ kind: String, _ title: String, _ items: [HTML]) -> HTML? {
            wrap(kind, title, items, start: Array(items.prefix(1)), rest: Array(items.dropFirst()))
        }
        /// Inline entries (skills, profiles, interests) share their lines, so their start is the title alone and the
        /// entries follow it, separated by one space or by a comma: a block of them could be longer than a page.
        func inline(_ kind: String, _ title: String, _ items: [HTML], between: HTML = .separator) -> HTML? {
            wrap(kind, title, items, start: [],
                 rest: items.enumerated().flatMap { $0.offset == 0 ? [$0.element] : [between, $0.element] })
        }
        /// What stands between two skills or two interests. Profiles hold an address each, so a space parts them.
        let listSeparator: HTML = switch forms.inlineLists {
        case .spaced: .separator
        case .commas: .comma
        }
        func date(_ d: DocumentDate) -> String {
            guard let m = d.month else { return "\(d.year)" }
            return (m < 10 ? "0\(m)" : "\(m)") + "/\(d.year)"
        }
        func period(_ p: DocumentPeriod?) -> [HTML] {
            guard let p else { return [] }
            let text: String
            switch p.end {
            case .present: text = "\(date(p.start)) – \(h.present)"
            case .date(let e): text = "\(date(p.start)) – \(date(e))"
            case .unspecified: text = date(p.start)          // ended, end not given: never shown as "present"
            }
            return [el(.p, "cv-entry-period", [], [.text(text)])]
        }
        func optional(_ tag: Tag, _ cls: String, _ value: String?) -> [HTML] {
            guard let v = value, !v.isEmpty else { return [] }
            return [el(tag, cls, [], [.text(v)])]
        }
        /// An entry: its head, its descriptions in the design's form, then its link. A long one may hold its head and first
        /// descriptions in `div.cv-entry-start`.
        func entry(title: String, subtitle: String, location: String? = nil, period: [HTML], description: String?,
                   link: [HTML] = []) -> HTML {
            let head = head(title, subtitle, location, period)
            let descriptions = DescriptionMarkup(lines: lines(description), form: forms.descriptions).html
            guard keepsStarts, descriptions.count >= PageBreakStyle.longEntryDescriptions else {
                return el(.article, "cv-entry", [], head + descriptions + link)
            }
            let start = el(.div, "cv-entry-start", [], head + descriptions.prefix(PageBreakStyle.startDescriptions))
            return el(.article, "cv-entry", [], [start] + descriptions.dropFirst(PageBreakStyle.startDescriptions) + link)
        }
        /// An entry's head in the design's form. Stacked: the title, the organisation, the place and the dates, a block
        /// each. Two lines (#644), in `div.cv-entry-head`: the title and the dates in `div.cv-entry-title-line`, then the
        /// organisation and the place, joined by a middle dot, in `p.cv-entry-subtitle-line`. A part with no value is left
        /// out, its dot too, and so is a line with no part. Either way the markup is in reading order.
        func head(_ title: String, _ subtitle: String, _ location: String?, _ period: [HTML]) -> [HTML] {
            switch forms.entryHead {
            case .stacked:
                return optional(.h3, "cv-entry-title", title) + optional(.p, "cv-entry-subtitle", subtitle)
                    + optional(.p, "cv-entry-location", location) + period
            case .twoLines:
                let titleLine = optional(.h3, "cv-entry-title", title) + period
                let parts = optional(.span, "cv-entry-subtitle", subtitle) + optional(.span, "cv-entry-location", location)
                let joined = Array(parts.map { [$0] }.joined(separator: [HTML.middleDot]))
                let lines = (titleLine.isEmpty ? [] : [el(.div, "cv-entry-title-line", [], titleLine)])
                    + (parts.isEmpty ? [] : [el(.p, "cv-entry-subtitle-line", [], joined)])
                return lines.isEmpty ? [] : [el(.div, "cv-entry-head", [], lines)]
            }
        }
        /// The person's line breaks reach the page as paragraphs: one `<p>` per non-blank line (#21). A blank line adds
        /// nothing, since the paragraphs are already apart.
        func lines(_ value: String?) -> [String] {
            (value ?? "").split(separator: "\n", omittingEmptySubsequences: true).filter { !$0.allSatisfy(\.isWhitespace) }.map(String.init)
        }
        switch s {
        case .summary(let text):
            return blocks("summary", h.summary, lines(text).map { el(.p, "cv-summary", [], [.text($0)]) })
        case .experience(let items):
            return blocks("experience", h.experience, items.map { i in
                entry(title: i.role, subtitle: i.company, location: i.location, period: period(i.period),
                      description: i.description)
            })
        case .education(let items):
            return blocks("education", h.education, items.map { i in
                entry(title: i.degree, subtitle: i.school, period: period(i.period),
                      description: i.description)
            })
        case .skills(let items):
            return inline("skills", h.skills, items.map { i in
                // A rated skill prints its level as text, "4/5", which a reader, a copy and a CV parser keep (#619).
                let level = i.rating.map { [HTML.noBreakSpace, el(.span, "cv-skill-level", [], [.text("\($0)/\(SkillItem.ratings.upperBound)")])] } ?? []
                return el(.span, "cv-skill", i.rating.map { [(.dataRating, "\($0)")] } ?? [], [.text(i.name)] + level)
            }, between: listSeparator)
        case .languages(let items):
            return blocks("languages", h.languages, items.map { i in
                el(.p, "cv-language", [], [.text(i.language + " "), el(.span, "cv-language-level", [], [.text(h.levelName(i.level))])])
            })
        case .certifications(let items):
            return blocks("certifications", h.certifications, items.map { i in
                let link = i.url.flatMap(WebLink.init).map { [el(.a, "cv-entry-link", [(.href, $0.url)], [.text($0.url)])] } ?? []
                let year = i.year.map { [el(.p, "cv-entry-period", [], [.text("\($0)")])] } ?? []
                return entry(title: i.name, subtitle: i.issuer, period: year, description: i.description, link: link)
            })
        case .profiles(let links):
            return inline("profiles", h.profiles, links.compactMap { l in
                guard let link = WebLink(l.url) else { return nil }
                return el(.a, "cv-profile", [(.href, link.url)], [el(.span, "cv-profile-platform", [], [.text(l.platform)]), .separator,
                                                                 el(.span, "cv-profile-url", [], [.text(link.url)])])
            })
        case .interests(let items):
            return inline("interests", h.interests, items.map { el(.span, "cv-interest", [], [.text($0)]) }, between: listSeparator)
        }
    }
}
