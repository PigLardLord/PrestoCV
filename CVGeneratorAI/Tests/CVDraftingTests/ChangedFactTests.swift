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
        Case(.english, "I cook at the school", "I cooked at the school.", .ending),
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
        Case(.italian, "lavoro in cucina", "Lavorò in cucina.", .ending),
        Case(.german, "wir fuhren den Stapler", "Wir führen den Stapler.", .otherWord),
        Case(.german, "ich konnte schweißen", "Ich könnte schweißen.", .otherWord),
        Case(.french, "je travaille en cuisine", "Je travaillé en cuisine.", .ending),
        Case(.spanish, "trabajaré en una cocina", "Trabajé en una cocina.", .otherWord),
        Case(.spanish, "trabajé en una cocina", "Trabaje en una cocina.", .ending),
        Case(.portuguese, "trabalharei numa loja", "Trabalhei numa loja.", .otherWord),
        Case(.portuguese, "trabalhamos numa loja", "Trabalhámos numa loja.", .ending),
    ])
    func stopsAnotherTime(sample: Case) async { await sample.check() }

    @Test("A small word that tells who did what stays", arguments: [
        Case(.english, "every day I assisted the manager", "Every day I assisted as manager.", .addedWord),
        Case(.english, "I was assistant to the manager", "I was assistant manager.", .lostWord),
        Case(.english, "I trained the new chef", "I trained with the new chef.", .addedWord),
        Case(.english, "in the bar since 2020", "In the bar for 2020.", .addedWord),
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
        Case(.italian, "ho la patente a", "Ho la patente ha.", .otherWord),
        Case(.italian, "ho la patente e", "Ho la patente è.", .otherWord),
        Case(.german, "Führerschein Klasse B", "Führerschein Klasse F.", .addedWord),
        Case(.french, "j'ai le permis C", "J'ai le permis.", .name),
        Case(.spanish, "tengo el permiso C", "Tengo el permiso D.", .name),
        Case(.portuguese, "tenho a carta C", "Tenho a carta.", .name),
        Case(.portuguese, "tenho a carta e", "Tenho a carta é.", .otherWord),
        Case(.italian, "ho la patente C", "Ho la patente C."),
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
        Case(.italian, "e' vero, ce n´è piu`", "È vero, ce n'è più."),
    ])
    func keepsSigns(sample: Case) async { await sample.check() }

    @Test("A name stays, where a sentence starts and in small letters too", arguments: [
        Case(.italian, "Marco mi ha formato", "Mario mi ha formato.", .otherWord),
        Case(.italian, "da conad in cassa", "Da Conan in cassa.", .name),
        Case(.italian, "bonaldi mi ha formato", "Bonardi mi ha formato.", .otherWord),
        Case(.english, "i worked in austria", "I worked in Australia.", .name),
        Case(.english, "i worked in austria", "I worked in australia.", .otherWord),
        Case(.german, "Bonaldi war mein Chef", "Bonalldi war mein Chef.", .name),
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
        Case(.english, "with out help", "Without help."),
        Case(.italian, "unaltra ditta", "Un'altra ditta."),
    ])
    func stopsJoins(sample: Case) async { await sample.check() }

    @Test("A word the language does not have is respelled into one that sounds like it, and into no other", arguments: [
        Case(.english, "two years of experiance", "Two years of experience."),
        Case(.english, "i give the medecine", "I give the medicine."),
        Case(.italian, "lavoro in pasticeria", "Lavoro in pasticceria."),
        Case(.italian, "Pasticeria e bar", "Pasticceria e bar."),
        Case(.italian, "lavoro in unofficcina", "Lavoro in un'officina."),
        Case(.german, "ich habe gearbeited", "Ich habe gearbeitet."),
        Case(.german, "bestelungen und kasse", "Bestellungen und Kasse."),
        Case(.french, "mon collegue", "Mon collègue."),
        Case(.spanish, "un acidente con su ija", "Un accidente con su hija."),
        Case(.spanish, "no lo escribo vien", "No lo escribo bien."),
        Case(.portuguese, "faço portoes", "Faço portões."),
        Case(.italian, "guido il muletto", "Guido il muretto.", .otherWord),
        Case(.italian, "guido il muletto", "Guido il mulatto.", .otherWord),
        Case(.portuguese, "sou empilhador", "Sou empilhadora.", .otherWord),
        Case(.english, "a licenced electrician", "An unlicensed electrician.", .otherWord),
        Case(.italian, "un colega", "Un collegato.", .addedWord),
    ])
    func respellsUnknownWords(sample: Case) async { await sample.check() }

    @Test("A known word takes the ending the word before it asks for, and no other", arguments: [
        Case(.english, "i works in 3 warehouse", "I work in 3 warehouses."),
        Case(.english, "he work here", "He works here.", .otherWord),
        Case(.english, "in 2019 cook at school", "In 2019 cooks at school.", .otherWord),
        Case(.english, "I have work in two shops", "I have worked in two shops.", .ending),
        Case(.italian, "mi occupavo dei cliente", "Mi occupavo dei clienti."),
        Case(.italian, "mi occupavo del cliente", "Mi occupavo del clienti.", .otherWord),
        Case(.italian, "gli porto la spesa", "Gli porti la spesa.", .ending),
        Case(.french, "je prend 2 enfant et les client", "Je prends 2 enfants et les clients."),
        Case(.french, "je conduit pas", "Je ne conduis pas."),
        Case(.french, "j'ai travailler sans parlé", "J'ai travaillé sans parler."),
        Case(.french, "vingt clients par jours", "20 clients par jour."),
        Case(.french, "je travaillerai ici", "Je travaillerais ici.", .ending),
        Case(.french, "mon client", "Mon clients.", .otherWord),
        Case(.spanish, "los cliente de 3 año", "Los clientes de 3 años."),
        Case(.spanish, "el cliente", "El clientes.", .otherWord),
        Case(.portuguese, "marco as consulta", "Marco as consultas."),
        Case(.portuguese, "marco a consulta", "Marco a consultas.", .otherWord),
    ])
    func agrees(sample: Case) async { await sample.check() }

    @Test("Words people confuse in writing are corrected", arguments: [
        Case(.english, "we was to late, there boss know", "We were too late, their boss know."),
        Case(.english, "i was apprentice in a shop", "I was an apprentice in a shop."),
        Case(.italian, "o fatto il scaffale, a detto che e bello", "Ho fatto lo scaffale, ha detto che è bello."),
        Case(.german, "ich habe in einen lager gelernt, das es geht",
             "Ich habe in einem Lager gelernt, dass es geht."),
        Case(.french, "on ma dit que sa va et il et la", "On m'a dit que ça va et il est là."),
        Case(.spanish, "e trabajado asta 2020, a echo falta", "He trabajado hasta 2020, ha hecho falta."),
        Case(.portuguese, "trabalhei a 3 anos, e bom", "Trabalhei há 3 anos, é bom."),
    ])
    func correctsConfusedWords(sample: Case) async { await sample.check() }

    @Test("A device with no dictionary corrects accents, capitals and punctuation, and respells nothing", arguments: [
        Case(.italian, "la contabilita e un po di pasticeria", "La contabilità e un po' di pasticceria.", .otherWord),
        Case(.german, "ich habe gearbeited", "Ich habe gearbeitet.", .otherWord),
        Case(.italian, "o fatto la contabilita", "Ho fatto la contabilità."),
        Case(.english, "i cook, clean and drive", "I cook, clean, and drive."),
    ])
    func withoutADictionary(sample: Case) async { await sample.check(with: SampleDictionary.missing) }
}
