import Foundation

/// A skill or an interest as a chip (#697): its row, what it is called, and the level of a skill. The view words the
/// name and the level (R13).
public struct EditorChip: Hashable, Sendable, Identifiable {
    public let id: RowID
    /// What the chip shows: the row's text, or what a row of its section with none is called.
    public let name: RowName
    /// The level of a skill; nil for an interest, a skill with none, and a level the editor does not offer, which the
    /// chip does not show.
    public let level: ChipLevel?
}

/// The level of a skill on its chip: the level, out of the editor's levels (`EditorChoices.skillLevels`).
public struct ChipLevel: Hashable, Sendable {
    public let value: Int
    public let scale: Int

    public init(value: Int, scale: Int) {
        self.value = value
        self.scale = scale
    }

    /// The level `value`, or nil when the editor does not offer it.
    init?(_ value: Int?) {
        guard let value, EditorChoices.skillLevels.contains(value) else { return nil }
        self.init(value: value, scale: EditorChoices.skillLevels.count)
    }
}

extension EditorSection {
    /// Whether the rows of the section show as chips side by side, each edited in a small sheet: a skill and an
    /// interest, a name and at most a level.
    public var showsAsChips: Bool {
        switch self {
        case .skills, .interests: true
        case .experiences, .education, .languages, .certifications, .profiles: false
        }
    }
}

extension EditorViewModel {

    /// The chips of `section`, in the order of its rows; none for a section whose rows do not show as chips.
    public func chips(in section: EditorSection) -> [EditorChip] {
        switch section {
        case .skills:
            form.skills.map { EditorChip(id: $0.id, name: $0.rowName, level: ChipLevel($0.level)) }
        case .interests:
            form.interests.map { EditorChip(id: $0.id, name: $0.rowName, level: nil) }
        case .experiences, .education, .languages, .certifications, .profiles:
            []
        }
    }

    /// The chip whose sheet is open, while its row is in its section: once the row goes, the sheet closes.
    public var openedChip: EditorEntry? {
        guard let chipShown, form.hasRow(in: chipShown.section, id: chipShown.row) else { return nil }
        return chipShown
    }

    /// Opens the sheet of the chip of `section` with `id`. A row that is not there, or does not show as a chip, opens
    /// none.
    public func openChip(in section: EditorSection, id: RowID) {
        guard section.showsAsChips, form.hasRow(in: section, id: id) else { return }
        chipShown = EditorEntry(section: section, row: id)
    }

    /// Adds a chip at the end of `section`, as `addRow(to:)` adds a row, and opens its sheet, where its name takes the
    /// focus.
    public func addChip(to section: EditorSection) {
        guard section.showsAsChips else { return }
        addRow(to: section)
        if let addedRow { chipShown = EditorEntry(section: section, row: addedRow) }
    }

    /// The person closed the sheet. A chip left blank, with no name and no level, goes: it was added and never filled.
    public func closeChip() {
        guard let shown = openedChip else {
            chipShown = nil
            return
        }
        chipShown = nil
        if addedRow == shown.row { addedRow = nil }
        if form.rowIsBlank(in: shown.section, id: shown.row) {
            removeChip(in: shown.section, id: shown.row)
        }
    }

    /// Asks to remove the chip of `section` with `id`, as `removeRow(in:id:)` does: a blank chip goes at once, any
    /// other waits for `confirmChipRemoval()` or `cancelRemoval()`. A chip that goes counts in `removedChips`.
    public func removeChip(in section: EditorSection, id: RowID) {
        removeRow(in: section, id: id)
        if !form.hasRow(in: section, id: id) { removedChips += 1 }
    }

    /// Removes the chip last asked for, as `confirmRemoval()` does, and counts it in `removedChips`.
    public func confirmChipRemoval() {
        guard let request = pendingRemoval else { return }
        confirmRemoval()
        if !form.hasRow(in: request.section, id: request.row) { removedChips += 1 }
    }

    /// Whether the removal of the chip with `id` waits for the person's answer in its sheet (`inItsSheet`) or in the
    /// form: in the sheet while it is open, so that one question shows, where the person asked.
    public func asksToRemoveChip(_ id: RowID, inItsSheet: Bool) -> Bool {
        guard pendingRemoval?.row == id else { return false }
        return (openedChip?.row == id) == inItsSheet
    }
}
