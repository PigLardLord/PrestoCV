/// The files of LinkedIn's data archive that the import reads, and the columns of each it reads (#166): the one list
/// the reader reads through, which `README.md` beside it documents. A header names its column ignoring case and spaces;
/// a column the list does not name is never read.
enum LinkedInColumns {
    /// What a column fills. The page names each field by its raw value.
    enum Field: String, CaseIterable {
        case firstName, lastName, headline, summary, employer, role, school, degree, location, details, start, end
    }

    struct File {
        let name: String
        let columns: [String: Field]
        /// Without one of these columns, no row of the file can be placed.
        let required: Set<Field>
    }

    static let positions = File(name: "Positions.csv", columns: [
        "Company Name": .employer, "Title": .role, "Location": .location, "Description": .details,
        "Started On": .start, "Finished On": .end,
    ], required: [.employer, .role])

    static let profile = File(name: "Profile.csv", columns: [
        "First Name": .firstName, "Last Name": .lastName, "Headline": .headline, "Summary": .summary,
        "Geo Location": .location,
    ], required: [])

    static let education = File(name: "Education.csv", columns: [
        "School Name": .school, "Degree Name": .degree, "Notes": .details, "Start Date": .start, "End Date": .end,
    ], required: [.school])

    /// Every file the import reads, in the order of the canonical text.
    static let files = [profile, positions, education]

    /// The field of each column of a header row; none for a column the file does not name, or one a column before it
    /// names already.
    static func fields(of header: [String], in file: File) -> [Field?] {
        var named: Set<Field> = []
        return header.map { name in
            let field = file.columns.first { key($0.key) == key(name) }?.value
            guard let field, named.insert(field).inserted else { return nil }
            return field
        }
    }

    private static func key(_ header: String) -> String { header.lowercased().filter { !$0.isWhitespace } }
}
