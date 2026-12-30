@testable import CVDrafting
import CVDraftingTestSupport
import Testing

/// Corrections that read well and tell another fact, by class and in the six languages (ADR 0047).
@Suite("A correction that tells another fact")
struct ChangedFactTests {
    typealias Case = CorrectionCase

    @Test("A word the language has is not replaced by another, an opposite included", arguments: [
        Case(.english, "I am a licensed electrician", "I am an unlicensed electrician.", .otherWord),
        Case(.english, "i did unpaid work in a shop", "I did paid work in a shop.", .otherWord),
        Case(.english, "I was a junior cook", "I was a senior cook.", .otherWord),
        Case(.english, "I worked as a waiter", "I worked as a writer.", .otherWord),
        Case(.english, "I cook at the school", "I cooked at the school.", .otherWord),
        Case(.italian, "sono esperto di saldatura", "Sono inesperto di saldatura.", .otherWord),
        Case(.italian, "facevo il tornitore", "Facevo il fornitore.", .otherWord),
        Case(.italian, "ero cassiere al mercato", "Ero corriere al mercato.", .addedWord),
        Case(.german, "ich bin erfahren im Verkauf", "Ich bin unerfahren im Verkauf.", .otherWord),
        Case(.german, "das Praktikum war unbezahlt", "Das Praktikum war bezahlt.", .otherWord),
        Case(.french, "je suis en deuxième année", "Je suis en douzième année.", .otherWord),
        Case(.french, "un stage payé", "Un stage impayé.", .otherWord),
        Case(.french, "je suis vendeuse", "Je suis vendeur.", .otherWord),
        Case(.spanish, "soy experto en frenos", "Soy inexperto en frenos.", .otherWord),
        Case(.spanish, "limpio el cuarto de baño", "Limpio el cuatro de baño.", .number),
        Case(.portuguese, "sou experiente em pintura", "Sou inexperiente em pintura.", .otherWord),
        Case(.portuguese, "fui ajudante de pedreiro", "Fui ajudante de padeiro.", .otherWord),
    ])
    func stopsAnotherWord(sample: Case) async { await sample.check() }

    @Test("Another time stops the correction, an accent that tells it too", arguments: [
        Case(.english, "I drove a lorry", "I drive a lorry.", .otherWord),
        Case(.italian, "lavorato in cucina e in sala", "Lavoro in cucina e in sala.", .otherWord),
        Case(.italian, "lavoro in cucina", "Lavorò in cucina.", .otherWord),
        Case(.german, "wir fuhren den Stapler", "Wir führen den Stapler.", .otherWord),
        Case(.german, "ich konnte schweißen", "Ich könnte schweißen.", .otherWord),
        Case(.french, "je travaille en cuisine", "Je travaillé en cuisine.", .otherWord),
        Case(.spanish, "trabajaré en una cocina", "Trabajé en una cocina.", .otherWord),
        Case(.spanish, "trabajé en una cocina", "Trabaje en una cocina.", .otherWord),
        Case(.portuguese, "trabalharei numa loja", "Trabalhei numa loja.", .otherWord),
        Case(.portuguese, "trabalhamos numa loja", "Trabalhámos numa loja.", .otherWord),
    ])
    func stopsAnotherTime(sample: Case) async { await sample.check() }

    @Test("A small word that tells who did what stays", arguments: [
        Case(.english, "every day I assisted the manager", "Every day I assisted as manager.", .addedWord),
        Case(.english, "I was assistant to the manager", "I was assistant manager.", .lostWord),
        Case(.english, "I trained the new chef", "I trained with the new chef.", .addedWord),
        Case(.english, "in the bar since 2020", "In the bar for 2020.", .addedWord),
        Case(.english, "i worked 3 nights", "I worked a 3 nights.", .addedWord),
        Case(.english, "I speak little French", "I speak a little French.", .addedWord),
        Case(.english, "I have a licence for lorries", "I have a licence a for lorries.", .addedWord),
        Case(.italian, "ho sostituito il responsabile", "Ho sostituito come responsabile.", .addedWord),
        Case(.italian, "ero lì al 2019", "Ero lì dal 2019.", .addedWord),
        Case(.german, "ich arbeite für den Chef", "Ich arbeite als Chef.", .addedWord),
        Case(.german, "der Kollege hilft", "Den Kollege hilft.", .otherWord),
        Case(.french, "j'en fais plus", "Je n'en fais plus.", .addedWord),
        Case(.french, "je parle à mes clients", "Je parle à ces clients.", .otherWord),
        Case(.spanish, "soy ayudante del encargado", "Soy ayudante y encargado.", .addedWord),
        Case(.spanish, "me ayuda Juan", "Me ayuda a Juan.", .addedWord),
        Case(.portuguese, "fui ajudante do chefe", "Fui ajudante e chefe.", .addedWord),
    ])
    func stopsSmallWords(sample: Case) async { await sample.check() }

