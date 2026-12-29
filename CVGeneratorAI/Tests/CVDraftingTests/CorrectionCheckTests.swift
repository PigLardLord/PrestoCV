@testable import CVDrafting
import Testing

/// What the check of a correction lets through and what it stops, on invented texts (ADR 0047).
@Suite("The check of a correction")
struct CorrectionCheckTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let language: CorrectionLanguage
        let written: String
        let corrected: String
        var refusal: CorrectionCheck.Refusal?

        init(_ language: CorrectionLanguage, _ written: String, _ corrected: String,
             _ refusal: CorrectionCheck.Refusal? = nil) {
            self.language = language
            self.written = written
            self.corrected = corrected
            self.refusal = refusal
        }

        var testDescription: String { "\(language.rawValue): \(corrected)" }
    }

    private func check(_ sample: Case) {
        let found = CorrectionCheck(language: sample.language).refusal(of: sample.corrected, for: sample.written)
        #expect(found == sample.refusal, "\(sample.written) -> \(sample.corrected): \(String(describing: found))")
    }

    @Test("A correction of spelling, grammar and punctuation is let through", arguments: [
        Case(.italian, "o lavorato in una pasticeria e i ciocolatini non li so fare",
             "Ho lavorato in una pasticceria e i cioccolatini non li so fare."),
        Case(.italian, "lanno scorso ce sempre stato da fare, parlo un pò di arabo",
             "L'anno scorso c'è sempre stato da fare, parlo un po' di arabo."),
        Case(.english, "i has abit of experiance and i dont drive", "I have a bit of experience and I do not drive."),
        Case(.english, "i drived a lorry with out any accident", "I drove a lorry without any accident."),
        Case(.english, "i have work in two shops", "I have worked in two shops."),
        Case(.german, "ich kan ein bischen englisch und benutze SAP nur für bestelungen",
             "Ich kann ein bisschen Englisch und benutze SAP nur für Bestellungen."),
        Case(.french, "jai pas le permis et je répond au téléphone",
             "Je n'ai pas le permis et je réponds au téléphone."),
        Case(.spanish, "e servido mesas y solo se lo basico de cocina",
             "He servido mesas y solo sé lo básico de cocina."),
        Case(.portuguese, "trabalho a 7 anos numa padaria, bolos não faço",
             "Trabalho há 7 anos numa padaria, bolos não faço."),
    ])
    func letsThrough(sample: Case) { check(sample) }

    @Test("A number is the same in digits and in words", arguments: [
        Case(.italian, "o seguito 2 cantieri", "Ho seguito due cantieri."),
        Case(.italian, "sono dicianove bambini", "Sono diciannove bambini."),
        Case(.english, "i trained twenty five people", "I trained 25 people."),
        Case(.english, "a team of one hundred people", "A team of one hundred people."),
        Case(.german, "fünfundzwanzig kunden", "25 Kunden."),
        Case(.french, "quatre vingt dix commandes", "90 commandes."),
        Case(.spanish, "dos cientas personas y treinta y cinco mesas", "Doscientas personas y 35 mesas."),
        Case(.portuguese, "vinte e cinco clientes", "25 clientes."),
        Case(.english, "i packed 1200 boxes", "I packed 1,200 boxes."),
        Case(.english, "i trained 1 person", "I trained one person."),
    ])
    func readsNumbers(sample: Case) { check(sample) }

    @Test("A number lost, added or changed stops the correction", arguments: [
        Case(.italian, "lavoro qui da 4 anni", "Lavoro qui da anni.", .number),
        Case(.italian, "lavoro qui da anni", "Lavoro qui da 4 anni.", .number),
        Case(.italian, "o due colleghi", "Ho tre colleghi.", .number),
        Case(.italian, "conto centoventi pezzi", "Conto centotrenta pezzi.", .number),
        Case(.english, "a 7.5 tonne lorry", "A 75 tonne lorry.", .number),
        Case(.english, "from 2 to 5 people", "From 5 to 2 people.", .number),
        Case(.french, "soixante commandes", "Soixante-dix commandes.", .number),
        Case(.spanish, "sesenta mesas", "Setenta mesas.", .number),
        Case(.italian, "cucio cose nuove", "Cucio cose nove.", .number),
    ])
    func stopsNumbers(sample: Case) { check(sample) }

    @Test("A name changed or lost stops the correction", arguments: [
        Case(.italian, "ho lavorato da Bonaldi a Crema", "Ho lavorato da Bonardi a Crema.", .name),
        Case(.spanish, "trabaje en Carpinteria Ledesma", "Trabajé en Carpintería Ledesma.", .name),
        Case(.german, "war bei Holzbau Rider in Kempten", "War bei Holzbau Rieder in Kempten.", .name),
        Case(.english, "i use Zendesk every day", "I use every day.", .name),
        Case(.english, "i write swiftui screens", "I write Swift screens.", .name),
    ])
    func stopsNames(sample: Case) { check(sample) }

    @Test("A negation or a limiting word lost, added or changed stops the correction", arguments: [
        Case(.italian, "la gru non la so usare", "La gru la so usare.", .limit),
        Case(.italian, "un corso solo di 40 ore", "Un corso di 40 ore.", .limit),
        Case(.english, "i can only do basic welding", "I can do basic welding.", .limit),
        Case(.english, "i am not the manager", "I am the manager.", .limit),
        Case(.german, "ich habe ein schein", "Ich habe kein Schein.", .limit),
        Case(.german, "bäume fälle ich keine", "Bäume fälle ich nicht.", .limit),
        Case(.french, "je parle un peu espagnol", "Je parle espagnol.", .limit),
        Case(.spanish, "nunca e llevado la caja", "He llevado la caja.", .limit),
        Case(.portuguese, "ainda não tenho a carta", "Não tenho a carta.", .limit),
    ])
    func stopsLimits(sample: Case) { check(sample) }

    @Test("Another person, time or gender stops the correction", arguments: [
        Case(.italian, "leggo i disegni", "Leggi i disegni.", .ending),
        Case(.italian, "o seguito le aprendiste", "Ho seguito le apprendisti.", .ending),
        Case(.italian, "lavoro in cucina", "Lavoravo in cucina.", .ending),
        Case(.english, "i manage the shop", "I managed the shop.", .ending),
        Case(.german, "ich arbeite im lager", "Ich arbeitete im Lager.", .ending),
        Case(.french, "je travaille au marché", "Je travaillais au marché.", .ending),
        Case(.spanish, "trabajo en un bar", "Trabajó en un bar.", .ending),
        Case(.portuguese, "trabalho num bar", "Trabalhou num bar.", .ending),
    ])
    func stopsEndings(sample: Case) { check(sample) }

    @Test("A word added, lost or put in place of another stops the correction", arguments: [
        Case(.italian, "poto siepi e alberi", "Posso siepi e alberi.", .addedWord),
        Case(.italian, "servo i clienti", "Servo i miei gentili clienti.", .addedWord),
        Case(.italian, "e anche dei condiziona", "E anche dei condizionatori.", .addedWord),
        Case(.english, "i dont have the licence", "I have the licence.", .lostWord),
        Case(.english, "i cook and clean at home", "I cook at home.", .lostWord),
        Case(.english, "i work here", "I have worked here.", .addedWord),
        Case(.french, "je travaille ici", "J'ai travaillé ici.", .addedWord),
    ])
    func stopsWords(sample: Case) { check(sample) }

    @Test("Words after the person's last one stop the correction, small ones too", arguments: [
        Case(.italian, "servo i clienti", "Servo i clienti con cortesia.", .addedAtEnd),
        Case(.italian, "servo i clienti", "Servo i clienti e", .addedAtEnd),
        Case(.english, "i cook", "I cook for the", .addedAtEnd),
        Case(.german, "ich koche im", "Ich koche in der", .addedAtEnd),
        Case(.french, "je cuisine pas", "Je ne cuisine pas."),
    ])
    func stopsAnEnding(sample: Case) { check(sample) }

    @Test("A sentence cut in two or joined stops the correction; an abbreviation before a number does not", arguments: [
        Case(.spanish, "bodas, cocteles no hago", "Bodas, cócteles. No hago.", .sentence),
        Case(.italian, "lavoro solo. di notte guido", "Lavoro solo di notte guido.", .sentence),
        Case(.german, "ich habe ca 30 bäder gefliest", "Ich habe ca. 30 Bäder gefliest."),
    ])
    func stopsSentences(sample: Case) { check(sample) }

    @Test("No text, another language or too few of the person's words stop the correction", arguments: [
        Case(.italian, "servo i clienti", "", .empty),
        Case(.italian, "servo i clienti", "...", .empty),
        Case(.spanish, "trabajo en la tienda con los clientes", "Trabalho na loja com os clientes.", .language),
        Case(.english, "to the shop by the river", "In a shop of that river.", .tooFewWordsKept),
    ])
    func stopsTheRest(sample: Case) { check(sample) }

    @Test("The person's own text always passes", arguments: CorrectionLanguage.allCases)
    func theTextItselfPasses(language: CorrectionLanguage) {
        let text = "Lavoro da Bonaldi, 12 ore. I dont know; je n'ai pas 3,5 kg. Über 1.200 Stück!"
        #expect(CorrectionCheck(language: language).refusal(of: text, for: text) == nil)
    }
}
