import PrestoCVPresentation
import SwiftUI

/// The line that tells a share of the PDF could not go through, and that Share can be tapped again. It shows until the
/// next try, a share that goes through or the next export.
struct ShareFailedLine: View {
    let failure: ShareFailure?

    var body: some View {
        if let failure {
            StatusLine(failure.words, tone: .problem)
                .accessibilityIdentifier("export.share.failed")
        }
    }
}

extension ShareFailure {
    /// The words that tell the share failed.
    var words: LocalizedStringResource { "export.share.failed" }
}