    @Test("The letter of a licence or a grade stays", arguments: [
        Case(.english, "I have licence B", "I have licence F.", .name),
        Case(.italian, "ho la patente C", "Ho la patente E.", .name),
        Case(.italian, "ho la patente a", "Ho la patente ha.", .addedWord),
        Case(.italian, "ho la patente a", "Ho la patente ad.", .otherWord),
        Case(.italian, "ho la patente e", "Ho la patente è.", .otherWord),
        Case(.german, "Führerschein Klasse B", "Führerschein Klasse F.", .addedWord),
        Case(.french, "j'ai le permis C", "J'ai le permis.", .name),
        Case(.spanish, "tengo el permiso C", "Tengo el permiso D.", .name),
        Case(.portuguese, "tenho a carta C", "Tenho a carta.", .name),
        Case(.portuguese, "tenho a carta e", "Tenho a carta é.", .otherWord),
        Case(.italian, "ho la patente C", "Ho la patente C."),
        Case(.english, "i have plans for lorries", "I have plans a for lorries.", .addedWord),
        Case(.italian, "gruppo contabilita", "Gruppo contabilità."),
    ])
    func stopsLetters(sample: Case) async { await sample.check() }

    @Test("A sign stays beside its word, and none comes in", arguments: [
        Case(.english, "I program in C++ and C#", "I program in C and C.", .sign),
        Case(.english, "I program in C++ and C#", "I program in C# and C++.", .sign),
        Case(.english, "I led 20+ people", "I led 20 people.", .sign),
        Case(.english, "sales grew by 20% in 3 shops", "Sales grew by 20 in 3 shops.", .sign),
        Case(.english, "20% of 30 people", "20 of 30% people.", .sign),
        Case(.english, "I can drive a forklift", "I can drive a forklift?", .sign),
        Case(.english, "I use node.js", "I use node js.", .sign),
        Case(.italian, "celle a -20 gradi", "Celle a 20 gradi.", .sign),
        Case(.italian, "ho 5-6 anni di cucina", "Ho 5, 6 anni di cucina.", .sign),
        Case(.italian, "sono un buon cuoco", "\"Sono un buon cuoco.\"", .sign),
        Case(.german, "Kasse mit 500 € am Tag", "Kasse mit 500 $ am Tag.", .sign),
        Case(.german, "ich koche", "- Ich koche.", .sign),
        Case(.french, "je suis cuisinier", "Je suis **cuisinier**.", .sign),
        Case(.french, "je suis cuisinier", "« Je suis cuisinier. »", .sign),
        Case(.spanish, "soy buen cocinero", "Soy buen cocinero ⭐️.", .sign),
        Case(.portuguese, "faço 3/4 dos turnos", "Faço 3 4 dos turnos.", .sign),
        Case(.portuguese, "faço turnos & folgas", "Faço turnos, folgas.", .sign),
        Case(.english, "I use node.js, C++ (daily) and 1,200 €", "I use node.js, C++ (daily), and 1200 €."),
        Case(.french, "vingt rendez vous", "20 rendez-vous."),
        Case(.italian, "non e' vero, ce n´è piu`", "Non è vero, ce n'è più."),
    ])
    func keepsSigns(sample: Case) async { await sample.check() }

    @Test("A name stays, where a sentence starts and in small letters too", arguments: [
        Case(.italian, "Marco mi ha formato", "Mario mi ha formato.", .otherWord),
        Case(.italian, "da conad in cassa", "Da Conan in cassa.", .name),
        Case(.italian, "bonaldi mi ha formato", "Bonardi mi ha formato.", .otherWord),
        Case(.english, "i worked in austria", "I worked in Australia.", .name),
        Case(.english, "i worked in austria", "I worked in australia.", .otherWord),
        Case(.german, "Bonaldi war mein Chef", "Bonalldi war mein Chef.", .name),
        Case(.german, "Grun war mein Chef", "Grün war mein Chef.", .name),
        Case(.german, "ich war für Holzbau Rieder da", "Ich war für Holzbau Rieger da.", .otherWord),
        Case(.german, "ich war bei bonaldi", "Ich war bei Bonardi.", .otherWord),
        Case(.french, "Rieder m'a formé", "Rieger m'a formé.", .otherWord),
        Case(.spanish, "con rieder en la obra", "Con rieger en la obra.", .otherWord),
        Case(.portuguese, "Rieder ensinou-me", "Rieger ensinou-me.", .otherWord),
        Case(.english, "i worked in austria", "I worked in Austria."),
    ])
    func stopsNames(sample: Case) async { await sample.check() }

