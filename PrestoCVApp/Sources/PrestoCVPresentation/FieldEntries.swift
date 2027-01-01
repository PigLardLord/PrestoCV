/// What the fields of a form were handed last, so that a text handed over twice is one entry (#478). A text field can
/// hand the same text over twice: the second time it comes against the text the field kept, and a pasted text with a
/// line break, kept with a space, would then read as the return key over that space (`FieldEntry`), and the focus would
/// move on. The same text handed over again, once, while the field still holds what it kept of it, changes nothing; a
/// third time it is the person's, such as the return key over that space, and reads as `FieldEntry` says. A return key
/// is not remembered, so that it moves on each time it comes.
public struct FieldEntries: Hashable, Sendable {
    private struct Last: Hashable, Sendable {
        let handedOver: String
        let kept: String
    }

    private var last: [EditorField: Last] = [:]

    public init() {}

    /// What `field` keeps when its text `old` became `new`, as `FieldEntry` says, unless `new` is what the field was
    /// handed last and `old` what it kept of it: then the field keeps `old`, and the memory of that hand-over goes.
    public mutating func entry(_ new: String, after old: String, in field: EditorField) -> FieldEntry {
        if let last = last[field], last.handedOver == new, last.kept == old {
            self.last[field] = nil
            return .text(old)
        }
        let entry = FieldEntry(new, after: old, in: field)
        switch entry {
        case .text(let kept): last[field] = Last(handedOver: new, kept: kept)
        case .returnKey: last[field] = nil
        }
        return entry
    }

    /// What the field of the coach keeps of an answer to a question with this `field`, nil for one with choices. The
    /// return key sends it. An answer of several lines keeps the breaks of a pasted text (#1042); any other is one
    /// line, as an interest is.
    public mutating func answer(_ new: String, after old: String, to field: CoachField?) -> FieldEntry {
        field == .lines ? FieldEntry(ofLines: new, after: old) : entry(new, after: old, in: .interest)
    }
}
