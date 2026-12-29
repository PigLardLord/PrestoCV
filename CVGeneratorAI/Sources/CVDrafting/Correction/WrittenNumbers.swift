/// The numbers a language writes in words, for texts that may hold "2" on one side and "due" on the other.
/// "One" is not here: in most of the languages it is also the article.
struct WrittenNumbers: Sendable {
    /// The value of a folded word, compounds included where the language writes them as one word.
    let values: [String: Int]
    /// The word between tens and units ("treinta y cinco"), where the language has one.
    let link: String?

    static func of(_ language: CorrectionLanguage) -> WrittenNumbers {
        switch language {
        case .english: english
        case .italian: italian
        case .german: german
        case .french: french
        case .spanish: spanish
        case .portuguese: portuguese
        }
    }

    /// Reads the number that starts at `start`, with how many words it takes; nil when none starts there.
    func read(_ words: ArraySlice<String>) -> (value: Int, count: Int)? {
        guard let first = words.first, var value = values[first] else { return nil }
        var index = words.startIndex + 1
        var last = value
        while index < words.endIndex {
            var next = index
            if words[next] == link, last >= 20, words.endIndex > next + 1 { next += 1 }
            guard let part = values[words[next]], let joined = Self.join(value, last: last, with: part) else { break }
            value = joined
            last = part
            index = next + 1
        }
        return (value, index - words.startIndex)
    }

    /// "Twenty" and "five" are 25, "two" and "hundred" 200, "quatre" and "vingt" 80; two numbers in a row stay two.
    private static func join(_ value: Int, last: Int, with part: Int) -> Int? {
        if part == 1000, value < 1000 { return value * 1000 }
        if part == 100, value < 10 { return value * 100 }
        if value == 4, part == 20 { return 80 }
        if last >= 1000, part < 1000 { return value + part }
        if last >= 100, last < 1000, part < 100 { return value + part }
        if value % 100 == 60 || value % 100 == 80, last == 60 || last == 20, part < 20 { return value + part }
        if last >= 20, last < 100, last % 10 == 0, part < 10 { return value + part }
        return nil
    }

    private static func table(_ text: String) -> [String: Int] {
        var values: [String: Int] = [:]
        for pair in text.split(separator: " ") {
            let parts = pair.split(separator: ":")
            values[String(parts[0])] = Int(parts[1])
        }
        return values
    }

    private static let english = WrittenNumbers(values: table(
        "two:2 three:3 four:4 five:5 six:6 seven:7 eight:8 nine:9 ten:10 eleven:11 twelve:12 thirteen:13 "
            + "fourteen:14 fifteen:15 sixteen:16 seventeen:17 eighteen:18 nineteen:19 twenty:20 thirty:30 forty:40 "
            + "fifty:50 sixty:60 seventy:70 eighty:80 ninety:90 hundred:100 thousand:1000"), link: nil)

    private static let french = WrittenNumbers(values: table(
        "deux:2 trois:3 quatre:4 cinq:5 six:6 sept:7 huit:8 neuf:9 dix:10 onze:11 douze:12 treize:13 quatorze:14 "
            + "quinze:15 seize:16 vingt:20 vingts:20 trente:30 quarante:40 cinquante:50 soixante:60 septante:70 "
            + "huitante:80 nonante:90 cent:100 cents:100 mille:1000"), link: nil)

    private static let spanish = WrittenNumbers(values: table(
        "dos:2 tres:3 cuatro:4 cinco:5 seis:6 siete:7 ocho:8 nueve:9 diez:10 once:11 doce:12 trece:13 catorce:14 "
            + "quince:15 dieciseis:16 diecisiete:17 dieciocho:18 diecinueve:19 veinte:20 veintiuno:21 veintiun:21 "
            + "veintiuna:21 veintidos:22 veintitres:23 veinticuatro:24 veinticinco:25 veintiseis:26 veintisiete:27 "
            + "veintiocho:28 veintinueve:29 treinta:30 cuarenta:40 cincuenta:50 sesenta:60 setenta:70 ochenta:80 "
            + "noventa:90 cien:100 ciento:100 cientos:100 cientas:100 doscientos:200 doscientas:200 trescientos:300 "
            + "trescientas:300 cuatrocientos:400 cuatrocientas:400 quinientos:500 quinientas:500 seiscientos:600 "
            + "seiscientas:600 setecientos:700 setecientas:700 ochocientos:800 ochocientas:800 novecientos:900 "
            + "novecientas:900 mil:1000"),
        link: "y")

