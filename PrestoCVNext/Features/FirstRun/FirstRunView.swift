import PrestoCVPresentation
import SwiftUI

/// The first screen of a first run: the welcome on the brand's green with its covers, then the ways to start under a
/// heading, and a line saying that nothing asks for an account. At the accessibility text sizes and in compact height
/// the ways to start come first (`FirstRunHeader`). The notice of the coach's questions left halfway, when there is
/// one, stands before the ways to start. On a large screen it stands in the middle at the readable width.
struct FirstRunView: View {
    let firstRun: FirstRunViewModel
    /// The notice of the coach's questions left halfway, nil while there is none.
    let coachReminder: CoachReminderView?
    /// Opens what the person chose.
    let choose: (StartChoice) -> Void

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                FirstRunHeader {
                    ScreenTitle("firstRun.title")
                        .accessibilityIdentifier("firstRun.title")
                    WholeWordsText("firstRun.message")
                } choices: {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        if let coachReminder {
                            coachReminder
                                .padding(.bottom, Spacing.small)
                        }
                        Text("start.heading")
                            .font(.groupLabel)
                            .foregroundStyle(.secondary)
                            .accessibilityAddTraits(.isHeader)
                        StartChoicesView(firstRun: firstRun, choose: choose)
                        Text("firstRun.footer")
                            .footerTextStyle()
                    }
                }
                .screenColumn(.standalone)
                // Centred in the screen while it fits, scrolled from the top when it does not
                .frame(minHeight: proxy.size.height)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("firstRun")
    }
}
