#if os(iOS)
import UIKit

/// A CV the store holds before a screen is shown, written as the store's own file. The people and the places are
/// invented.
@MainActor
struct SeededCV {
    let id: String
    var title: String
    var name = "Dario Venn"
    var email = "dario.venn@example.com"
    var phone = "+49 30 3456789"
    var role = ""
    var summary = ""
    /// Nil for a CV that keeps none, as one started blank.
    var language: String? = "en"
    /// The day of January 2026 it was last saved: the latest one leads the list.
    var savedOn = 2
    var look: [String: String] = ["design": "modern", "palette": "ocean", "fonts": "serif"]
    /// The rows of each section as JSON arrays, as the file writes them; the sections left out are empty.
    var sections: [String: String] = [:]

    static let foreman = SeededCV(id: "6B1F6C1E-1B8C-4C1B-9D55-1F3B2C8B7A01", title: "Site Foreman")
    static let surveyor = SeededCV(
        id: "7C2A7D2F-2C9D-4D2C-8E66-2A4C3D9C8B02", title: "Land Surveyor", name: "Orla Penhaligon",
        email: "orla@example.com", savedOn: 1)

    static func foreman(holding sections: [String: String]) -> SeededCV {
        var cv = foreman
        cv.sections = sections
        return cv
    }

    /// The launch arguments that put `cvs`, and the files `others` by name, into the store before it opens.
    static func arguments(_ cvs: [SeededCV], others: [String: String] = [:]) throws -> [String] {
        var files = others
        for cv in cvs { files[cv.fileName] = try cv.file() }
        let map = try JSONSerialization.data(withJSONObject: files, options: .sortedKeys)
        return ["-PrestoCVNextSeed", map.base64EncodedString()]
    }

    /// The name of its file in the store.
    var fileName: String { "\(id).cv.json" }

    /// Its file, as the store writes it.
    func file() throws -> String {
        var cv: [String: Any] = [
            "schemaVersion": 1, "id": id, "revision": 1, "createdAt": "2026-01-01T00:00:00Z",
            "updatedAt": "2026-01-0\(savedOn)T00:00:00Z", "title": title, "design": look,
        ]
        if let language { cv["language"] = language }
        var personal = ["fullName": name, "professionalTitle": role, "location": "", "summary": summary]
        if !email.isEmpty { personal["email"] = email }
        if !phone.isEmpty { personal["phone"] = phone }
        cv["personal"] = personal
        let all = ["experiences", "education", "skills", "languages", "certifications", "profiles", "interests"]
        for section in all {
            cv[section] = try JSONSerialization.jsonObject(with: Data((sections[section] ?? "[]").utf8))
        }
        return String(decoding: try JSONSerialization.data(withJSONObject: cv, options: .sortedKeys), as: UTF8.self)
    }
}
#endif
