import Foundation
import Testing
@testable import PrestoCVImporting

/// The page beside LinkedIn's reader, `README.md`, and what the reader reads (#166): the page lists every file, column and
/// field the reader reads, and the reader reads no column the page does not name. The tests read the page from their
/// bundle.
@Suite("The columns of LinkedIn's archive that the page documents")
struct LinkedInColumnsTests {

    /// A column as the page lists it: its header, its field, and whether its file needs it.
    struct DocumentedColumn: Hashable {
        let header: String
        let field: String
        let isRequired: Bool
    }

    /// The columns of each file the page documents: a `## File.csv` heading, then a table whose rows read
    /// `| Header | `field` | What it fills, "Required." when the file needs it |`.
    static func documentedColumns() throws -> [String: [DocumentedColumn]] {
        let url = try #require(Bundle.module.url(forResource: "README", withExtension: "md"))
        var files: [String: [DocumentedColumn]] = [:]
        var file: String?
        for line in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") {
            if line.hasPrefix("## ") {
                file = String(line.dropFirst(3))
                continue
            }
            let cells = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            guard let file, line.hasPrefix("|"), cells.count == 3, cells[1].hasPrefix("`") else { continue }
            let column = DocumentedColumn(
                header: cells[0], field: cells[1].trimmingCharacters(in: ["`"]), isRequired: cells[2].contains("Required.")
            )
            files[file, default: []].append(column)
        }
        return files
    }

    @Test("The page lists each file the reader reads, with its columns, their fields and the columns it needs")
    func pageListsTheTable() throws {
        let documented = try Self.documentedColumns()
        let table = Dictionary(uniqueKeysWithValues: LinkedInColumns.files.map { file in
            (file.name, Set(file.columns.map { header, field in
                DocumentedColumn(header: header, field: field.rawValue, isRequired: file.required.contains(field))
            }))
        })

        #expect(documented.mapValues(Set.init) == table)
        #expect(documented.values.allSatisfy { Set($0.map(\.header)).count == $0.count })
    }

    @Test("The reader reads every column the page names, ignoring case and spaces, and never one the page does not name", arguments: LinkedInColumns.files.map(\.name))
    func readerReadsTheDocumentedColumns(file: String) throws {
        let documented = try #require(try Self.documentedColumns()[file])
        // The other columns are those of LinkedIn's other files, and words a column could hold
        let others = ["Connected On", "Email Address", "Company", "Position", "URL", "Remarks", "Began", "Address", "Birth Date"]
        // A link must be a web address, and LinkedIn's dates are years or months and years
        let values = ["start": "2019", "end": "2020", "link": "https://example.invalid/c"]
        let header = documented.map { $0.header.uppercased().split(separator: " ").joined() } + others
        let row = documented.map { values[$0.field] ?? "Cell \($0.header)" } + others.map { "Never \($0)" }
        let csv = [header, row].map { $0.joined(separator: ",") + "\n" }.joined()

        let result = try LinkedInImportTests.read([file: csv])

        #expect(result.document.text.split(separator: "\n").map(String.init) == Array(row.prefix(documented.count)))
        // A column that fills no field is shown as text not imported, such as a license number
        #expect(result.unplaced.map(\.text) == zip(documented, row).filter { $0.0.field == "licenseNumber" }.map(\.1))
        let cv = result.cv
        let filled = [cv.person.name != nil, !cv.experience.isEmpty, !cv.education.isEmpty, !cv.skills.isEmpty, !cv.languages.isEmpty, !cv.certifications.isEmpty]
        #expect(filled.filter { $0 }.count == 1)
        #expect(cv.experience.count + cv.education.count + cv.skills.count + cv.languages.count + cv.certifications.count <= 1)
        #expect(result.ungrounded.isEmpty)
    }
}
