/// A language the coach offers the CV in (#968), with the country whose flag stands beside its name.
public struct CoachLanguage: Hashable, Sendable, Identifiable {
    public let language: ExportLanguage
    /// The country's ISO 3166 code; nil for a language with none, whose name then stands alone.
    public let country: String?

    public var id: String { language.tag }

    /// The flag of the country, as an emoji: the two letters of its code as regional indicators, which the system draws
    /// as one flag; nil without a country, or with a code that is not two letters from A to Z.
    public var flag: String? {
        guard let letters = country?.unicodeScalars, letters.count == 2 else { return nil }
        let (indicatorA, letterA): (UInt32, UInt32) = (0x1F1E6, 0x41)
        var flag = String.UnicodeScalarView()
        for letter in letters {
            guard ("A"..."Z").contains(letter),
                  let indicator = Unicode.Scalar(indicatorA + letter.value - letterA) else { return nil }
            flag.append(indicator)
        }
        return String(flag)
    }

    /// The languages of `supported`, those the app can make a CV in, as the question offers them: the app's own first,
    /// with its own tag, then English, then the others in the order `comesBefore` gives their names. A language the app
    /// gains is offered with no change here.
    /// - Parameters:
    ///   - app: The language of the app. It is offered only when a CV can be made in it.
    ///   - region: The country the person's device is set to.
    ///   - comesBefore: Whether the name of a language comes before another's, in the app's language: names belong to
    ///     the app's edge (R13).
    public static func offered(
        _ supported: [ExportLanguage], app: ExportLanguage, region: String?,
        comesBefore: (ExportLanguage, ExportLanguage) -> Bool
    ) -> [CoachLanguage] {
        func isTheApps(_ language: ExportLanguage) -> Bool { language.primary == app.primary }
        let own = supported.contains(where: isTheApps) ? [app] : []
        let others = supported.filter { !isTheApps($0) }
        let english = others.filter { $0.primary == "en" }
        let rest = others.filter { $0.primary != "en" }.sorted(by: comesBefore)
        return (own + english + rest).map {
            CoachLanguage(language: $0, country: country(of: $0, app: app, region: region))
        }
    }

    /// The flag is a choice of ours, never worked out from the language's code: many countries share a language.
    private static func country(of language: ExportLanguage, app: ExportLanguage, region: String?) -> String? {
        switch language.primary {
        case "de": "DE"
        case "en": region == "IE" ? "IE" : "GB"
        case "es": "ES"
        case "fr": "FR"
        case "it": "IT"
        case "pt": isBrazilian(app, region: region) ? "BR" : "PT"
        default: nil
        }
    }

    /// Whether the person's Portuguese is Brazil's: by the country of the device, else by the app's own Portuguese.
    private static func isBrazilian(_ app: ExportLanguage, region: String?) -> Bool {
        switch region {
        case "BR": true
        case "PT": false
        default: app.primary == "pt" && app.tag != "pt-PT"
        }
    }
}

private extension ExportLanguage {
    /// The language without its region, "pt" of "pt-BR".
    var primary: Substring { tag.prefix { $0 != "-" } }
}
