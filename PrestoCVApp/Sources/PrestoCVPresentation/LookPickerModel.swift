import Foundation

/// The look picker as the view shows it: one group per part of the look, its items in order, which one is chosen and
/// what each is drawn with (#407). The view lays it out and gives a tap back as the item; it decides nothing.
public struct LookPickerModel: Hashable, Sendable {
    /// The design first, then the colours, then the fonts, as the approved export sheet shows them.
    public let groups: [Group]
    /// The group of the designs, the first: its page of all the designs shows every one (#699).
    public let designs: Group

    /// The items of one part of the look.
    public struct Group: Hashable, Sendable {
        public let part: LookPart
        /// The items the row of the group shows: for the designs, the one in use first, then the app's order, up to
        /// six (`DesignRow`); for the colours and the fonts, every one.
        public let items: [Item]
        /// Every item of the group, in the app's order, a kept one last: the page of all the designs shows them.
        public let all: [Item]
        /// True for the designs while they are being checked: the group says that more can join (#566).
        public let checksMore: Bool

        /// True for the designs, whose row opens a page of all of them: there will be many more designs than a row
        /// shows (#699). The colours and the fonts show every choice in their row.
        public var opensAll: Bool { part == .design }

        /// The CV keeps a choice of this part that the app no longer offers: the view says so with the group.
        public var keepsAnEarlierLook: Bool { all.contains(where: \.isKept) }
        /// The item the PDF is made with and its place in the row: the row of the group opens on it, so it is in sight
        /// without a swipe, and brings it in sight again when it moves, as a kept design does when designs join before
        /// it during their check (#699, #566).
        public var chosen: ChosenCard? {
            items.firstIndex(where: \.isSelected).map { ChosenCard(id: items[$0].id, place: $0) }
        }
    }

    /// The chosen item of a group and its place in the row, counted from 0.
    public struct ChosenCard: Hashable, Sendable {
        public let id: Item.ID
        public let place: Int
    }

    /// One item of a group, and whether it is the one the PDF is made with.
    public struct Item: Hashable, Sendable, Identifiable {
        public let part: LookPart
        public let kind: Kind
        public let isSelected: Bool

        /// What the item is.
        public enum Kind: Hashable, Sendable {
            /// A choice the app offers.
            case offered(LookChoice)
            /// The palette or fonts the design sets a CV in when the CV keeps none, drawn as the PDF sets them.
            case designsOwn(LookChoice.Sample)
            /// The choice the CV keeps from an earlier version of the app, which no longer offers it.
            case kept
        }

        /// The identity of an item within its group.
        public enum ID: Hashable, Sendable {
            case offered(String)
            case designsOwn
            case kept
        }

        public var id: ID {
            switch kind {
            case .offered(let choice): .offered(choice.id)
            case .designsOwn: .designsOwn
            case .kept: .kept
            }
        }

        /// The item is the choice the app no longer offers.
        public var isKept: Bool { kind == .kept }
    }

    /// The picker for `shown`, the look the PDF is made with, with the designs of `row` in the row of the designs. A
    /// part the CV keeps none of has the design's own chosen; a part whose id the app does not offer has one more item,
    /// chosen, as the PDF keeps it: last of all, and first in the row of the designs.
    init(choices: LookChoices, shown: EditorLook, row: DesignRow) {
        let designs = Self.items(.design, choices.designs, shown: shown.design, designsOwn: nil)
        let palettes = Self.items(
            .palette, choices.palettes, shown: shown.palette, designsOwn: choices.ownPaletteSample(of: shown.design)
        )
        let fonts = Self.items(
            .fonts, choices.fontSchemes, shown: shown.fonts, designsOwn: choices.ownFontsSample(of: shown.design)
        )
        self.designs = Group(
            part: .design, items: Self.row(of: designs, row, shown: shown.design, offered: choices.designs),
            all: designs, checksMore: choices.checksMoreDesigns
        )
        groups = [
            self.designs,
            Group(part: .palette, items: palettes, all: palettes, checksMore: false),
            Group(part: .fonts, items: fonts, all: fonts, checksMore: false)
        ]
    }

    /// The designs of `row` among `designs`, in the row's order: the row always shows the design the PDF is made with,
    /// as the kept item when the app does not offer it.
    private static func row(of designs: [Item], _ row: DesignRow, shown: String, offered: [LookChoice]) -> [Item] {
        let ids = row.showing(shown, offered: offered.map(\.id)).ids
        return ids.compactMap { id in
            designs.first { item in
                switch item.kind {
                case .offered(let choice): choice.id == id
                case .kept: id == shown
                case .designsOwn: false
                }
            }
        }
    }

    /// The items of a part: the design's own first when the part has one, the offered choices in the app's order, and
    /// the kept choice last when the shown id is not among them.
    private static func items(
        _ part: LookPart, _ offered: [LookChoice], shown: String?, designsOwn: LookChoice.Sample?
    ) -> [Item] {
        let own = designsOwn.map { [Item(part: part, kind: .designsOwn($0), isSelected: shown == nil)] } ?? []
        let choices = offered.map { Item(part: part, kind: .offered($0), isSelected: $0.id == shown) }
        let kept = shown.flatMap { id in offered.contains { $0.id == id } ? nil : Item(part: part, kind: .kept, isSelected: true) }
        return own + choices + (kept.map { [$0] } ?? [])
    }
}