    @Test("A word is not cut in two or joined into another one", arguments: [
        Case(.italian, "sono in esperto di frenos", "Sono inesperto di frenos.", .otherWord),
        Case(.english, "a normal day", "Anormal day.", .otherWord),
        Case(.italian, "lavoro con il lotto", "Lavoro con il l'otto.", .otherWord),
        Case(.english, "i resigned in 2020", "I re-signed in 2020.", .otherWord),
        Case(.english, "a job without tips", "A job with out tips.", .otherWord),
        Case(.french, "la lune et le soleil", "La l'une et le soleil.", .otherWord),
        Case(.italian, "lavoro in pasti ceria", "Lavoro in pasticeria.", .otherWord),
        Case(.italian, "lavoro in unofficcina", "Lavoro in un'officcina.", .otherWord),
        Case(.italian, "lavoro da Carre Four", "Lavoro da Carrefour.", .name),
        Case(.english, "with out help", "Without help."),
        Case(.italian, "unaltra ditta lanno scorso", "Un'altra ditta l'anno scorso."),
        Case(.french, "jhabite à Lyon", "J'habite à Lyon."),
    ])
    func stopsJoins(sample: Case) async { await sample.check() }

    @Test("A word the language does not have is respelled into one that sounds like it, and into no other", arguments: [
        Case(.english, "two years of experiance", "Two years of experience."),
        Case(.english, "i give the medecine", "I give the medicine."),
        Case(.italian, "lavoro in pasticeria", "Lavoro in pasticceria."),
        Case(.italian, "Pasticeria e bar", "Pasticceria e bar."),
        Case(.german, "ich habe gearbeited", "Ich habe gearbeitet."),
        Case(.german, "bestelungen und kasse", "Bestellungen und Kasse."),
        Case(.french, "mon collegue", "Mon collègue."),
        Case(.spanish, "un acidente en la obra", "Un accidente en la obra."),
        Case(.spanish, "tambien soy responsavle", "También soy responsable."),
        Case(.portuguese, "faço portoes", "Faço portões."),
        Case(.italian, "guido il muletto", "Guido il muretto.", .otherWord),
        Case(.italian, "guido il muletto", "Guido il mulatto.", .otherWord),
        Case(.portuguese, "sou empilhador", "Sou empilhadora.", .otherWord),
        Case(.english, "a licenced electrician", "An unlicensed electrician.", .otherWord),
        Case(.italian, "un colega", "Un collegato.", .addedWord),
        Case(.english, "i was a maneger in a cafe", "I was a manger in a cafe.", .otherWord),
        Case(.english, "i did sparging and grouting", "I did sparing and grouting.", .otherWord),
        Case(.italian, "faccio il saldatre a filo", "Faccio il saldare a filo.", .otherWord),
        Case(.italian, "lavoro da fornao", "Lavoro da forno.", .otherWord),
        Case(.german, "ich habe maschinen gerustet", "Ich habe Maschinen gerostet.", .otherWord),
        Case(.french, "je travaille comme ripeur", "Je travaille comme rieur.", .otherWord),
        Case(.french, "le controle des caisses", "Le contrôlé des caisses.", .otherWord),
        Case(.spanish, "fui peon de obra", "Fui pelón de obra.", .otherWord),
        Case(.portuguese, "fui estucador", "Fui educador.", .otherWord),
        Case(.german, "ich habe maschinen gewartt", "Ich habe Maschinen gewarnt.", .otherWord),
        Case(.german, "ich habe gekochtt", "Ich habe gekochte.", .otherWord),
        Case(.spanish, "estube dos años", "Estibe dos años.", .otherWord),
        Case(.italian, "vado in bufficio", "Vado in ufficio.", .otherWord),
        Case(.english, "Itlay is my home", "Italy is my home.", .otherWord),
        Case(.german, "ich habe die maschinen gerustet", "Ich habe die Maschinen gerüstet."),
        Case(.german, "verantwortlich fur die kasse", "Verantwortlich für die Kasse."),
        Case(.portuguese, "limpo o ospital", "Limpo o hospital."),
        Case(.spanish, "quiero habrir un bar", "Quiero abrir un bar."),
        Case(.spanish, "trabajava por las noches", "Trabajaba por las noches."),
    ])
    func respellsUnknownWords(sample: Case) async { await sample.check() }

