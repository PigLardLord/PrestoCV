import PrestoCVPresentation
import SwiftUI

/// The look and the words of each section of the editor's form (#696): its title, the symbol and the colour of its
/// header's tile, and the words VoiceOver reads for its count (R13).
extension EditorFormSection {
    var title: LocalizedStringResource {
        switch self {
        case .summary: "editor.section.summary"
        case .experiences: "editor.section.experience"
        case .education: "editor.section.education"
        case .skills: "editor.section.skills"
        case .languages: "editor.section.languages"
        case .certifications: "editor.section.certifications"
        case .profiles: "editor.section.profiles"
        case .interests: "editor.section.interests"
        }
    }

    var symbol: Symbol {
        switch self {
        case .summary: Symbol.summarySection
        case .experiences: Symbol.experienceSection
        case .education: Symbol.educationSection
        case .skills: Symbol.skillsSection
        case .languages: Symbol.languagesSection
        case .certifications: Symbol.certificationsSection
        case .profiles: Symbol.profilesSection
        case .interests: Symbol.interestsSection
        }
    }

    /// The header of the section, with the count the editor gives: none for the summary and for a section with no row.
    @MainActor
    func header(count: Int?) -> TiledSectionHeader {
        TiledSectionHeader(title, symbol: symbol, colour: hue.tile, count: count.map { ($0, Self.countWords($0)) })
    }

    /// The header of the section in the page of the phrases (#720), with how many of them are taken.
    @MainActor
    func header(taken: Int, of total: Int) -> TiledSectionHeader {
        TiledSectionHeader(
            title, symbol: symbol, colour: hue.tile, taken: "readyLines.section.taken \(taken) \(total)",
            spoken: "readyLines.section.taken.spoken \(taken) \(total)")
    }

    /// The count in words, as VoiceOver reads it: "5 entries".
    private static func countWords(_ count: Int) -> LocalizedStringResource {
        "editor.section.count \(count)"
    }
}

extension SectionHue {
    /// The colour of the tile.
    var tile: TileColour {
        switch self {
        case .iris: TileColour.iris
        case .azure: TileColour.azure
        case .orange: TileColour.orange
        case .violet: TileColour.violet
        case .green: TileColour.green
        case .mint: TileColour.mint
        case .pink: TileColour.pink
        case .cyan: TileColour.cyan
        }
    }
}

extension ContactKind {
    /// The symbol in front of the line of a way to reach the person.
    var symbol: Symbol {
        switch self {
        case .email: Symbol.email
        case .phone: Symbol.phone
        case .location: Symbol.location
        }
    }
}
