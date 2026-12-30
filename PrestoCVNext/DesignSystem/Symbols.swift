import SwiftUI

/// What a symbol says in the app. A screen names a role, and the name of the system's symbol is written once, in
/// `name`: the symbol family of `LookValuesTests` refuses a symbol name anywhere else. Two roles may show the same
/// symbol today and part later. A role lands here with its first user; a unit test loads every role's symbol
/// (`SymbolTests`).
enum Symbol: CaseIterable, Sendable {
    /// Adds a CV
    case add
    /// The sign of a row that adds an entry to a section
    case addEntry
    /// Something went wrong, or a part without which the thing does not work is missing
    case alert
    /// Something a reader would look for is missing
    case advice
    /// It works, and a part is missing: the mark of a CV whose import left details out, the tile of a warning
    case caution
    /// A value to check, in front of its row in the import's review
    case toCheck
    /// A fact to know, with nothing wrong, such as the tile of a notice that informs
    case information
    /// A piece of work went through
    case done
    /// The badge on the chosen tile of a group
    case selectedBadge
    /// The button of a bar that closes a sheet whose work is done
    case confirm
    /// What was copied, on the button that copied it
    case copied
    /// The chosen row of a list of choices
    case selected
    /// The button of a bar that closes a sheet
    case close
    /// Hands a file to the system's share sheet
    case share
    /// Opens the export of the CV
    case export
    /// Removes what the person made
    case delete
    /// Copies a text
    case copy
    /// Makes a copy of a CV
    case duplicate
    /// Changes a name
    case rename
    /// Opens a CV to change it
    case edit
    /// Moves a row up
    case moveUp
    /// Moves a row down
    case moveDown
    /// A CV that is no longer there
    case missingDocument
    /// A CV
    case document
    /// A file to choose, such as a PDF
    case file
    /// A data archive to choose, such as LinkedIn's ZIP of a profile
    case archive
    /// The page of a design that has no picture
    case samplePage
    /// The fonts the design sets a CV in, among the font schemes of the look
    case designsFonts
    /// Scans a printed CV with the camera
    case scan
    /// Brings in the person's own CV, pasted or from a file
    case importCV
    /// An example CV
    case example
    /// A new, blank CV
    case newDocument
    /// The coach, which asks the person about their work
    case coach
    /// Sends the answer written under a chat
    case send
    /// The field that searches a list
    case search
    /// Empties that field
    case clearSearch
    /// The summary, at the head of its section of the editor
    case summarySection
    /// The jobs, at the head of their section of the editor
    case experienceSection
    /// The studies, at the head of their section of the editor
    case educationSection
    /// The skills, at the head of their section of the editor
    case skillsSection
    /// The languages, at the head of their section of the editor
    case languagesSection
    /// The certifications, at the head of their section of the editor
    case certificationsSection
    /// The profiles on the web, at the head of their section of the editor
    case profilesSection
    /// The interests, at the head of their section of the editor
    case interestsSection
    /// An e-mail address, in front of its line
    case email
    /// A phone number, in front of its line
    case phone
    /// A place, in front of its line
    case location
    /// The place where the preview of the PDF will show
    case preview
    /// Shows content on the whole screen
    case expand
    /// A row that leaves the app
    case opensOutside
    /// Opens the settings
    case settings
    /// Opens the menu of a screen's other actions
    case moreActions
    /// Turns on the moving and the deleting of rows
    case reorder
    /// A save under way
    case saving
    /// A row that opens a page
    case opensPage
    /// A row that shows more rows of its list
    case showsMore
    /// A row that opens a menu, after the value it carries: the arrows the system draws there
    case opensMenu
    /// Something the person can take, and has not
    case notTaken
    /// Something the person chose, which waits for a value of theirs
    case waits
    /// Undoes the last change
    case undo
    /// Phrases written for the person's trade, ready to take
    case readyPhrases
    /// The corrections proposed on the person's own texts (#993)
    case corrections
    /// Changes a proposed text before it is used
    case changeText
    /// The language a text is written in, such as the headings of the PDF
    case language
    /// Writes to the support
    case support
    /// Supports the app with a tip
    case tips
    /// The privacy policy
    case privacy
    /// The licences of the app's open-source parts
    case licences
    /// The app's source code
    case sourceCode
    /// The app's own diagnostics, in TestFlight builds
    case diagnostics
    /// The small tip
    case smallTip
    /// The medium tip
    case mediumTip
    /// The large tip
    case largeTip