    @Test("A spelling the dictionary offers first is refused when it offers one as near or nearer", arguments: [
        (Case(.english, "i work anormal day shift", "I work abnormal day shift.", .otherWord), "abnormal"),
        (Case(.english, "i was a maneger in a cafe", "I was a manger in a cafe.", .otherWord), "manger"),
        (Case(.english, "i did sparging and grouting", "I did sparring and grouting.", .otherWord), "sparring"),
        (Case(.italian, "un colega", "Un colga.", .otherWord), "colga"),
        (Case(.italian, "faccio il saldatre a filo", "Faccio il saldare a filo.", .otherWord), "saldare"),
        (Case(.german, "ich habe maschinen gerustet", "Ich habe Maschinen gerostet.", .otherWord), "gerostet"),
        (Case(.french, "le controle des caisses", "Le contrôlé des caisses.", .otherWord), "contrôlé"),
        (Case(.spanish, "un acidente en la obra", "Un accidenté en la obra.", .otherWord), "accidenté"),
        (Case(.portuguese, "faço portoes", "Faço portes.", .otherWord), "portes"),
        (Case(.english, "i was a maneger in a cafe", "I was a manager in a cafe."), "manager"),
        (Case(.spanish, "estube dos años", "Estuve dos años."), "estuve"),
    ])
    func trustsNoOrder(sample: Case, first: String) async {
        await sample.check(with: SampleDictionary(offeringFirst: first))
    }

    @Test("One variety's first spelling is enough, but no other variety may offer a nearer one", arguments: [
        (Case(.english, "a licenced electrician", "A licensed electrician."), [["licences", "licence"], ["licensed"]]),
        (Case(.english, "two years of experiance", "Two years of experience.", .otherWord),
         [["expedience", "experience"]]),
        (Case(.english, "i was a maneger", "I was a manger.", .otherWord), [["manger"], ["manager"]]),
        (Case(.english, "two years of experiance", "Two years of experience.", .otherWord), []),
    ])
    func readsEachVariety(sample: Case, offered: [[String]]) async {
        await sample.check(with: SampleDictionary(offering: offered))
    }

    @Test("A known word takes the ending the word before it asks for, and no other", arguments: [
        Case(.english, "i works in several warehouse", "I work in several warehouses."),
        Case(.english, "he work here", "He works here.", .otherWord),
        Case(.english, "in 2019 cook at school", "In 2019 cooks at school.", .otherWord),
        Case(.english, "I have work in two shops", "I have worked in two shops.", .otherWord),
        Case(.italian, "mi occupavo dei cliente nelle sala", "Mi occupavo dei clienti nelle sale."),
        Case(.italian, "mi occupavo del cliente", "Mi occupavo del clienti.", .otherWord),
        Case(.italian, "gli porto la spesa", "Gli porti la spesa.", .otherWord),
        Case(.french, "je prend les client de mes chef", "Je prends les clients de mes chefs."),
        Case(.french, "je conduit pas", "Je ne conduis pas."),
        Case(.french, "j'ai travailler sans parlé", "J'ai travaillé sans parler."),
        Case(.french, "vingt clients par jours", "20 clients par jour."),
        Case(.french, "je travaillerai ici", "Je travaillerais ici.", .otherWord),
        Case(.french, "mon client", "Mon clients.", .otherWord),
        Case(.french, "je pose des cote", "Je pose des côtés.", .otherWord),
        Case(.spanish, "los cliente de mis jefe", "Los clientes de mis jefes."),
        Case(.spanish, "el cliente", "El clientes.", .otherWord),
        Case(.spanish, "conduzco varios camion", "Conduzco varios camions.", .otherWord),
        Case(.portuguese, "marco as consulta com os gerente", "Marco as consultas com os gerentes."),
        Case(.portuguese, "marco a consulta", "Marco a consultas.", .otherWord),
    ])
    func agrees(sample: Case) async { await sample.check() }

