import SwiftUI
import PrestoCVPresentation

/// The words of an option of the coach in the language of the CV or of the questions: read from the catalog in that
/// language, not in the one the app shows, since the option goes into the document (R13, #968).
enum CoachCVWords {
    static func text(for key: String, in language: ExportLanguage) -> String {
        var resource = LocalizedStringResource(String.LocalizationValue(key))
        resource.locale = Locale(identifier: language.tag)
        return String(localized: resource)
    }
}
