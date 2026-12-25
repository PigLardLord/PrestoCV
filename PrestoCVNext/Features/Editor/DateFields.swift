import PrestoCVPresentation
import SwiftUI

/// The period of a job or a study, as rows: its start, whether it goes on, and its end, which shows only while it does
/// not and comes and goes with a short motion. A note under them says why the period is not stored, once the editor names
/// a problem; VoiceOver reads the note with each of its controls. Its identifiers are the field's, followed by `.start`,
/// `.current` and `.end`: a date's month menu is a button and its year a text field, under the identifier of the date.
struct PeriodField: View {
    @Binding var period: PeriodParts
    let field: EditorField
    /// What the switch says: a job and a study go on in different words.
    let current: LocalizedStringResource
    let problem: FieldProblem.Code?
    let row: RowID
    let focus: FieldFocus<RowFocus>
    /// Told after the person picks a month: the pick is their last word on that date.
    let picked: () -> Void

    var body: some View {
        let note = noteWords(of: problem, field: field)
        Group {
            DateRow(
                "editor.period.start", date: $period.start, month: "editor.period.startMonth",
                year: "editor.period.startYear", field: field, part: .start, focus: focus,
                name: RowFocus(row: row, field: field), picked: picked
            )
            SwitchRow(isOn: $period.isCurrent) { Text(current) }
                .accessibilityIdentifier("editor.field.\(field).current")
            if period.asksForEnd {
                DateRow(
                    "editor.period.end", date: $period.end, month: "editor.period.endMonth",
                    year: "editor.period.endYear", field: field, part: .end, focus: focus,
                    name: RowFocus(row: row, field: field, isEnd: true), picked: picked
                )
            }
            if let note {
                FieldNote(note)
            }
        }
        .groupNote(note)
        .motion(.quick, value: period.asksForEnd)
    }
}

/// The date a certification was issued, as a row, with the note under it once the editor names a problem. Its
/// identifier is the field's: the month menu is a button and the year a text field.
struct IssuedField: View {
    @Binding var date: DateParts
    let problem: FieldProblem.Code?
    let row: RowID
    let focus: FieldFocus<RowFocus>
    /// Told after the person picks a month: the pick is their last word on that date.
    let picked: () -> Void

    var body: some View {
        let note = noteWords(of: problem, field: .certificationIssued)
        Group {
            DateRow(
                "editor.field.issued", date: $date, month: "editor.field.month", year: "editor.field.year",
                field: .certificationIssued, part: .whole, focus: focus,
                name: RowFocus(row: row, field: .certificationIssued), picked: picked
            )
            if let note {
                FieldNote(note)
            }
        }
        .groupNote(note)
    }
}

/// Which date of a field a row shows, for its identifier.
private enum DatePart {
    /// The start of a period
    case start
    /// The end of a period
    case end
    /// The field's only date
    case whole
}

/// A date as one row: its name at the leading edge, and at the trailing side a menu of the months, "no month" first, and
/// the year, typed on the number pad, both in grey, the person's own words. The months are named in the person's
/// language, in the Gregorian calendar the CV keeps; month and year stand in the order of the person's locale. At the
/// accessibility sizes the components put the month and the year under the name, one under the other. The name is for
/// the eye: the month and the year carry it for VoiceOver ("Start month", "Start year").
private struct DateRow: View {
    let rowName: LocalizedStringResource
    @Binding var date: DateParts
    let month: LocalizedStringResource
    let year: LocalizedStringResource
    let field: EditorField
    let part: DatePart
    let focus: FieldFocus<RowFocus>
    let name: RowFocus
    /// Told after the person picks a month, never when the editor changes the date itself.
    let picked: () -> Void
    @Environment(\.locale) private var locale

