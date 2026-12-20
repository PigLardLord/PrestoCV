import Foundation
import TradeCVsBundled

/// The forms the owner has read and approved, as `Forms/approved.json` lists them: for each, its market, its trade, the
/// SHA-256 of the file, the day of the owner's yes and where it was given.
struct ApprovedList: Decodable, Equatable {
    struct Entry: Decodable, Equatable {
        let market: String
        let trade: String
        let sha256: String
        /// The day of the owner's yes, `yyyy-mm-dd`.
        let date: String
        /// Where the yes was given: the pull request, issue or message that holds it.
        let givenAt: String

        var file: String { market + "/" + trade + ".json" }
    }

    let approved: [Entry]

    static func decoded(from data: Data) throws -> ApprovedList {
        try JSONDecoder().decode(ApprovedList.self, from: data)
    }
}

/// What is wrong between the bundled forms and the approved list.
enum ApprovalProblem: Equatable, CustomStringConvertible {
    /// A form no entry approves.
    case notApproved(file: String)
    /// A form whose bytes are not the ones approved.
    case changedSinceApproval(file: String, approved: String, found: String)
    /// An entry with no form.
    case noForm(file: String)
    /// A file approved twice.
    case twice(file: String)
    /// An entry with a field that is blank or not of its shape.
    case incomplete(file: String, field: String)

    var description: String {
        switch self {
        case .notApproved(let file): "\(file) is not on the approved list"
        case .changedSinceApproval(let file, let approved, let found): "\(file) is not the form approved (\(approved)): its SHA-256 is \(found)"
        case .noForm(let file): "the approved list has an entry for \(file), which is not bundled"
        case .twice(let file): "\(file) is on the approved list twice"
        case .incomplete(let file, let field): "the entry of \(file) has no usable \(field)"
        }
    }
}

enum ApprovedCheck {
    /// The problems of `forms` against `list`: a form with no entry or another hash, and an entry with no form.
    static func problems(forms: [RawForm], list: ApprovedList) -> [ApprovalProblem] {
        var problems: [ApprovalProblem] = []
        let entries = Dictionary(grouping: list.approved, by: \.file)
        for (file, same) in entries.sorted(by: { $0.key < $1.key }) where same.count > 1 {
            problems.append(.twice(file: file))
        }
        for entry in list.approved {
            problems += incomplete(entry)
        }
        for form in forms.sorted(by: { $0.file < $1.file }) {
            guard let entry = entries[form.file]?.first else {
                problems.append(.notApproved(file: form.file))
                continue
            }
            let found = SHA256.hex(form.data)
            if found != entry.sha256 {
                problems.append(.changedSinceApproval(file: form.file, approved: entry.sha256, found: found))
            }
        }
        let files = Set(forms.map(\.file))
        for file in entries.keys.sorted() where !files.contains(file) {
            problems.append(.noForm(file: file))
        }
        return problems
    }

    private static func incomplete(_ entry: ApprovedList.Entry) -> [ApprovalProblem] {
        var fields: [String] = []
        if entry.sha256.count != 64 || !entry.sha256.allSatisfy({ "0123456789abcdef".contains($0) }) { fields.append("sha256") }
        if !isDay(entry.date) { fields.append("date") }
        if entry.givenAt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { fields.append("givenAt") }
        return fields.map { .incomplete(file: entry.file, field: $0) }
    }

    /// A real day written `yyyy-mm-dd`.
    private static func isDay(_ text: String) -> Bool {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        let parsed = calendar.date(from: DateComponents(year: year, month: month, day: day))
        return parsed.map { calendar.dateComponents([.year, .month, .day], from: $0) == DateComponents(year: year, month: month, day: day) } ?? false
    }
}
