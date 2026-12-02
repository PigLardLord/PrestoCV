import Foundation
import TradeCVs

/// The `page` command of `trade-cv`: reads the CVs, the invented people, the norm lists and the verdicts, and gives the
/// page for one market. Pure but for the files, which it reads through `reading` and `listing`.
public enum PageCommand {
    public static let usage = """
        usage: trade-cv page --cvs <dir> --people <dir> --market <code> --out <page.html> [--verdicts <dir>] [--norms <list.json>...]
        --cvs and --verdicts hold .json files; --people holds one folder for each trade, named as the trade of its CV,
        and one answers file for each person, named as the person.

        """

    /// What a run gives back: the page and where to write it, or why it stopped.
    public struct Outcome: Sendable, Equatable {
        public let page: String?
        public let outputPath: String?
        public let standardError: String
        public let status: Int32
    }

    /// The largest file the command reads, as for the other commands of the tool.
    public static let maximumFileBytes = 8 * 1024 * 1024

    /// `arguments` are those after the word `page`. `listing` gives the paths of the `.json` files under a folder, at any
    /// depth.
    public static func run(
        _ arguments: [String], reading: (String) throws -> Data, listing: (String) throws -> [String]
    ) -> Outcome {
        guard let options = Options(arguments) else { return Outcome(page: nil, outputPath: nil, standardError: usage, status: 2) }
        do throws(Refusal) {
            var norms: [NormList] = []
            for path in options.norms { norms.append(try read(path, as: NormList.decoded, reading: reading)) }
            var cvs: [TradeCV] = []
            for path in try files(in: options.cvs, listing: listing) { cvs.append(try read(path, as: TradeCV.decoded, reading: reading)) }
            let people = try people(in: options.people, reading: reading, listing: listing)
            var verdicts: [Verdict]?
            if let folder = options.verdicts { verdicts = try self.verdicts(in: folder, reading: reading, listing: listing) }
            let page = TradeCVPage.page(market: options.market, cvs: cvs, people: people, norms: norms, verdicts: verdicts)
            let unplaced = TradeCVPage.unplaced(market: options.market, cvs: cvs, people: people, norms: norms, verdicts: verdicts)
            var notes = ""
            for trade in unplaced.peopleTrades { notes += "warning: \(trade): people with no CV of \(options.market.rawValue), not on the page\n" }
            for trade in unplaced.cvTrades { notes += "warning: \(trade): a CV with no people, not on the page\n" }
            for verdict in unplaced.verdicts { notes += "warning: \(describe(verdict)), matches no line of \(options.market.rawValue), not on the page\n" }
            return Outcome(page: page, outputPath: options.out, standardError: notes, status: 0)
        } catch {
            return Outcome(page: nil, outputPath: nil, standardError: "error: \(error.message)\n", status: 1)
        }
    }

    /// A verdict as the page and the warning name it.
    public static func describe(_ verdict: Verdict) -> String {
        "verdict \(verdict.verdict.rawValue) on \(verdict.cv) \(verdict.market.rawValue) \(verdict.person) \(verdict.line) wording \(verdict.wording): \(verdict.reason)"
    }

    // MARK: - Arguments

    struct Options {
        let cvs: String
        let people: String
        let verdicts: String?
        let market: Market
        let out: String
        let norms: [String]

        /// Nil for an unknown option, an option twice or without a value, a missing one, or a market that is none.
        init?(_ arguments: [String]) {
            var values: [String: [String]] = [:]
            var current: String?
            for argument in arguments {
                if argument.hasPrefix("--") {
                    guard values[argument] == nil else { return nil }
                    values[argument] = []
                    current = argument
                } else {
                    guard let option = current else { return nil }
                    values[option, default: []].append(argument)
                }
            }
            let known: Set = ["--cvs", "--people", "--verdicts", "--market", "--out", "--norms"]
            guard values.keys.allSatisfy(known.contains), values.values.allSatisfy({ !$0.isEmpty }) else { return nil }
            func single(_ name: String) -> String? {
                guard let found = values[name], found.count == 1 else { return nil }
                return found[0]
            }
            guard let cvs = single("--cvs"), let people = single("--people"), let out = single("--out"),
                  let code = single("--market"), let market = Market(rawValue: code) else { return nil }
            guard values["--verdicts"] == nil || single("--verdicts") != nil else { return nil }
            self.cvs = cvs
            self.people = people
            self.out = out
            self.market = market
            self.verdicts = single("--verdicts")
            self.norms = values["--norms"] ?? []
        }
    }

    // MARK: - Files

    struct Refusal: Error {
        let message: String
    }

    private static func files(in folder: String, listing: (String) throws -> [String]) throws(Refusal) -> [String] {
        do {
            return try listing(folder).sorted()
        } catch {
            throw Refusal(message: "\(folder): the folder cannot be read: \(error)")
        }
    }

    private static func people(
        in folder: String, reading: (String) throws -> Data, listing: (String) throws -> [String]
    ) throws(Refusal) -> [Person] {
        var people: [Person] = []
        for path in try files(in: folder, listing: listing) {
            let url = URL(fileURLWithPath: path)
            people.append(Person(
                id: url.deletingPathExtension().lastPathComponent, trade: url.deletingLastPathComponent().lastPathComponent,
                answers: try read(path, as: TradeAnswers.decoded, reading: reading)))
        }
        return people
    }

    private static func verdicts(
        in folder: String, reading: (String) throws -> Data, listing: (String) throws -> [String]
    ) throws(Refusal) -> [Verdict] {
        var verdicts: [Verdict] = []
        for path in try files(in: folder, listing: listing) {
            let data = try bytes(path, reading: reading)
            do {
                verdicts += try JSONDecoder().decode([Verdict].self, from: data)
            } catch {
                throw Refusal(message: "\(path): the verdicts cannot be read: \(error)")
            }
        }
        return verdicts
    }

    private static func read<Value>(
        _ path: String, as decode: (Data) throws(FormError) -> Value, reading: (String) throws -> Data
    ) throws(Refusal) -> Value {
        let data = try bytes(path, reading: reading)
        do throws(FormError) {
            return try decode(data)
        } catch {
            throw Refusal(message: error.path.isEmpty ? "\(path): \(error.reason)" : "\(path): \(error.path): \(error.reason)")
        }
    }

    private static func bytes(_ path: String, reading: (String) throws -> Data) throws(Refusal) -> Data {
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
}