    init(
        _ rowName: LocalizedStringResource, date: Binding<DateParts>, month: LocalizedStringResource,
        year: LocalizedStringResource, field: EditorField, part: DatePart, focus: FieldFocus<RowFocus>, name: RowFocus,
        picked: @escaping () -> Void
    ) {
        self.rowName = rowName
        _date = date
        self.month = month
        self.year = year
        self.field = field
        self.part = part
        self.focus = focus
        self.name = name
        self.picked = picked
    }

    var body: some View {
        NameAndValue {
            Text(rowName)
                .accessibilityHidden(true)
        } value: {
            identified
        }
        // The review of an import leads to the start of a period, never to its end
        .takesReviewed(field, row: part == .end ? nil : name.row) { focus.take(name) }
        .id(name)
    }

    /// The month and the year under the identifier of the date, which stays off the name.
    @ViewBuilder
    private var identified: some View {
        switch part {
        case .start: monthAndYear.accessibilityIdentifier("editor.field.\(field).start")
        case .end: monthAndYear.accessibilityIdentifier("editor.field.\(field).end")
        case .whole: monthAndYear.accessibilityIdentifier("editor.field.\(field)")
        }
    }

    private var monthAndYear: some View {
        SideBySide(.rowParts) {
            if MonthOrder.monthBeforeYear(in: locale) {
                monthMenu
                yearField
            } else {
                yearField
                monthMenu
            }
        }
    }

    /// The month in grey: the row's name says what it is, so the menu shows only its value.
    private var monthMenu: some View {
        ValueMenu(name: month, selection: pickedMonth, form: .valueAlone) {
            Text("editor.date.noMonth").tag(Int?.none)
            ForEach(EditorChoices.months, id: \.self) { number in
                Text(verbatim: monthNames[number - 1]).tag(Int?.some(number))
            }
        }
    }

    /// The month as the person picks it: the menu closes on the pick, so the pick leaves the date, and the editor may name
    /// a problem with it.
    private var pickedMonth: Binding<Int?> {
        Binding {
            date.month
        } set: { month in
            date.month = month
            picked()
        }
    }

    private var yearField: some View {
        LabeledField(rowValue: year, prompt: "editor.field.year", text: $date.year, focus: focus, as: name)
            .fieldInput(.year)
    }

    /// The names of the months, January first, in the person's language.
    private var monthNames: [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar.standaloneMonthSymbols
    }
}

/// The words of the note under a field for the problem the editor names with its text (R13); nil when it names none.
/// The field decides what `unreadable` says it needs to be read.
func noteWords(of problem: FieldProblem.Code?, field: EditorField) -> LocalizedStringResource? {
    problem.map { words(of: $0, field: field) }
}

/// The words of a problem told by itself, which are those of its note (VoiceOver does not read the note then).
func noteWords(of problem: FieldProblem) -> LocalizedStringResource {
    words(of: problem.code, field: problem.field)
}

private func words(of code: FieldProblem.Code, field: EditorField) -> LocalizedStringResource {
    switch code {
    case .unreadable: unreadableNote(of: field)
    case .endBeforeStart: "editor.note.endBeforeStart"
    }
}

private func unreadableNote(of field: EditorField) -> LocalizedStringResource {
    switch field {
    case .email: "editor.note.email"
    case .phone: "editor.note.phone"
    case .website: "editor.note.website"
    case .experiencePeriod, .educationPeriod: "editor.note.period"
    case .certificationIssued: "editor.note.issued"
    default: "editor.note.link"
    }
}

private extension View {
    /// The note of a group of controls, which VoiceOver reads with each of them as custom content of high importance (see
    /// `LabeledField`). The group is no element of its own, so SwiftUI gives the note to each control; it has a key of its
    /// own, so that the empty note of the year's field does not take its place.
    func groupNote(_ note: LocalizedStringResource?) -> some View {
        accessibilityCustomContent(
            AccessibilityCustomContentKey("field.note", id: "field.groupNote"), note.map { Text($0) }, importance: .high
        )
    }
}
