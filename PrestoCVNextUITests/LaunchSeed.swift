import XCTest

/// The launch arguments that put the given CVs in the new app's store as the files the app writes: `-PrestoCVNextSeed`
/// takes a JSON map from file name to content, in base 64, and the store reads a file only under the name it gives the CV
/// in it, its identifier and ".cv.json". The launch names the store itself, an empty one of its own, together with the
/// bundled designs accepted without their renders, so that the check of the UI tests ties both to that launch.
enum LaunchSeed {
    static func arguments(_ cvs: [SeedCV]) throws -> [String] {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        var files: [String: String] = [:]
        for cv in cvs {
            files[cv.id.uuidString + ".cv.json"] = String(decoding: try encoder.encode(cv), as: UTF8.self)
        }
        return ["-PrestoCVNextSeed", try JSONEncoder().encode(files).base64EncodedString()]
    }
}

/// A CV in the file format of schema 1 (`CVFileV1` in PrestoCVPersistence), which the app reads as the files of 1.1 and
/// 1.1.1 and writes as schema 2 at the next save (ADR 0045), each value in the form the app writes it:
/// the app opens a file only when every value already is in that form, and counts any other file as one it could not
/// open. A value the file leaves out is a key it does not write.
struct SeedCV: Encodable {
    let schemaVersion = 1
    let id = UUID()
    let revision = 1
    let createdAt: Date
    let updatedAt: Date
    let title: String
    /// The language the CV is written in, as a BCP 47 tag in canonical case ("de", "pt-BR")
    let language: String
    let personal: Personal
    let experiences: [Experience]
    let education: [Education]
    let skills: [Skill]
    let languages: [Language]
    let certifications: [Certification]
    let profiles: [Profile]
    let interests: [String]

    /// - Parameter saved: When the CV was made and last saved.
    init(
        title: String, saved: Date, language: String, personal: Personal, experiences: [Experience],
        education: [Education], skills: [Skill], languages: [Language], certifications: [Certification],
        profiles: [Profile], interests: [String]
    ) {
        self.title = title
        createdAt = saved
        updatedAt = saved
        self.language = language
        self.personal = personal
        self.experiences = experiences
        self.education = education
        self.skills = skills
        self.languages = languages
        self.certifications = certifications
        self.profiles = profiles
        self.interests = interests
    }

    // MARK: Parts

    /// The person. Their phone number can reach nobody: it comes from a range a regulator keeps for films and books,
    /// or it is all zeros where a country keeps none.
    struct Personal: Encodable {
        let fullName: String
        let professionalTitle: String
        let email: String
        let phone: String
        let location: String
        /// A web address in the form the app writes it, "https://example.com/..."
        let website: String
        let summary: String
    }

    /// A year: the CVs give no months.
    struct Year: Encodable {
        let year: Int
    }

    /// When a job or a study took place.
    enum Period {
        /// From a year until now
        case since(Int)
        /// From one year to another
        case from(Int, to: Int)

        var start: Year {
            switch self {
            case .since(let year), .from(let year, _): Year(year: year)
            }
        }

        var end: Year? {
            switch self {
            case .since: nil
            case .from(_, let year): Year(year: year)
            }
        }

        var isCurrent: Bool {
            switch self {
            case .since: true
            case .from: false
            }
        }
    }

    struct Experience: Encodable {
        let role: String
        let company: String
        let location: String
        let description: String
        let start: Year
        let end: Year?
        let current: Bool

        init(role: String, company: String, location: String, period: Period, description: String) {
            self.role = role
            self.company = company
            self.location = location
            self.description = description
            start = period.start
            end = period.end
            current = period.isCurrent
        }
    }

    struct Education: Encodable {
        let degree: String
        let school: String
        let description: String
        let start: Year
        let end: Year?
        let current: Bool

        init(degree: String, school: String, period: Period, description: String) {
            self.degree = degree
            self.school = school
            self.description = description
            start = period.start
            end = period.end
            current = period.isCurrent
        }
    }

    /// A skill and its level, from 1 to 5.
    struct Skill: Encodable {
        let name: String
        let level: Int
    }

    struct Language: Encodable {
        let language: String
        let proficiency: Proficiency
    }

    /// The levels the CVs give, as the file writes them: a level of the Common European Framework, or native.
    enum Proficiency: String, Encodable {
        case native, c1, b2, b1, a2
    }

    struct Certification: Encodable {
        let name: String
        let issuer: String
        let description: String
        let issued: Year
        /// A web address in the form the app writes it, "https://example.com/..."
        let link: String
    }

    struct Profile: Encodable {
        let platform: String
        /// A web address in the form the app writes it, "https://example.com/..."
        let link: String
    }
}
