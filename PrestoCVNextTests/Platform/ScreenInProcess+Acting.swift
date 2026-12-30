#if os(iOS)
import SwiftUI
import Testing
import UIKit

/// What a person does on a screen shown in process besides tapping a row: types in a field, chooses in a menu, takes an
/// action of VoiceOver's rotor, answers a question the system shows.
extension ScreenInProcess {
    typealias TextInput = UIView & UITextInput

    // MARK: Reading

    /// Whether any name VoiceOver reaches holds `words`: a row reads all its texts as one name.
    func reads(_ words: String) -> Bool {
        names.contains { $0.contains(words) }
    }

    /// Waits until a name holds `words`.
    func waitToRead(_ words: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await wait("“\(words)” is read", sourceLocation: sourceLocation) { self.reads(words) }
    }

    /// The value VoiceOver reads after the name that starts with `start`, as a menu's choice.
    func value(of start: String) -> String? {
        element(start)?.accessibilityValue
    }

    func isSelected(_ start: String) -> Bool {
        element(start)?.accessibilityTraits.contains(.selected) ?? false
    }

    /// The frame of what a finger can tap for the element named `start`; empty when there is none.
    func frame(of start: String) -> CGRect {
        element(start)?.accessibilityFrame ?? .zero
    }

    /// The notes VoiceOver reads after the name of a field, such as that its text cannot be read. The note on screen is
    /// hidden from VoiceOver, since the field carries it.
    var notes: [String] {
        reached(under: front).flatMap { node -> [String] in
            let content = #selector(getter: AXCustomContentProvider.accessibilityCustomContent)
            guard node.responds(to: content) else { return [] }
            return (node.perform(content)?.takeUnretainedValue() as? [AXCustomContent] ?? []).map(\.value)
        }
    }

    /// Waits until a field carries the note `words`.
    func waitForNote(_ words: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await wait("“\(words)” is noted", sourceLocation: sourceLocation) { self.notes.contains(words) }
    }

    /// The elements VoiceOver reaches and the containers around them: a container carries actions too. A row that has
    /// gone can leave its empty cell behind, with its actions and with nothing to read.
    private func reached(under node: NSObject) -> [NSObject] {
        guard !node.accessibilityElementsHidden else { return [] }
        if node.isAccessibilityElement { return [node] }
        let below = VoiceOverTree.children(of: node).flatMap(reached(under:))
        return below.isEmpty ? [] : [node] + below
    }

    // MARK: Typing

    /// The text in the field named `label`, the first one of that name; nil when no field has it.
    func text(in label: String) -> String? {
        guard let input = inputs(named: label).first else { return nil }
        return input.textRange(from: input.beginningOfDocument, to: input.endOfDocument).flatMap(input.text(in:))
    }

    /// The grey prompt an empty field named `label` shows; nil when no field has that name.
    func prompt(in label: String) -> String? {
        inputs(named: label).lazy.compactMap { ($0 as? UITextField)?.placeholder }.first
    }

