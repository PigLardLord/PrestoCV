import SwiftUI

/// The line of a form that opens a page of its own: a title, under it a line, a level on the right (under the texts at the
/// accessibility sizes), and a chevron. A tap opens the page.
///
/// The texts are the person's own, so they read as text and not as a button: the row sits in a button of a form, where a
/// hierarchical style (`.secondary`, `.tertiary`) takes the tint, so every text of the row names its colour (#622).
struct PageRow: View {
    private let title: String
    private let line: Line?
    private let level: Text?
    private let action: () -> Void
    @Environment(\.wordsLanguage) private var language

    /// The line under the title: words in the language of the row, or a text that names its own.
    private enum Line {
        case words(String)
        case spoken(Text)
    }

    init(title: String, line: String?, level: Text?, action: @escaping () -> Void) {
        self.title = title
        self.line = line.map(Line.words)
        self.level = level
        self.action = action
    }

    /// A row whose line VoiceOver reads in other languages than its title.
    init(title: String, spokenLine: Text?, level: Text?, action: @escaping () -> Void) {
        self.title = title
        line = spokenLine.map(Line.spoken)
        self.level = level
        self.action = action
    }

    /// The share of the secondary grey that the arrow keeps, which makes it as light as the system's tertiary label.
    private static let arrowOpacity = 0.5

    var body: some View {
        ActionRow(action: action) {
            HStack(spacing: Spacing.small) {
                SideBySide(.rowParts) {
                    texts
                    if let level {
                        level.foregroundStyle(Color.secondary)
                    }
                }
                Image(symbol: .opensPage)
                    .font(.noteStrong)
                    .foregroundStyle(Color.secondary.opacity(Self.arrowOpacity))
                    .accessibilityHidden(true)
            }
        }
    }

    private var texts: some View {
        VStack(alignment: .leading) {
            Text(verbatim: title, spokenIn: language)
                .foregroundStyle(Color.primary)
            if let line {
                text(of: line)
                    .font(.detail)
                    .foregroundStyle(Color.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func text(of line: Line) -> Text {
        switch line {
        case .words(let words): Text(verbatim: words, spokenIn: language)
        case .spoken(let text): text
        }
    }
}
