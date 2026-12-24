/// The designs the row of the export sheet shows (#699): the design the PDF is made with first, then the others in the
/// app's order, up to `capacity`; the page of all the designs shows every one. The row keeps its order while the sheet
/// is open, so that no card moves under the person's finger: a design that joins during the check (#566) takes a free
/// place at the end, a pick in the row moves nothing (a kept design left behind gives its place to the next design), and
/// a design chosen among all of them that the row does not show starts the row again, first.
struct DesignRow: Hashable, Sendable {
    /// How many designs the row shows, as the approved export sheet does
    static let capacity = 6

    /// The ids of the designs in the row, in its order. The first may be a design the app does not offer: one the CV
    /// keeps from an earlier version, or one whose check has not ended.
    let ids: [String]

    /// The row that starts with `first`, then the `offered` designs in their order.
    init(first: String, offered: [String]) {
        ids = Array(([first] + offered.filter { $0 != first }).prefix(Self.capacity))
    }

    private init(ids: [String]) {
        self.ids = ids
    }

    /// The row once the app offers `offered`: the designs it holds keep their places, and those that joined fill its
    /// free places at the end, in the app's order. A design no longer offered leaves the row, except its first, which
    /// may be the design the PDF is made with.
    func following(_ offered: [String]) -> DesignRow {
        let kept = ids.enumerated().filter { $0.offset == 0 || offered.contains($0.element) }.map(\.element)
        let joined = offered.filter { !kept.contains($0) }
        return DesignRow(ids: Array((kept + joined).prefix(Self.capacity)))
    }

    /// The row that shows `design`: this one when it holds it, else a new row that starts with it. A design of the row
    /// that is neither `design` nor offered (a kept one, or one still being checked, that the person left) has no card:
    /// the first offered design the row does not hold takes its place, so that no other card moves. When the row
    /// already holds every offered design, it leaves the row.
    func showing(_ design: String, offered: [String]) -> DesignRow {
        guard ids.contains(design) else { return DesignRow(first: design, offered: offered) }
        var free = offered.filter { !ids.contains($0) }[...]
        var shown: [String] = []
        for id in ids {
            if id == design || offered.contains(id) {
                shown.append(id)
            } else if let next = free.popFirst() {
                shown.append(next)
            }
        }
        return DesignRow(ids: shown)
    }
}
