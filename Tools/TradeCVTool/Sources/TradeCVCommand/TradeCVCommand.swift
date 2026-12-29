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
               trade-cv fill <cv.json> --answers <answers.json> --seed <id> [--norms <list.json>...]
               trade-cv bank <file.json>
               trade-cv offer <file.json> --answers <answers.json> --seed <id>
               trade-cv generate --inputs <inputs.json> --config <config.json> --ledger <ledger.jsonl>
                 --cap-usd <amount> --out <dir> [--secrets <secrets.json>] [--new-ledger] [--replace]
               trade-cv page --cvs <dir> --people <dir> --market <code> --out <page.html> [--verdicts <dir>] [--norms <list.json>...]
        fill checks the CV first and refuses it when the check finds an error.
        bank reads a file of the phrase bank as the app does, and prints its counts or the field it refuses.
        offer prints the lines of the bank the person is offered to choose from, a gap as {its token}, taking every
        gap of the file as one the app knows.
        generate asks the config's model for the trade's whole CV in at most 3 calls, and makes no call whose worst
        case would take the ledger's sum over the cap. The key comes from a secrets bundle kept outside the
        repository: --secrets, or the file TRADE_CV_SECRETS names. --ledger names a ledger that exists;
        --new-ledger makes a new empty one and refuses a file that exists. A CV that passes is never written over
        a CV already in --out, which may hold corrections: the run refuses before its first call, unless --replace.
        A word that starts with -- is an option name, never a value. The seed is not empty.

        """

    /// The largest file the command reads: a form is a few kilobytes, so a bigger file is not one.
    public static let maximumFileBytes = 8 * 1024 * 1024

    /// Runs one command: `check` prints a line per fault and the counts, `fill` checks the CV the same way and, when the
    /// check finds no error, prints the person's CV as JSON with gaps dropped: a line that lacks an answer is left out.
    public static func run(_ arguments: [String], reading: (String) throws -> Data) -> Outcome {
        guard let command = Command(arguments) else {
            return Outcome(standardOutput: "", standardError: usage, status: 2)
        }
        do throws(Refusal) {
            switch command {
            case .check(let cvPath, let normPaths):
                let cv = try read(cvPath, as: TradeCV.decoded, reading: reading)
                return report(faults(of: cv, norms: try lists(at: normPaths, reading: reading)))
            case .fill(let cvPath, let answersPath, let seed, let normPaths):
                let cv = try read(cvPath, as: TradeCV.decoded, reading: reading)
                let found = faults(of: cv, norms: try lists(at: normPaths, reading: reading))
                guard !found.contains(where: { !$0.isWarning }) else {
                    let refused = report(found)
                    return Outcome(standardOutput: "", standardError: refused.standardOutput, status: 1)
                }
                let answers = try read(answersPath, as: TradeAnswers.decoded, reading: reading)
                let filled = fill(cv, answers: answers, seed: seed, gaps: .dropped)
                return Outcome(standardOutput: try json(filled), standardError: "", status: 0)
            case .bank(let path):
                let file = try read(path, as: PhraseBankFile.decoded, reading: reading)
                return Outcome(standardOutput: counts(of: file), standardError: "", status: 0)
            case .offer(let bankPath, let answersPath, let seed):
                let file = try read(bankPath, as: PhraseBankFile.decoded, reading: reading)
                let answers = try read(answersPath, as: TradeAnswers.decoded, reading: reading)
                let gaps = file.trades.reduce(into: Set<String>()) { $0.formUnion($1.gaps) }
                guard let offer = [file].offer(to: answers, seed: seed, knowing: gaps) else {
                    throw Refusal(message: "\(bankPath): no trade \(answers.trade)")
                }
                return Outcome(standardOutput: list(of: offer), standardError: "", status: 0)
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

    /// A line per trade: how many lines it offers in each section to a person who holds every qualification it
    /// lists, and the tokens of their gaps, which the app must know.
    static func counts(of file: PhraseBankFile) -> String {
        let trades = file.trades.map { trade in
            let lines = trade.lines(holding: Set(trade.qualifications), knowing: trade.gaps)
            let sections = BankLine.Section.allCases.map { section in
                "\(section.rawValue) \(lines.count { $0.section == section })"
            }
            let gaps = trade.gaps.sorted().joined(separator: ", ")
            return "\(trade.id): \(sections.joined(separator: ", ")); gaps: \(gaps)\n"
        }
        return trades.joined() + "\(file.market.rawValue) \(file.part.rawValue): \(trades.count) trades\n"
    }

    /// The trade offered, the qualification missing if any, then the lines by section, each to be ticked.
    static func list(of offer: BankOffer) -> String {
        let missing = offer.missing.map { ", without \($0)" } ?? ""
        let sections = BankLine.Section.allCases.map { section in
            let lines = offer.lines.filter { $0.line.section == section }.map { offered in
                "[ ] " + offered.filled.pieces.map(shown).joined() + "\n"
            }
            return "\n\(section.rawValue) (\(lines.count))\n" + lines.joined()
        }
        return "\(offer.trade.id)\(missing)\n" + sections.joined()
    }

    /// A piece as the list shows it: as it prints, and a gap as its token between braces.
    private static func shown(_ piece: FilledLine.Piece) -> String {
        if case .gap(let slot) = piece { "{\(slot.token)}" } else { piece.text }
    }

    static func lists(at paths: [String], reading: (String) throws -> Data) throws(Refusal) -> [NormList] {
        var lists: [NormList] = []
        for path in paths {
            lists.append(try read(path, as: NormList.decoded, reading: reading))
        }
        return lists
    }

    /// Reads a file and its form, or the refusal that names the file and, for a form, the field.
    static func read<Value>(
        _ path: String, as decode: (Data) throws(FormError) -> Value, reading: (String) throws -> Data
    ) throws(Refusal) -> Value {
        let data = try bytes(path, reading: reading)
        do throws(FormError) {
            return try decode(data)
        } catch {
            throw Refusal(message: error.path.isEmpty ? "\(path): \(error.reason)" : "\(path): \(error.path): \(error.reason)")
        }
    }

    /// The bytes of a file, or the refusal that names it: it cannot be read, or it is larger than any form.
    static func bytes(_ path: String, reading: (String) throws -> Data) throws(Refusal) -> Data {
        let data: Data
        do {
            data = try reading(path)
        } catch {
            throw Refusal(message: "\(path): the file cannot be read: \(error)")
        }
        guard data.count <= maximumFileBytes else {
            throw Refusal(message: "\(path): the file is larger than \(maximumFileBytes / (1024 * 1024)) MiB")
        }
        return data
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