    /// The name of the system's symbol.
    var name: String {
        switch self {
        case .add: "plus"
        case .addEntry: "plus.circle.fill"
        case .alert: "exclamationmark.triangle"
        case .advice: "exclamationmark.circle"
        case .caution: "exclamationmark.circle"
        case .toCheck: "exclamationmark.circle.fill"
        case .information: "info.circle.fill"
        case .done: "checkmark.circle.fill"
        case .selectedBadge: "checkmark.circle.fill"
        case .confirm: "checkmark"
        case .copied: "checkmark"
        case .selected: "checkmark"
        case .close: "xmark"
        case .share: "square.and.arrow.up"
        case .export: "square.and.arrow.up"
        case .delete: "trash"
        case .copy: "doc.on.doc"
        case .duplicate: "plus.square.on.square"
        case .rename: "pencil"
        case .edit: "square.and.pencil"
        case .moveUp: "arrow.up"
        case .moveDown: "arrow.down"
        case .missingDocument: "doc.questionmark"
        case .document: "doc.text"
        case .file: "doc"
        case .archive: "doc.zipper"
        case .samplePage: "doc"
        case .designsFonts: "doc.richtext"
        case .scan: "doc.viewfinder"
        case .importCV: "doc.on.clipboard"
        case .example: "doc.richtext"
        case .newDocument: "doc.badge.plus"
        case .coach: "text.bubble.fill"
        case .send: "arrow.up"
        case .search: "magnifyingglass"
        case .clearSearch: "xmark.circle.fill"
        case .summarySection: "text.alignleft"
        case .experienceSection: "briefcase.fill"
        case .educationSection: "graduationcap.fill"
        case .skillsSection: "star.fill"
        case .languagesSection: "character.bubble.fill"
        case .certificationsSection: "rosette"
        case .profilesSection: "link"
        case .interestsSection: "puzzlepiece.fill"
        case .email: "envelope.fill"
        case .phone: "phone.fill"
        case .location: "mappin.and.ellipse"
        case .preview: "doc.text.magnifyingglass"
        case .expand: "arrow.up.left.and.arrow.down.right"
        case .opensOutside: "arrow.up.right"
        case .settings: "gearshape"
        case .moreActions: "ellipsis"
        case .reorder: "arrow.up.arrow.down"
        case .saving: "arrow.triangle.2.circlepath"
        case .opensPage: "chevron.right"
        case .showsMore: "chevron.down"
        case .opensMenu: "chevron.up.chevron.down"
        case .notTaken: "circle"
        case .waits: "circle.dashed"
        case .undo: "arrow.uturn.backward"
        case .readyPhrases: "checklist"
        case .corrections: "text.badge.checkmark"
        case .changeText: "pencil"
        case .language: "globe"
        case .support: "envelope.fill"
        case .tips: "heart.fill"
        case .privacy: "hand.raised.fill"
        case .licences: "doc.text.fill"
        case .sourceCode: "chevron.left.forwardslash.chevron.right"
        case .diagnostics: "stethoscope"
        case .smallTip: "cup.and.saucer.fill"
        case .mediumTip: "gift.fill"
        case .largeTip: "star.fill"
        }
    }
}

extension Image {
    /// The system's symbol of a role.
    init(symbol: Symbol) {
        self.init(systemName: symbol.name)
    }
}

extension Label where Title == Text, Icon == Image {
    /// A label with a key of the string catalog and the symbol of a role.
    init(_ title: LocalizedStringKey, symbol: Symbol) {
        self.init(title, systemImage: symbol.name)
    }

    /// A label with a text made by the caller and the symbol of a role.
    init(_ title: Text, symbol: Symbol) {
        self.init {
            title
        } icon: {
            Image(symbol: symbol)
        }
    }
}

extension Button where Label == SwiftUI.Label<Text, Image> {
    /// A button the system draws with a title and the symbol of a role, as in a menu or a swipe action.
    init(_ title: LocalizedStringKey, symbol: Symbol, action: @escaping () -> Void) {
        self.init(title, systemImage: symbol.name, action: action)
    }

    /// The same, with a role of the system, such as the one that removes.
    init(_ title: LocalizedStringKey, symbol: Symbol, role: ButtonRole, action: @escaping () -> Void) {
        self.init(title, systemImage: symbol.name, role: role, action: action)
    }
}