    @Test("A number asks for no plural: it may be a level, a shift or a code", arguments: [
        Case(.english, "level 3 electrician", "Level 3 electricians.", .otherWord),
        Case(.english, "i drove for a code 95 driver", "I drove for a code 95 drivers.", .otherWord),
        Case(.italian, "turno 2 cassiere", "Turno 2 cassieri.", .otherWord),
        Case(.german, "Stufe 2 Monteur", "Stufe 2 Monteure.", .otherWord),
        Case(.french, "niveau 2 cuisinier", "Niveau 2 cuisiniers.", .otherWord),
        Case(.spanish, "turno 2 encargado", "Turno 2 encargados.", .otherWord),
        Case(.portuguese, "nível dois cozinheiro", "Nível dois cozinheiros.", .otherWord),
    ])
    func stopsPluralsAfterNumbers(sample: Case) async { await sample.check() }

    @Test("An accent makes no other word of one the language has", arguments: [
        Case(.italian, "faro la spesa", "Farò la spesa.", .otherWord),
        Case(.german, "ich mochte die Arbeit", "Ich möchte die Arbeit.", .otherWord),
        Case(.french, "je suis aide cuisinier", "Je suis aidé cuisinier.", .otherWord),
        Case(.french, "je suis boucher", "Je suis bouché.", .otherWord),
        Case(.french, "je suis pêcheur", "Je suis pécheur.", .otherWord),
        Case(.french, "j'enlevais les taches", "J'enlevais les tâches.", .otherWord),
        Case(.spanish, "yo publico los anuncios", "Yo público los anuncios.", .otherWord),
        Case(.spanish, "trabajé de secretaria", "Trabajé de secretaría.", .otherWord),
        Case(.spanish, "que trabaje mi equipo", "Que trabajé mi equipo.", .otherWord),
        Case(.portuguese, "moro com os pais", "Moro com os país.", .otherWord),
        Case(.portuguese, "eu fabrica moldes", "Eu fábrica moldes.", .otherWord),
        Case(.italian, "parlo un pò", "Parlo un po'."),
        Case(.italian, "non e facile", "Non è facile."),
        Case(.french, "les jeunes ont forme une equipe", "Les jeunes ont formé une équipe."),
        Case(.spanish, "trabaje 5 dias, hablo ingles", "Trabajé 5 días, hablo inglés."),
        Case(.portuguese, "trabalho numa fabrica com maquinas", "Trabalho numa fábrica com máquinas."),
    ])
    func stopsAccents(sample: Case) async { await sample.check() }

    @Test("Words people confuse in writing are corrected where only one can be meant", arguments: [
        Case(.english, "we was there bosses", "We were their bosses."),
        Case(.english, "i was apprentice in a shop", "I was an apprentice in a shop."),
        Case(.english, "he earned more then me", "He earned more than me."),
        Case(.italian, "o fatto il scaffale, mi anno detto che e bello",
             "Ho fatto lo scaffale, mi hanno detto che è bello."),
        Case(.german, "wir war sicher, das es geht", "Wir waren sicher, dass es geht."),
        Case(.french, "je crois qu'il et là et ils son contents", "Je crois qu'il est là et ils sont contents."),
        Case(.spanish, "e trabajado asta 2020, no e echo mas", "He trabajado hasta 2020, no he hecho más."),
        Case(.portuguese, "sei que e bom", "Sei que é bom."),
    ])
    func correctsConfusedWords(sample: Case) async { await sample.check() }

    @Test("Words people confuse stay where both can be meant", arguments: [
        Case(.english, "she was there", "She were there.", .otherWord),
        Case(.english, "a cook then manager", "A cook than manager.", .otherWord),
        Case(.english, "my boss is Juan", "My boss are Juan.", .otherWord),
        Case(.italian, "portavo i pasti a Maria", "Portavo i pasti ha Maria.", .addedWord),
        Case(.italian, "non ho cucinato o servito", "Non ho cucinato ho servito.", .otherWord),
        Case(.italian, "Marco e cuoco", "Marco è cuoco.", .otherWord),
        Case(.italian, "lavoro da cameriere", "Lavoro dal cameriere.", .addedWord),
        Case(.german, "ich half dem Kollegen", "Ich half den Kollegen.", .otherWord),
        Case(.german, "ich gab einem Kunden Bescheid", "Ich gab einen Kunden Bescheid.", .otherWord),
        Case(.german, "ich war in Essen", "Ich war im Essen.", .addedWord),
        Case(.german, "sie war dort", "Sie waren dort.", .otherWord),
        Case(.french, "mon chef et cuisinier", "Mon chef est cuisinier.", .otherWord),
        Case(.spanish, "mi jefe es Juan", "Mi jefe son Juan.", .addedWord),
        Case(.spanish, "llevaba la comida a Marta", "Llevaba la comida ha Marta.", .addedWord),
        Case(.portuguese, "levava comida a Marta", "Levava comida há Marta.", .addedWord),
    ])
    func stopsConfusedWords(sample: Case) async { await sample.check() }