    /// Puts the cursor in the field named `label` and types `text` over what it holds, as the keyboard does. The test
    /// has the keyboard to itself (`.keyboardToItself`), or another test's window could take the cursor from it.
    func type(_ text: String, into label: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        try #require(
            UIWindow.testHasTheKeyboard, "A test that types has the trait .keyboardToItself",
            sourceLocation: sourceLocation)
        let input = try #require(
            inputs(named: label).first, "\(label) is a field; the screen reads \(names)",
            sourceLocation: sourceLocation)
        #expect(input.becomeFirstResponder(), "\(label) takes the cursor", sourceLocation: sourceLocation)
        input.selectedTextRange = input.textRange(from: input.beginningOfDocument, to: input.endOfDocument)
        input.insertText(text)
    }

    /// Types a line break at the end of the field named `label`, which is what Return gives a field that wraps.
    func typeReturn(into label: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let input = try #require(inputs(named: label).first, "\(label) is a field", sourceLocation: sourceLocation)
        input.selectedTextRange = input.textRange(from: input.endOfDocument, to: input.endOfDocument)
        input.insertText("\n")
    }

    /// Presses Return in the field named `label`, a field of one line: the
    /// delegate is asked first, then the field sends the event that ends its editing on Return.
    func pressReturn(in label: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let field = try #require(
            inputs(named: label).first as? UITextField, "\(label) has one line", sourceLocation: sourceLocation)
        _ = field.delegate?.textFieldShouldReturn?(field)
        field.sendActions(for: .editingDidEndOnExit)
    }

    /// Whether the cursor is in the field named `label`.
    func hasTheCursor(_ label: String) -> Bool {
        inputs(named: label).contains { $0.isFirstResponder }
    }

    /// Whether the top of the field named `label` stands on the screen. Asked of the field's own view: a list keeps the
    /// row with the cursor also when it is scrolled away, and VoiceOver's frame of that row is at infinity.
    func isInSight(_ label: String) -> Bool {
        guard let field = inputs(named: label).first, field.window != nil else { return false }
        let hidden = sequence(first: field as UIView, next: \.superview).contains { $0.isHidden || $0.alpha == 0 }
        let top = field.convert(field.bounds, to: window).minY
        return !hidden && top >= 0 && top < window.bounds.maxY
    }

    /// Selects all the text of the field named `label`, a text view, and gives whether the system offers to copy it
    /// then. The cursor leaves the field after.
    func selects(_ label: String) -> Bool {
        guard let view = inputs(named: label).first as? UITextView, view.isSelectable, view.becomeFirstResponder()
        else { return false }
        defer { view.resignFirstResponder() }
        view.selectAll(nil)
        return view.selectedRange.length == view.text.utf16.count
            && view.canPerformAction(#selector(UIResponderStandardEditActions.copy(_:)), withSender: nil)
    }

    /// Leaves the field typed in with the Done above the keyboard, once the screen offers it: it shows when the field
    /// has the focus, and it goes when the focus has left.
    func leaveTheField(sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let done = String(localized: "editor.done")
        try await wait("Done is offered", sourceLocation: sourceLocation) { self.names.contains(done) }
        let tapped = ContinuousClock.now
        try tap(done, sourceLocation: sourceLocation)
        try await wait(
            "Done goes; \(self.whatKeptDone(since: tapped))", sourceLocation: sourceLocation
        ) { !self.names.contains(done) }
    }

    /// What tells apart a Done that stays: a tap that did nothing leaves the cursor in its field and brings no notice,
    /// and a bar that did not fold shows which of the keyboard's notices came, and in what order.
    private func whatKeptDone(since tapped: ContinuousClock.Instant) -> String {
        let cursor = Self.inputs(under: front).contains { $0.isFirstResponder }
        return "a field has the cursor: \(cursor ? "yes" : "no"); \(RealKeyboard.story(since: tapped))"
    }

    /// The fields named `label`, in the order VoiceOver reads them. The element SwiftUI gives VoiceOver is not the
    /// field itself, so a field is known by its place on the screen.
    private func inputs(named label: String) -> [any TextInput] {
        let all = Self.inputs(under: front)
        return VoiceOverTree.elements(under: front).filter { $0.accessibilityLabel == label }.compactMap { element in
            if let input = element as? any TextInput { return input }
            let place = element.accessibilityFrame
            return all.first { $0.convert($0.bounds, to: nil).insetBy(dx: -8, dy: -8).contains(place.center) }
        }
    }

    private static func inputs(under view: UIView) -> [any TextInput] {
        if let input = view as? any TextInput { return [input] }
        return view.subviews.flatMap(inputs(under:))
    }

    // MARK: Scrolling

    /// What scrolls the most on the screen: a form or a list, whose rows are cells, or a page.
    var scroller: UIScrollView? {
        func scrollers(in view: UIView) -> [UIScrollView] {
            view.subviews.flatMap(scrollers(in:)) + [view as? UIScrollView].compactMap { $0 }
        }
        return scrollers(in: front).max { $0.contentSize.height < $1.contentSize.height }
    }

    /// Puts the end of what scrolls on the screen, as far as a finger can leave it. A test does it again at each look:
    /// the rows above are measured as they come.
    func scrollToTheEnd() {
        guard let scroller else { return }
        let highest = -scroller.adjustedContentInset.top
        let end = scroller.contentSize.height + scroller.adjustedContentInset.bottom - scroller.bounds.height
        scroller.contentOffset.y = max(highest, end)
    }

    /// Puts the top of what is called `name` just under `edge`, or as near as a finger can bring it: `scroller` never
    /// goes past its end.
    func scroll(_ scroller: UIScrollView, to name: String, below edge: CGFloat) {
        let highest = -scroller.adjustedContentInset.top
        let end = scroller.contentSize.height + scroller.adjustedContentInset.bottom - scroller.bounds.height
        let wanted = scroller.contentOffset.y + frame(of: name).minY - edge
        scroller.contentOffset.y = min(max(highest, end), max(highest, wanted.rounded(.down)))
    }

    // MARK: Menus

    /// Opens the menu whose name starts with `start`, and chooses `option` in it. A menu that opens takes the keyboard
    /// away, as a sheet does, so the test has the trait `.keyboardToItself`. The system draws the open menu where
    /// VoiceOver's tree of this window does not reach: its items are asked of the menu itself.
    func choose(
        _ option: String, in start: String, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let button = try #require(
            element(start).flatMap(menuControl(of:)), "\(start) is a menu; the screen reads \(names)",
            sourceLocation: sourceLocation)
        let menu = try #require(
            button.contextMenuInteraction, "\(start) opens a menu", sourceLocation: sourceLocation)
        button.performPrimaryAction()
        var offered: [UIAction] = []
        try await wait(
            "\(start) offers \(option) among \(offered.map(\.title))", sourceLocation: sourceLocation
        ) {
            menu.updateVisibleMenu { visible in
                offered = Self.actions(of: visible)
                return visible
            }
            return offered.contains { $0.title == option }
        }
        let action = try #require(offered.first { $0.title == option }, sourceLocation: sourceLocation)
        menu.dismissMenu()
        try await wait("The menu closes", sourceLocation: sourceLocation) {
            self.window.rootViewController?.presentedViewController == nil
        }
        action.performWithSender(button, target: nil)
    }

    /// The control that opens the menu of `element`: the element itself or what holds it. The element of a menu with a
    /// label of the app names neither, so it is the control with a menu drawn where the element is.
    func menuControl(of element: NSObject) -> UIControl? {
        if let control = enclosingControl(of: element) { return control }
        let place = element.accessibilityFrame
        return Self.controls(under: front).first { control in
            control.contextMenuInteraction != nil
                && UIAccessibility.convertToScreenCoordinates(control.bounds, in: control)
                    .contains(CGPoint(x: place.midX, y: place.midY))
        }
    }

    private static func controls(under view: UIView) -> [UIControl] {
        (view as? UIControl).map { [$0] } ?? view.subviews.flatMap(controls(under:))
    }

    /// The actions of `menu`, those of its sections and submenus too.
    static func actions(of menu: UIMenu) -> [UIAction] {
        menu.children.flatMap { child in
            (child as? UIAction).map { [$0] } ?? (child as? UIMenu).map(actions(of:)) ?? []
        }
    }

    // MARK: Actions

    /// The names of the actions VoiceOver's rotor offers anywhere on the screen.
    var actions: [String] {
        customActions.map(\.name)
    }

    /// Takes the first action named `name` of VoiceOver's rotor; on the element that starts with `start`, if given.
    func perform(
        _ name: String, on start: String? = nil, sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let offered = if let start {
            element(start).map { $0.accessibilityCustomActions ?? [] } ?? []
        } else {
            customActions
        }
        let action = try #require(
            offered.first { $0.name == name },
            "\(name) is offered among \(offered.map(\.name)); the screen reads \(names)",
            sourceLocation: sourceLocation)
        if let handler = action.actionHandler {
            #expect(handler(action), "\(name) is done", sourceLocation: sourceLocation)
        } else {
            let target = try #require(action.target as? NSObject, sourceLocation: sourceLocation)
            _ = target.perform(action.selector, with: action)
        }
    }

    private var customActions: [UIAccessibilityCustomAction] {
        reached(under: front).flatMap { $0.accessibilityCustomActions ?? [] }
    }

    // MARK: Questions

    /// The alert or the dialog the screen shows now.
    var question: UIAlertController? {
        frontController as? UIAlertController
    }

    /// Waits for the question titled `title`.
    func waitToBeAsked(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await wait("“\(title)” is asked", sourceLocation: sourceLocation) {
            self.question?.title == title && self.question?.isBeingPresented == false
        }
    }

    /// Chooses the button `title` of the question on screen, and waits until the question has gone.
    func answer(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let alert = try #require(question, "A question is on screen", sourceLocation: sourceLocation)
        try answer(alert, with: title, sourceLocation: sourceLocation)
        try await wait("The question goes", sourceLocation: sourceLocation) {
            alert.presentingViewController == nil && self.question == nil
        }
        // UIKit has taken the alert away, but SwiftUI clears the flag that asked it in its next update: until then the
        // same question cannot be asked again.
        front.setNeedsLayout()
        front.layoutIfNeeded()
    }
}

private extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
#endif
