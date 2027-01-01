import PrestoCVPresentation
import SwiftUI

// The words of the ready lines (#720), which the screens call phrases: the view model gives codes and numbers, and only
// the view turns them into words (R13).

extension ReadyLinesAnswer {
    var words: LocalizedStringResource { holds ? "readyLines.answer.yes" : "readyLines.answer.no" }

    /// The coach's own question it answers.
    var questionWords: LocalizedStringResource { LocalizedStringResource(String.LocalizationValue(question)) }

    /// That lines in the CV ask for the qualification the person lacks, and that a skill names it; none for neither.
    var warnings: [LocalizedStringResource] {
        [toCheck > 0 ? "readyLines.answer.toCheck \(toCheck)" : nil,
         skillToCheck.map { skill in "readyLines.answer.skillToCheck \(skill)" }].compactMap(\.self)
    }
}

extension ReadyLinesCard {
    var title: LocalizedStringResource {
        if let offered { "readyLines.card.title \(offered)" } else { "readyLines.card.title.uncounted" }
    }

    /// What to do while none is ticked, then how far the person is.
    var line: LocalizedStringResource {
        switch progress {
        case .noneTicked: "readyLines.card.none"
        case .inTheCV(let taken): "readyLines.card.inTheCV \(taken)"
        case .waiting, .both: progress.words
        }
    }
}

extension ReadyLinesProgress {
    var words: LocalizedStringResource {
        switch self {
        case .noneTicked: Self.taken(0)
        case .inTheCV(let taken): Self.taken(taken)
        case .waiting(let waiting): Self.waits(waiting)
        case .both(let taken, let waiting):
            Self.both(String(localized: Self.taken(taken)), String(localized: Self.waits(waiting)))
        }
    }

    private static func taken(_ count: Int) -> LocalizedStringResource { "readyLines.inTheCV \(count)" }

    private static func waits(_ count: Int) -> LocalizedStringResource { "readyLines.waiting \(count)" }

    private static func both(_ taken: String, _ waiting: String) -> LocalizedStringResource {
        "readyLines.both \(taken) \(waiting)"
    }
}

extension ReadyLinesBarLine {
    var words: LocalizedStringResource {
        switch self {
        case .saving(let status): status.words
        case .progress(let progress): progress.words
        }
    }

    var isBrief: Bool {
        switch self {
        case .saving(let status): status.isBrief
        case .progress: true
        }
    }

    /// The mark in front of the words: the arrows of a save. The numbers have none: a tick beside how many phrases wait
    /// would say that they are done.
    var mark: SaveStatusTitle.Mark? {
        switch self {
        case .saving(let status): status.progress?.mark
        case .progress: nil
        }
    }
}

extension ReadyLinesSection.Kind {
    /// The section of the editor's form its lines go in, whose title and tile it shows.
    var formSection: EditorFormSection {
        switch self {
        case .summary: .summary
        case .experience: .experiences
        case .skills: .skills
        }
    }
}

extension ReadyLineRow {
    var mark: StateMark {
        switch standing {
        case .offered: StateMark.open
        case .waitsForValue: StateMark.waiting
        case .inTheCV: StateMark.taken
        }
    }

    /// The line in parts, each gap with the word that stands in it.
    var parts: [ProposalPart] {
        pieces.flatMap { piece in
            switch piece {
            case .text(let words): [ProposalPart.words(words)]
            case .answer(_, _, let printed): [ProposalPart.words(printed)]
            case .gap(let token, nil): [ProposalPart.gap(gapWord(token))]
            case .gap(let token, let noun?): [ProposalPart.gap(gapWord(token)), .words(" " + noun)]
            }
        }
    }

    /// The line as VoiceOver reads it, each gap by its word.
    var spoken: String {
        parts.map { part in
            switch part {
            case .words(let words), .gap(let words): words
            }
        }
        .joined()
    }

    /// Where a line of a public database comes from; nil for one written for the bank, which the page says once.
    var sourceWords: String? {
        guard let source, !source.isCurated else { return nil }
        let name = String(localized: source.origin.name)
        return source.isMachineTranslated ? String(localized: "readyLines.source.translated \(name)") : name
    }

    /// The lines under the line: where it comes from, then the job it is in when that is not the picked one.
    func notes(otherJob: EntrySummary?) -> [String] {
        [sourceWords, otherJob.map(\.alreadyIn)].compactMap(\.self)
    }

    /// Where the line stands, after its notes: what VoiceOver reads after the line.
    func spokenStanding(otherJob: EntrySummary?) -> String {
        let standing = switch standing {
        case .offered: String(localized: "readyLines.standing.offered")
        case .waitsForValue: String(localized: "readyLines.standing.waiting")
        case .inTheCV: String(localized: "readyLines.standing.inTheCV")
        }
        return (notes(otherJob: otherJob) + [standing]).joined(separator: ", ")
    }

    private func gapWord(_ token: String) -> String {
        let isNumber = fields.first { $0.id == token }?.isNumber == true
        return isNumber ? String(localized: "readyLines.gap.number") : String(localized: "readyLines.gap.other")
    }
}

extension ReadyLineRow.Source.Origin {
    var name: LocalizedStringResource {
        switch self {
        case .esco: "readyLines.source.esco"
        case .onet: "readyLines.source.onet"
        case .rome: "readyLines.source.rome"
        case .noc: "readyLines.source.noc"
        case .nationalCareers: "readyLines.source.nationalCareers"
        case .prestoCV: "readyLines.source.prestoCV"
        }
    }

    /// The database with who publishes it.
    var credit: LocalizedStringResource {
        switch self {
        case .esco: "readyLines.credit.esco"
        case .onet: "readyLines.credit.onet"
        case .rome: "readyLines.credit.rome"
        case .noc: "readyLines.credit.noc"
        case .nationalCareers: "readyLines.source.nationalCareers"
        case .prestoCV: "readyLines.source.prestoCV"
        }
    }
}

extension ReadyLineField {
    /// The question over the field.
    var words: LocalizedStringResource {
        guard let question else { return "readyLines.gap.question" }
        return LocalizedStringResource(String.LocalizationValue(question))
    }
}

extension ReadyLinesJob {
    /// The job's name, or what a job with none is called, and its years where another one reads the same.
    var words: String {
        [name ?? String(localized: "editor.unnamed.experience"), years?.words]
            .compactMap(\.self).joined(separator: " · ")
    }
}

private extension EntrySummary {
    /// That a line is in this job already, named as its row in the editor.
    var alreadyIn: String {
        let names = title.isEmpty ? [String(localized: "editor.unnamed.experience")] : title
        let name = (names + [years?.words].compactMap(\.self)).joined(separator: " · ")
        return String(localized: "readyLines.alreadyIn \(name)")
    }
}

extension ReadyLineProblem {
    /// Why the line did not change, and what to do.
    var words: LocalizedStringResource {
        switch code {
        case .tooLong: "readyLines.problem.tooLong"
        case .blank, .inTheCV, .gone: "readyLines.problem.gone"
        }
    }
}