    @Test("A comma that goes or moves stops the correction, and so does one beside a \"not\"", arguments: [
        Case(.english, "i cook and clean, not drive", "I cook and clean not, drive.", .sentence),
        Case(.english, "my boss, Anna and I opened", "My boss Anna and I opened.", .sentence),
        Case(.italian, "non guido, scarico i camion", "Non, guido, scarico i camion.", .sentence),
        Case(.italian, "ho fatto solo pulizie, niente cucina", "Ho fatto solo pulizie niente, cucina.", .sentence),
        Case(.italian, "non guido; scarico i camion", "Non; guido scarico i camion.", .sentence),
        Case(.italian, "lavoro solo la notte", "Lavoro solo, la notte.", .sentence),
        Case(.italian, "conto venti, cinque alla volta", "Conto venticinque alla volta.", .number),
        Case(.english, "i drove with, out there", "I drove without there.", .sentence),
        Case(.english, "i did atleast 2 shifts", "I did at, least 2 shifts.", .sentence),
        Case(.german, "ich fahre nicht, sondern lade ab", "Ich fahre, nicht sondern lade ab.", .sentence),
        Case(.german, "ja ich fahre", "Ja, ich fahre.", .sentence),
        Case(.french, "je ne conduis pas, je livre à pied", "Je ne conduis, pas je livre à pied.", .sentence),
        Case(.french, "je fais tout sauf la caisse", "Je fais tout, sauf la caisse.", .sentence),
        Case(.spanish, "no, he llevado camiones", "No he llevado camiones.", .sentence),
        Case(.spanish, "mi jefe, Luis y yo", "Mi jefe Luis y yo.", .sentence),
        Case(.portuguese, "não conduzo, entrego a pé", "Não, conduzo, entrego a pé.", .sentence),
        Case(.english, "i cook, clean and drive", "I cook, clean, and drive."),
        Case(.german, "ich koche und ich mag das", "Ich koche, und ich mag das."),
        Case(.italian, "cucino, nn guido", "Cucino, non guido."),
        Case(.spanish, "cocino; limpio y reparto", "Cocino, limpio y reparto."),
    ])
    func stopsCommas(sample: Case) async { await sample.check() }

    @Test("The French \"ne\" comes in only before a verb that a negation follows", arguments: [
        Case(.french, "je travaille au Pas de Calais", "Je ne travaille au Pas de Calais.", .addedWord),
        Case(.french, "je livre Pas de Calais", "Je ne livre Pas de Calais.", .addedWord),
        Case(.french, "je travaille au pas de course", "Je ne travaille au pas de course.", .addedWord),
        Case(.french, "j'avance pas à pas", "Je n'avance pas à pas.", .addedWord),
        Case(.french, "j'aide personne âgée", "Je n'aide personne âgée.", .addedWord),
        Case(.french, "je le fais jamais", "Je ne le fais jamais."),
    ])
    func addsNe(sample: Case) async { await sample.check() }

    @Test("A device with no dictionary corrects confused words, capitals and commas, and respells nothing", arguments: [
        Case(.italian, "la contabilita e un po di pasticeria", "La contabilità e un po' di pasticceria.", .otherWord),
        Case(.german, "ich habe gearbeited", "Ich habe gearbeitet.", .otherWord),
        Case(.italian, "o fatto la contabilita", "Ho fatto la contabilità.", .otherWord),
        Case(.italian, "o fatto la spesa, non e facile", "Ho fatto la spesa, non è facile."),
        Case(.spanish, "limpio el cuarto", "Limpio el cuatro.", .number),
        Case(.english, "i cook, clean and drive", "I cook, clean, and drive."),
    ])
    func withoutADictionary(sample: Case) async { await sample.check(with: SampleDictionary.missing) }
}
