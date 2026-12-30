internal import PrestoCVDomain

/// A language a PDF can be written in, as a BCP 47 tag ("it", "pt-BR"): a code, which the view names (R13).
public struct ExportLanguage: Hashable, Sendable {
    let language: DocumentLanguage

    /// The tag, in canonical case.
    public var tag: String { language.tag }

    /// Nil when `tag` is no language tag.
    public init?(_ tag: String) {
        guard let language = DocumentLanguage(tag) else { return nil }
        self.language = language
    }

    init(language: DocumentLanguage) { self.language = language }

    /// The first of `tags` that is a language tag, English when none is: the app's language, from the languages of the
    /// app in the order the system prefers them, which the sheet offers first.
    public static func preferred(_ tags: [String]) -> ExportLanguage {
        for tag in tags {
            if let language = ExportLanguage(tag) { return language }
        }
        return ExportLanguage(language: .english)
    }

    /// This language as a sheet offers it: itself when it is one of `languages`, else the one of the same language
    /// without a region. The app is written in "pt-PT" and "es-ES" too (#590), while a PDF's headings are offered in
    /// "pt" and "es"; a menu shows only a language it offers. Itself when none of `languages` is of its language.
    public func offered(among languages: [ExportLanguage]) -> ExportLanguage {
        if languages.contains(self) { return self }
        let code = tag.prefix { $0 != "-" }
        return languages.first { $0.tag == code } ?? self
    }
}

/// A language the person picked in the export sheet, for VoiceOver to tell: each pick is a new value, so a pick of the
/// language already shown is told again.
public struct LanguageChoice: Hashable, Sendable {
    public let language: ExportLanguage
    let ordinal: Int
}
