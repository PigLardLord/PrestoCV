import Foundation
import TradeCVs

/// What a run of the command prints and the status it ends with.
public struct Outcome: Sendable, Equatable {
    public let standardOutput: String
    public let standardError: String
    /// 0 when the CV passes or is filled, 1 when it is refused or a file cannot be read, 2 when the arguments are wrong.
    public let status: Int32

    public init(standardOutput: String, standardError: String, status: Int32) {
        self.standardOutput = standardOutput
        self.standardError = standardError
        self.status = status
    }
}

/// The commands of `trade-cv`. Pure but for the files, which it reads through `reading`.
public enum TradeCVCommand {
    public static let usage = """
        usage: trade-cv check <cv.json> [--norms <list.json>...]
               trade-cv fill <cv.json> --answers <answers.json> --seed <id>

        """

    /// Runs one command: `check` prints a line per fault and the counts, `fill` prints the person's CV as JSON.
    public static func run(_ arguments: [String], reading: (String) throws -> Data) -> Outcome {
        guard let command = Command(arguments) else {
            return Outcome(standardOutput: "", standardError: usage, status: 2)
        }
        do throws(Refusal) {
            switch command {
            case .check(let cvPath, let normPaths):
                let cv = try read(cvPath, as: TradeCV.decoded, reading: reading)
                var lists: [NormList] = []
                for path in normPaths {
                    lists.append(try read(path, as: NormList.decoded, reading: reading))
                }
                return report(faults(of: cv, norms: lists))
            case .fill(let cvPath, let answersPath, let seed):
                let cv = try read(cvPath, as: TradeCV.decoded, reading: reading)
                let answers = try read(answersPath, as: TradeAnswers.decoded, reading: reading)
                return Outcome(standardOutput: try json(fill(cv, answers: answers, seed: seed)), standardError: "", status: 0)
            }
        } catch {
            return Outcome(standardOutput: "", standardError: "error: \(error.message)\n", status: 1)
        }
    }

    /// One line per fault, `error` or `warning`, its place, its kind and why; then the counts. Any error refuses the CV.
    static func report(_ faults: [Fault]) -> Outcome {
        let lines = faults.map { "\($0.isWarning ? "warning" : "error") \($0.place) \($0.kind.rawValue): \($0.reason)\n" }
        let warnings = faults.count { $0.isWarning }
        let errors = faults.count - warnings
        return Outcome(
            standardOutput: lines.joined() + "errors \(errors), warnings \(warnings)\n", standardError: "",
            status: errors > 0 ? 1 : 0)
    }

    /// Reads a file and its form, or the refusal that names the file and, for a form, the field.
    static func read<Value>(
        _ path: String, as decode: (Data) throws(FormError) -> Value, reading: (String) throws -> Data
    ) throws(Refusal) -> Value {
        let data: Data
        do {
            data = try reading(path)
        } catch {
            throw Refusal(message: "\(path): the file cannot be read: \(error)")
        }
        do throws(FormError) {
            return try decode(data)
        } catch {
            throw Refusal(message: error.path.isEmpty ? "\(path): \(error.reason)" : "\(path): \(error.path): \(error.reason)")
        }
    }

    /// The filled CV as JSON, keys sorted and one per line, so that two runs compare line by line.
    static func json(_ filled: FilledCV) throws(Refusal) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        do {
            return String(decoding: try encoder.encode(filled), as: UTF8.self) + "\n"
        } catch {
            throw Refusal(message: "the filled CV cannot be written as JSON: \(error)")
        }
    }
}

/// Why a command stopped: a file it could not read, or a form it refused.
struct Refusal: Error {
    let message: String
}
