import PrestoCVPresentation
import SwiftUI
import Testing
@testable import PrestoCV

/// The alert of an import that gave no draft names its problem in its title, one title for each problem the import
/// gives (#640): "Nothing to import" said the same for a PDF with a password as for a text too long. A scan's problems
/// have words of their own (#167).
@MainActor
@Suite("Titles of the import's problems")
struct ImportProblemWordsTests {

    @Test("Each problem has a title of its own, and its message under it")
    func eachProblemHasItsOwnTitle() {
        let titles = keys(ImportProblemAlert.title(of:))
        #expect(titles.count == 17, "Every problem has a title")
        #expect(Set(titles.values).count == titles.count, "No two problems share a title: \(titles.values.sorted())")
        let messages = keys(ImportProblemAlert.message(of:))
        #expect(Set(titles.values).isDisjoint(with: messages.values), "A title is never its message")
    }

    @Test("A PDF with a password says so in the title", arguments: [
        ("en", "Password-protected PDF"), ("it", "PDF protetto da password"),
    ])
    func aPasswordIsInTheTitle(language: String, title: String) {
        #expect(Self.text(of: ImportProblemAlert.title(of: .encrypted), in: language) == title)
    }

    @Test("A PDF that gives no text says what to do instead", arguments: [
        ("en", "No text in this PDF",
         "No text could be read in this PDF. Choose a sharper copy, or paste your CV’s text.",
         "This PDF is protected by a password. Save it again without a password and choose it here."),
        ("it", "Nessun testo in questo PDF",
         "In questo PDF non si legge nessun testo. Scegli una copia più nitida o incolla il testo del CV.",
         "Questo PDF è protetto da password. Salvalo di nuovo senza password e sceglilo qui."),
    ])
    func aPDFThatCannotBeReadSaysWhatToDo(language: String, noText: String, noTextMessage: String, locked: String) {
        #expect(Self.text(of: ImportProblemAlert.title(of: .noText), in: language) == noText)
        #expect(Self.text(of: ImportProblemAlert.message(of: .noText), in: language) == noTextMessage)
        #expect(Self.text(of: ImportProblemAlert.message(of: .encrypted), in: language) == locked)
    }

    @Test("A scan that gives no CV says how to scan again", arguments: [
        ("en", ImportProblem.scanEmpty, "No text found", "Scan your CV again, flat, in good light."),
        ("en", .scanFailed, "Scan not saved", "The camera stopped. Try again."),
        ("en", .scanTooManyPages, "Too many pages scanned", "Scan only your CV, at most 10 pages."),
        ("it", .scanEmpty, "Nessun testo trovato", "Scansiona di nuovo il CV, disteso e con buona luce."),
        ("it", .scanFailed, "Scansione non salvata", "La fotocamera si è fermata. Riprova."),
        ("it", .scanTooManyPages, "Troppe pagine scansionate", "Scansiona solo il CV, al massimo 10 pagine."),
    ])
    func aScanWithoutACVSaysHowToScanAgain(language: String, problem: ImportProblem, title: String, message: String) {
        #expect(Self.text(of: ImportProblemAlert.title(of: problem), in: language) == title)
        #expect(Self.text(of: ImportProblemAlert.message(of: problem), in: language) == message)
    }

    @Test("LinkedIn's archive says in the title whether the ZIP is not LinkedIn's, cannot be read or is too large", arguments: [
        ("en", "No LinkedIn profile", "This ZIP has no LinkedIn profile files. Choose the ZIP that LinkedIn emailed you.", "Archive cannot be read",
         "Download it again from LinkedIn’s email.", "Archive too large", "This ZIP is too large to read. Choose the smaller ZIP from LinkedIn’s first email, which holds your profile."),
        ("it", "Nessun profilo LinkedIn", "Questo ZIP non contiene file del profilo LinkedIn. Scegli lo ZIP che LinkedIn ti ha inviato via email.", "Archivio illeggibile",
         "Scaricalo di nuovo dall’email di LinkedIn.", "Archivio troppo grande",
         "Questo ZIP è troppo grande per essere letto. Scegli lo ZIP più piccolo della prima email di LinkedIn, quello con il tuo profilo."),
    ])
    func anArchiveHasItsWords(
        language: String, foreign: String, foreignMessage: String, damaged: String, damagedMessage: String,
        large: String, largeMessage: String
    ) {
        #expect(Self.text(of: ImportProblemAlert.title(of: .notLinkedIn), in: language) == foreign)
        #expect(Self.text(of: ImportProblemAlert.message(of: .notLinkedIn), in: language) == foreignMessage)
        #expect(Self.text(of: ImportProblemAlert.title(of: .archiveUnreadable), in: language) == damaged)
        #expect(Self.text(of: ImportProblemAlert.message(of: .archiveUnreadable), in: language) == damagedMessage)
        #expect(Self.text(of: ImportProblemAlert.title(of: .archiveTooLarge), in: language) == large)
        #expect(Self.text(of: ImportProblemAlert.message(of: .archiveTooLarge), in: language) == largeMessage)
    }

