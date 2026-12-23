import Testing
import PrestoCVPresentation

/// The card at the top of the editor's form and the page of the personal details it opens (#696): the card shows the
/// name, the job title and the ways to reach the person that hold text; a tap opens the page, and the menu's Rename
/// opens it with the focus asked for in the CV's title.
@MainActor
@Suite("Editor name card and details page")
struct EditorDetailsPageTests {

    @Test("the card shows the name, the job title, the e-mail, the phone and the place, without the spaces around them")
    func cardLines() {
        let editor = Editing().editor(.blank)
        editor.content.fullName = "  Giulia Conti "
        editor.content.professionalTitle = "Pharmacist"
        editor.content.email = "giulia.conti@example.com"
        editor.content.phone = "000 000 0000\n"
        editor.content.location = "Turin"

        let card = editor.nameCard

        #expect(card.name == "Giulia Conti")
        #expect(card.professionalTitle == "Pharmacist")
        #expect(card.contacts == [
            CardContact(kind: .email, text: "giulia.conti@example.com"),
            CardContact(kind: .phone, text: "000 000 0000"),
            CardContact(kind: .location, text: "Turin"),
        ])
    }

    @Test("the card leaves out the website and every line with no text; a blank name is nil, for the placeholder")
    func cardLeavesOutWhatIsEmpty() {
        let editor = Editing().editor(.blank)
        editor.content.fullName = "   "
        editor.content.phone = "000 000 0000"
        editor.content.location = " \n"
        editor.content.website = "example.com"

        let card = editor.nameCard

        #expect(card.name == nil)
        #expect(card.professionalTitle == nil)
        #expect(card.contacts == [CardContact(kind: .phone, text: "000 000 0000")])
    }

    @Test("VoiceOver reads the card's lines in order, with the placeholder for a blank name")
    func spokenCard() {
        let editor = Editing().editor(.blank)
        #expect(editor.nameCard.spoken(placeholder: "Your name") == "Your name")

        editor.content.fullName = "Giulia Conti"
        editor.content.professionalTitle = "Pharmacist"
        editor.content.location = "Turin"
        #expect(editor.nameCard.spoken(placeholder: "Your name") == "Giulia Conti, Pharmacist, Turin")
    }

    @Test("the card opens the details page, and Back closes it")
    func openAndClose() {
        let editor = Editing().editor(.blank)
        #expect(!editor.isDetailsOpen)

        editor.openDetails()
        #expect(editor.isDetailsOpen)
        #expect(editor.fieldToFocus == nil, "a tap on the card asks for no field")

        editor.closeDetails()
        #expect(!editor.isDetailsOpen)
    }

    @Test("Rename opens the details page and asks for the focus in the title field")
    func renameOpensTheDetails() {
        let editor = Editing().editor(.blank)

        editor.perform(.rename)

        #expect(editor.isDetailsOpen)
        #expect(editor.fieldToFocus == .title)
    }

    @Test("closing the page drops a focus it was asked for and never gave")
    func closingDropsTheFocus() {
        let editor = Editing().editor(.blank)
        editor.perform(.rename)

        editor.closeDetails()

        #expect(editor.fieldToFocus == nil)
    }

    @Test("the details page stays open on a wide screen and a narrow one, as the screen changes")
    func notTiedToTheWidth() {
        let editor = Editing().editor(.blank)
        editor.layoutChanged(isNarrow: true)
        editor.openDetails()

        editor.layoutChanged(isNarrow: false)
        #expect(editor.isDetailsOpen, "an iPad shows the page in the detail's stack too")
        editor.layoutChanged(isNarrow: true)
        #expect(editor.isDetailsOpen)
    }

    @Test("a page stands over the form while the details are open, and no more once they close")
    func detailsPageCountsAsAPage() {
        let editor = Editing().editor(.blank)
        #expect(!editor.showsAPage)

        editor.openDetails()
        #expect(editor.showsAPage)

        editor.closeDetails()
        #expect(!editor.showsAPage)
    }

    @Test("the stack holds the details page while it is open, and Back out of it closes the page with its focus")
    func detailsInTheStack() {
        let editor = Editing().editor(.blank)
        #expect(editor.pages.isEmpty)

        editor.perform(.rename)
        #expect(editor.pages == [.details])
        editor.pagesChanged(to: [.details])
        #expect(editor.isDetailsOpen, "a write of the page that is there changes nothing")
        #expect(editor.fieldToFocus == .title)

        editor.pagesChanged(to: [])
        #expect(editor.pages.isEmpty)
        #expect(!editor.isDetailsOpen)
        #expect(editor.fieldToFocus == nil)
    }
}
