import SwiftUI

/// How far the person is in a series of steps, such as the questions of the coach (#719): a thin line under the bar,
/// filled in the accent up to the step they are at. It is for the eye only: the screen says the same in words, in its
/// title.
struct ProgressLine: View {
    private let position: Int
    private let total: Int

    /// `position` is the step the person is at, from 1, of `total`.
    init(position: Int, of total: Int) {
        self.position = position
        self.total = total
    }

    var body: some View {
        ProgressView(value: Double(min(max(position, 0), max(total, 1))), total: Double(max(total, 1)))
            .accessibilityHidden(true)
    }
}
