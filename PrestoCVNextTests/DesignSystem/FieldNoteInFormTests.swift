#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// The sizes a note took in the form, in the order it took them.
@MainActor
private final class NoteSizes {
    var seen: [CGSize] = []
}

/// A row of the form shaped like a job's: its fields, then the period, whose note sits under the dates and the switch,
/// then the description. The description, a field that grows to several lines, is what made the form cut a note in the
/// same row to one line. The test target cannot build the editor's own values, so the row is built from the same views.
private struct PeriodRow: View {
    let note: LocalizedStringResource
    let sizes: NoteSizes

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            TextField("Company", text: .constant("Maasbouw"))
            VStack(alignment: .leading, spacing: Spacing.medium) {
                date("Start month", year: "2021")
                Toggle(isOn: .constant(false)) { Text(verbatim: "I work here now") }
                    .frame(minHeight: TapTarget.minimumHeight)
                date("End month", year: "2019")
                FieldNote(note)
                    .onGeometryChange(for: CGSize.self) { proxy in
                        proxy.size
                    } action: { size in
                        sizes.seen.append(size)
                    }
            }
            TextField("Description", text: .constant("Ran crews of twelve on housing sites."), axis: .vertical)
        }
        .padding(.vertical, Spacing.small)
        .contextMenu { Button("Delete") {} }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) { Button("Delete") {} }
    }

    private func date(_ label: String, year: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.medium) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(verbatim: label).font(.footnote)
                Picker(selection: .constant(3)) {
                    Text(verbatim: "March").tag(3)
                } label: {
                    Text(verbatim: label)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(minHeight: TapTarget.minimumHeight)
            }
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(verbatim: "Year").font(.footnote)
                TextField("Year", text: .constant(year))
            }
        }
    }
}

/// A row with a label over a field that grows to several lines, as every labeled field is at the accessibility sizes.
private struct LabelledRow<Label: View>: View {
    let label: Label
    let sizes: NoteSizes

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            label
                .onGeometryChange(for: CGSize.self) { proxy in
                    proxy.size
                } action: { size in
                    sizes.seen.append(size)
                }
            TextField("Answer", text: .constant("Ran crews of twelve on housing sites."), axis: .vertical)
        }
    }
}

@Suite("The words around a field in a form, its label and its note, show all their lines")
@MainActor
struct FieldNoteInFormTests {
    /// The width in points of the narrowest iPhone the app runs on.
    private static let narrowestPhoneWidth: CGFloat = 375

    private let words = LocalizedStringResource(
        stringLiteral: "Not saved: the end comes before the start. Change one of the two dates."
    )

    /// The size a text takes alone at the width, drawn at the scale of the screen.
    private func alone(_ text: some View, width: CGFloat, scale: CGFloat) throws -> CGSize {
        let renderer = ImageRenderer(content: text)
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        var size: CGSize?
        renderer.render { laidOut, _ in size = laidOut }
        return try #require(size, "The renderer laid the text out")
    }

    @Test("Under the dates and the switch of a period, the note takes the lines it takes alone at its width")
    func noteUnderAPeriodShowsAllItsLines() async throws {
        let sizes = NoteSizes()
        try await showsAllItsLines(FieldNote(words), in: PeriodRow(note: words, sizes: sizes), sizes)
    }

    @Test("Over a field of several lines, a long label takes the lines it takes alone at its width")
    func labelOverAFieldShowsAllItsLines() async throws {
        let sizes = NoteSizes()
        let label = FieldLabel(words)
        try await showsAllItsLines(label, in: LabelledRow(label: label, sizes: sizes), sizes)
    }

    /// Lays `row` out in a form as wide as the narrowest iPhone until `settled`, for five seconds at most: the form
    /// lays the row out over the next passes of the main run loop, and may size it more than once. `settled` is given
    /// the scale of the screen.
    private func inAForm(_ row: some View, until settled: (CGFloat) throws -> Bool) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        // As wide as the narrowest iPhone, so that a text takes two lines on every device the test runs on: on an
        // iPad the row is wide enough for the text to take one, and there would be nothing for the form to cut
        let height = scene.coordinateSpace.bounds.height
        window.frame = CGRect(origin: .zero, size: CGSize(width: Self.narrowestPhoneWidth, height: height))
        window.rootViewController = UIHostingController(rootView: Form { Section { row } }.formStyle(.grouped))
        window.showForTheTest()
        defer { window.isHidden = true }
        for _ in 0..<200 {
            if try settled(window.traitCollection.displayScale) { return }
            try await Task.sleep(for: .milliseconds(25))
        }
    }

    /// Lays `row` out in a form, and expects the text in it, whose sizes `sizes` holds, to be as
    /// tall as `text` is alone.
    private func showsAllItsLines(_ text: some View, in row: some View, _ sizes: NoteSizes) async throws {
        var expected: CGSize?
        var scale: CGFloat = 1
        try await inAForm(row) { displayScale in
            scale = displayScale
            guard let last = sizes.seen.last else { return false }
            let alone = try alone(text, width: last.width, scale: scale)
            expected = alone
            return abs(last.height - alone.height) < 1
        }
        let inForm = try #require(sizes.seen.last, "The form laid the text out")
        let whole = try #require(expected)
        let line = try alone(text, width: 10_000, scale: scale).height
        try #require(whole.height > line * 1.5, "At \(inForm.width) points the text takes two lines or more: \(whole)")
        #expect(abs(inForm.height - whole.height) < 1, "In the form \(sizes.seen), alone \(whole)")
    }
}
#endif
