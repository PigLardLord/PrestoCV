import CVDrafting
import Testing

@Suite("A text cut off")
struct CutOffTextTests {
    @Test("A comma, an article, a preposition or a conjunction at the end is a text cut off", arguments: [
        (CorrectionLanguage.italian, "preparo i dolci e "), (.italian, "lavoro in un bar del"),
        (.italian, "faccio pane, pizza,"), (.english, "i worked as a"), (.english, "i cook and"),
        (.german, "ich arbeite im"), (.german, "ich verkaufe Schuhe und"), (.french, "je travaille dans"),
        (.french, "je prépare les plats et"), (.spanish, "trabajo en un bar de"), (.spanish, "sirvo mesas y"),
        (.portuguese, "trabalho numa loja de"), (.portuguese, "atendo clientes e"), (.italian, "e"),
        (.french, "Je m'occupe de la"), (.french, "je m'occupe d'un"), (.french, "je m’occupe d’une"),
        (.french, "je travaille avec un"), (.french, "je travaille comme"), (.italian, "mi occupo di un"),
        (.italian, "mi occupo di una"), (.italian, "ho lavorato come"), (.spanish, "me ocupo de una"),
        (.spanish, "trabajo como"), (.portuguese, "trabalho como"), (.portuguese, "trabalho com uma"),
        (.portuguese, "atendo na"), (.english, "i worked as"), (.english, "my work is to the"),
        (.german, "ich arbeite in der"), (.german, "ich arbeite mit einem"),
    ])
    func cutOff(language: CorrectionLanguage, text: String) {
        #expect(CutOffText.isCutOff(text, in: language), "\(text)")
    }

    @Test("A sentence that ends is left alone, whatever its last word looks like", arguments: [
        (CorrectionLanguage.italian, "preparo i dolci"), (.italian, "preparo i dolci e."),
        (.italian, "ho la patente a"), (.italian, "ho la patente c e"), (.italian, "ho la patente E"),
        (.italian, "faccio il check in"), (.italian, "faccio il check-in"), (.italian, "quello che il capo mi da"),
        (.english, "the people i work with"), (.english, "two children i take care of"),
        (.english, "i have a licence category a"), (.german, "ich arbeite im Team mit"), (.german, "ich räume auf"),
        (.german, "ich stelle Leute ein"), (.french, "je ne suis pas sur"), (.french, "des voitures, j'en ai un"),
        (.spanish, "mi jefe, trabajo con el"), (.spanish, "el trabajo no para"), (.portuguese, "o pão, faço-o"),
        (.portuguese, "o que a enfermeira da"),
        (.french, "le chef est là"), (.french, "je sais comme"), (.spanish, "de coches tengo una"),
        (.portuguese, "não sei como"), (.italian, "non so come"), (.portuguese, "bolos, faço uma"),
        (.english, "the same as"), (.italian, ""), (.italian, " \n"),
    ])
    func ends(language: CorrectionLanguage, text: String) {
        #expect(!CutOffText.isCutOff(text, in: language), "\(text)")
    }
}
