/// The cheapest way to line up the person's words with the correction's, in their order.
struct Alignment {
    enum Match { case same, near }

    struct Step {
        let before: ArraySlice<CorrectionText.Piece>
        let after: ArraySlice<CorrectionText.Piece>
        let isMatch: Bool
    }

    let steps: [Step]

    init(_ before: [CorrectionText.Piece], _ after: [CorrectionText.Piece],
         match: ([CorrectionText.Piece], [CorrectionText.Piece]) -> Match?) {
        // How many words each kind of step takes on each side: one for one, one for two, two for one, a word lost or
        // added.
        let shapes = [(1, 1), (1, 2), (2, 1), (1, 0), (0, 1)]
        var cost = Array(repeating: Array(repeating: Int.max, count: after.count + 1), count: before.count + 1)
        var from = Array(repeating: Array(repeating: (0, 0, false), count: after.count + 1), count: before.count + 1)
        cost[0][0] = 0
        for row in 0...before.count {
            for column in 0...after.count where cost[row][column] < .max {
                for (down, right) in shapes where row + down <= before.count && column + right <= after.count {
                    var price = 10
                    var isMatch = false
                    if down > 0, right > 0 {
                        let found = match(Array(before[row..<row + down]), Array(after[column..<column + right]))
                        guard let found else { continue }
                        price = found == .same ? 0 : 3
                        isMatch = true
                    }
                    let total = cost[row][column] + price
                    guard total < cost[row + down][column + right] else { continue }
                    cost[row + down][column + right] = total
                    from[row + down][column + right] = (down, right, isMatch)
                }
            }
        }
        var steps: [Step] = []
        var row = before.count
        var column = after.count
        while row + column > 0 {
            let (down, right, isMatch) = from[row][column]
            let words = (before: before[row - down..<row], after: after[column - right..<column])
            steps.append(Step(before: words.before, after: words.after, isMatch: isMatch))
            row -= down
            column -= right
        }
        self.steps = steps.reversed()
    }
}
