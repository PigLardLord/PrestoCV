import Foundation
import PrestoCVApplication

extension TimeSource {
    /// The time now, to the whole second: a stored time is written with that precision (ISO 8601), so a fraction would
    /// not read back.
    func wholeSecond() -> Date { Date(timeIntervalSince1970: now().timeIntervalSince1970.rounded(.down)) }
}
