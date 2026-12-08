import DiagnosticLogging

// MARK: - What the store logs (ADR 0030)

extension LogCategory {
    /// The CV store on disk: what it finds damaged. Names no file and no word of a CV.
    static let store = LogCategory("store")
}

/// Why a stored file is damaged, as a word chosen in code. The reason a file is corrupt is a sentence that can name a value
/// the file held (a skill level, a date), so the log takes only the group it belongs to.
struct CorruptReason: Equatable {
    let reason: String

    init(_ reason: String) { self.reason = reason }

    var token: StaticString {
        switch reason {
        case "no schemaVersion envelope": "noEnvelope"
        case "no draft version envelope": "noDraftEnvelope"
        case "id does not match file name": "idMismatch"
        case "not a CV file": "notACVFile"
        case _ where reason.hasPrefix("draft"): "draft"
        default: "invalid"
        }
    }
}