    private static let portuguese = WrittenNumbers(values: table(
        "dois:2 duas:2 tres:3 quatro:4 cinco:5 seis:6 sete:7 oito:8 nove:9 dez:10 onze:11 doze:12 treze:13 "
            + "catorze:14 quatorze:14 quinze:15 dezasseis:16 dezesseis:16 dezassete:17 dezessete:17 dezoito:18 "
            + "dezanove:19 dezenove:19 vinte:20 trinta:30 quarenta:40 cinquenta:50 sessenta:60 setenta:70 oitenta:80 "
            + "noventa:90 cem:100 cento:100 duzentos:200 duzentas:200 trezentos:300 trezentas:300 quatrocentos:400 "
            + "quatrocentas:400 quinhentos:500 quinhentas:500 seiscentos:600 seiscentas:600 setecentos:700 "
            + "setecentas:700 oitocentos:800 oitocentas:800 novecentos:900 novecentas:900 mil:1000"), link: "e")

    /// Italian writes a number as one word: "venticinque", "duecento", "tremila".
    private static let italian: WrittenNumbers = {
        let units = ["", "uno", "due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove"]
        let teens = ["dieci", "undici", "dodici", "tredici", "quattordici", "quindici", "sedici", "diciassette",
                     "diciotto", "diciannove"]
        let tens = ["venti", "trenta", "quaranta", "cinquanta", "sessanta", "settanta", "ottanta", "novanta"]
        var small = units + teens
        for ten in tens {
            for (unit, word) in units.enumerated() {
                small.append((unit == 1 || unit == 8 ? String(ten.dropLast()) : ten) + word)
            }
        }
        var values = compounds(of: small, hundreds: (0...9).map { $0 == 0 ? "" : ($0 == 1 ? "" : units[$0]) + "cento" })
        values["mille"] = 1000
        for number in 2...99 { values[small[number] + "mila"] = number * 1000 }
        values["uno"] = nil
        return WrittenNumbers(values: values, link: nil)
    }()

    /// German writes a number as one word: "fünfundzwanzig", "zweihundert", "dreitausend".
    private static let german: WrittenNumbers = {
        let units = ["", "ein", "zwei", "drei", "vier", "funf", "sechs", "sieben", "acht", "neun"]
        let teens = ["zehn", "elf", "zwolf", "dreizehn", "vierzehn", "funfzehn", "sechzehn",
                     "siebzehn", "achtzehn", "neunzehn"]
        let tens = ["zwanzig", "dreissig", "vierzig", "funfzig", "sechzig", "siebzig", "achtzig", "neunzig"]
        var small = units + teens
        for ten in tens {
            for word in units { small.append(word.isEmpty ? ten : word + "und" + ten) }
        }
        var values = compounds(of: small, hundreds: (0...9).map { $0 == 0 ? "" : units[$0] + "hundert" })
        values["hundert"] = 100
        values["tausend"] = 1000
        for number in 1...99 { values[small[number] + "tausend"] = number * 1000 }
        values["ein"] = nil
        values["fuenf"] = 5
        values["zwoelf"] = 12
        return WrittenNumbers(values: values, link: nil)
    }()

    private static func compounds(of small: [String], hundreds: [String]) -> [String: Int] {
        var values: [String: Int] = [:]
        for (hundred, start) in hundreds.enumerated() {
            for (rest, end) in small.enumerated() where hundred + rest > 0 {
                values[start + end] = hundred * 100 + rest
            }
        }
        return values
    }
}
