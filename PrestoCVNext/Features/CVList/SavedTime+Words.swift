import PrestoCVPresentation
import SwiftUI

extension SavedTime {
    /// "2 days ago", as it stands after "saved" in the language of `locale`.
    func words(in locale: Locale) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.dateTimeStyle = wording == .numbered ? .numeric : .named
        formatter.formattingContext = .middleOfSentence
        return formatter.localizedString(for: saved, relativeTo: now)
    }
}