    @Test("A camera the person did not allow says so in the title, and where to allow it in the message", arguments: [
        ("en", "Camera not allowed", "Allow PrestoCV to use the camera in Settings."),
        ("it", "Fotocamera non consentita", "Consenti a PrestoCV di usare la fotocamera in Impostazioni."),
    ])
    func aCameraNotAllowedIsInTheTitle(language: String, title: String, message: String) {
        #expect(Self.text(of: ImportProblemAlert.title(of: .cameraDenied), in: language) == title)
        #expect(Self.text(of: ImportProblemAlert.message(of: .cameraDenied), in: language) == message)
    }

    @Test("A camera the device turns off says it is not available, and names no Settings", arguments: [
        ("en", "Camera not available", "The camera is turned off on this device."),
        ("it", "Fotocamera non disponibile", "La fotocamera è disattivata su questo dispositivo."),
    ])
    func aCameraTurnedOffIsNotAvailable(language: String, title: String, message: String) {
        #expect(Self.text(of: ImportProblemAlert.title(of: .cameraRestricted), in: language) == title)
        #expect(Self.text(of: ImportProblemAlert.message(of: .cameraRestricted), in: language) == message)
    }

    @Test("A scan too large and a scan not read have the scan's words, and no camera's", arguments: [
        ("en", "Scan too large", "Scan fewer pages, only those of your CV.", "Scan not read",
         "The scan could not be read. Scan again."),
        ("it", "Scansione troppo grande", "Scansiona meno pagine, solo quelle del CV.", "Scansione non letta",
         "Non è stato possibile leggere la scansione. Scansiona di nuovo."),
        ("de", "Scan zu groß", "Scannen Sie weniger Seiten, nur die Ihres Lebenslaufs.", "Scan nicht gelesen",
         "Der Scan konnte nicht gelesen werden. Scannen Sie noch einmal."),
        ("es", "Escaneo demasiado grande", "Escanea menos páginas, solo las de tu CV.", "Escaneo no leído",
         "No se pudo leer el escaneo. Vuelve a escanear."),
        ("fr", "Numérisation trop volumineuse", "Numérisez moins de pages, seulement celles de votre CV.",
         "Numérisation non lue", "La numérisation n’a pas pu être lue. Numérisez de nouveau."),
        ("pt", "Digitalização grande demais", "Digitalize menos páginas, apenas as do seu CV.",
         "Digitalização não lida", "Não foi possível ler a digitalização. Digitalize novamente."),
        ("es-ES", "Escaneo demasiado grande", "Escanea menos páginas, solo las de tu CV.", "Escaneo no leído",
         "No se ha podido leer el escaneo. Vuelve a escanear."),
        ("pt-PT", "Digitalização demasiado grande", "Digitalize menos páginas, apenas as do seu CV.",
         "Digitalização não lida", "Não foi possível ler a digitalização. Digitalize novamente."),
    ])
    func aScanTooLargeOrNotReadHasItsWords(
        language: String, largeTitle: String, largeMessage: String, unreadTitle: String, unreadMessage: String
    ) {
        #expect(Self.text(of: ImportProblemAlert.title(of: .scanTooLarge), in: language) == largeTitle)
        #expect(Self.text(of: ImportProblemAlert.message(of: .scanTooLarge), in: language) == largeMessage)
        #expect(Self.text(of: ImportProblemAlert.title(of: .scanUnreadable), in: language) == unreadTitle)
        #expect(Self.text(of: ImportProblemAlert.message(of: .scanUnreadable), in: language) == unreadMessage)
    }

    @Test("A scan's problems have the scan's words, apart from a PDF's (#167)")
    func aScanHasItsOwnWords() {
        // The test target sees the problems only through the alert, which names their type
        let pdf = [ImportProblemAlert.message(of: .noText), ImportProblemAlert.message(of: .tooManyPages),
                   ImportProblemAlert.message(of: .unreadable), ImportProblemAlert.message(of: .tooLarge)]
        let scan = [ImportProblemAlert.message(of: .scanEmpty), ImportProblemAlert.message(of: .scanTooManyPages),
                    ImportProblemAlert.message(of: .scanFailed), ImportProblemAlert.message(of: .scanTooLarge),
                    ImportProblemAlert.message(of: .scanUnreadable)]

        #expect(Set(scan.map(\.key)).count == scan.count)
        #expect(Set(pdf.map(\.key)).isDisjoint(with: Set(scan.map(\.key))))
    }

    /// The key of each problem's words, for every problem the import gives.
    private func keys<Problem: CaseIterable & Hashable>(
        _ words: @MainActor (Problem) -> LocalizedStringResource
    ) -> [Problem: String] {
        Dictionary(uniqueKeysWithValues: Problem.allCases.map { ($0, words($0).key) })
    }

    /// The picker of LinkedIn's archive tells a file the system could not hand over with the words the picker of a PDF
    /// uses (`fileNotOpened()`), so those words name no PDF (#166).
    @Test("A file the system could not hand over names no PDF, in any language, so that a ZIP's picker says it too",
          arguments: ["de", "en", "es", "es-ES", "fr", "it", "pt", "pt-PT"])
    func aFileNotReadNamesNoPDF(language: String) {
        for words in [ImportProblemAlert.title(of: .fileNotRead), ImportProblemAlert.message(of: .fileNotRead)] {
            let text = Self.text(of: words, in: language)
            #expect(!text.localizedCaseInsensitiveContains("PDF"), "\(language): \(text)")
        }
    }

    private static func text(of words: LocalizedStringResource, in language: String) -> String {
        var words = words
        words.locale = Locale(identifier: language)
        return String(localized: words)
    }
}
