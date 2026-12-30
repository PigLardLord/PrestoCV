import SwiftUI

// A part of the app whose words are in another language than the app's own, such as the coach's chat when its questions
// are in the language of the CV (#968): the part names it once, and the pieces inside look their words up in it and
// have VoiceOver read them with its voice.

extension EnvironmentValues {
    /// The tag of the language the words of this part are in; nil for the app's own.
    @Entry var wordsLanguage: String?
}

extension View {
    /// Shows the words of this part in `language`, a tag; nil goes back to the app's own, whose locale is `app`.
    func wordsLanguage(_ language: String?, app: Locale) -> some View {
        environment(\.wordsLanguage, language)
            .environment(\.locale, language.map(Locale.init(identifier:)) ?? app)
    }
}

extension Text {
    /// Words of the catalog in `language`, which VoiceOver reads in it; nil for the app's own.
    init(_ words: LocalizedStringResource, spokenIn language: String?) {
        guard let language else {
            self.init(words)
            return
        }
        var words = words
        words.locale = Locale(identifier: language)
        self.init(verbatim: String(localized: words), spokenIn: language)
    }

    /// Words shown as they are, which VoiceOver reads in `language`; nil for the app's own. The typesetting language is
    /// what reaches VoiceOver (iOS 27); the `languageIdentifier` of an attributed string does not. A text
    /// that can be selected (`textSelection`) loses it: give it an `accessibilityLabel` of these words.
    init(verbatim words: String, spokenIn language: String?) {
        guard let language else {
            self.init(verbatim: words)
            return
        }
        self = Text(verbatim: words).typesettingLanguage(Locale.Language(identifier: language))
    }

    /// Words shown as they are, read in `language`, that end by naming `name`, which is read in `nameLanguage`.
    init(verbatim words: String, spokenIn language: String?, naming name: String, spokenIn nameLanguage: String?) {
        guard let place = words.ranges(of: name).last else {
            self.init(verbatim: words, spokenIn: language)
            return
        }
        let before = Text(verbatim: String(words[..<place.lowerBound]), spokenIn: language)
        let named = Text(verbatim: name, spokenIn: nameLanguage)
        let after = Text(verbatim: String(words[place.upperBound...]), spokenIn: language)
        self = Text("\(before)\(named)\(after)")
    }
}
