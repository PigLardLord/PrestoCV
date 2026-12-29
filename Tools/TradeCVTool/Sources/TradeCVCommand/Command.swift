/// A command line `trade-cv` understands, or nil for any other: an unknown command or option, an option given twice or
/// without a value (a word that starts with `--` is an option name, never a value), an empty seed, or an argument left
/// over.
enum Command: Equatable {
    case check(cv: String, norms: [String])
    case fill(cv: String, answers: String, seed: String, norms: [String])
    /// Checks a file of the phrase bank.
    case bank(file: String)
    /// Lists the lines of the phrase bank a person is offered.
    case offer(bank: String, answers: String, seed: String)

    init?(_ arguments: [String]) {
        guard arguments.count >= 2, !arguments[1].hasPrefix("--"),
              let options = Self.options(arguments.dropFirst(2)) else { return nil }
        let cv = arguments[1]
        switch arguments[0] {
        case "check":
            guard options.keys.allSatisfy({ $0 == "--norms" }) else { return nil }
            self = .check(cv: cv, norms: options["--norms"] ?? [])
        case "fill":
            guard options.keys.allSatisfy({ ["--answers", "--seed", "--norms"].contains($0) }),
                  let answers = options["--answers"], answers.count == 1,
                  let seed = options["--seed"], seed.count == 1, !seed[0].isEmpty else { return nil }
            self = .fill(cv: cv, answers: answers[0], seed: seed[0], norms: options["--norms"] ?? [])
        case "bank":
            guard options.isEmpty else { return nil }
            self = .bank(file: cv)
        case "offer":
            guard options.keys.allSatisfy({ ["--answers", "--seed"].contains($0) }),
                  let answers = options["--answers"], answers.count == 1,
                  let seed = options["--seed"], seed.count == 1, !seed[0].isEmpty else { return nil }
            self = .offer(bank: cv, answers: answers[0], seed: seed[0])
        default:
            return nil
        }
    }

    /// Each option with the values after it, or nil when a value comes before any option, an option has no value or an
    /// option is given twice.
    static func options(_ arguments: ArraySlice<String>) -> [String: [String]]? {
        var options: [String: [String]] = [:]
        var current: String?
        for argument in arguments {
            if argument.hasPrefix("--") {
                guard options[argument] == nil else { return nil }
                options[argument] = []
                current = argument
            } else {
                guard let option = current else { return nil }
                options[option, default: []].append(argument)
            }
        }
        guard options.values.allSatisfy({ !$0.isEmpty }) else { return nil }
        return options
    }
}
