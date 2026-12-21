import SwiftUI

/// A small picture of a CV's page: the top of its design drawn as bars and lines in the colours of the CV's palette, so
/// that a CV can be told from another at a glance (#694). It is a sketch drawn in SwiftUI, never a render of the PDF, so
/// that a list of many CVs draws at once and keeps nothing. Before the look is known it is an outline with grey lines
/// on the ground of the row. VoiceOver skips it: the row's words say the CV's name and its design.
struct CVPageThumbnail: View {
    private let look: PageLook?
    private let size: PageThumbnailSize

    init(_ look: PageLook?, size: PageThumbnailSize) {
        self.look = look
        self.size = size
    }

    var body: some View {
        Canvas { context, area in
            PageSketchDrawing(look: look, area: area).draw(in: &context)
        }
        .frame(width: size.width, height: size.width / PageShape.a4)
        .background(look?.palette.page ?? Color.clear)
        .clipShape(.rect(cornerRadius: CornerRadius.page))
        .overlay {
            RoundedRectangle(cornerRadius: CornerRadius.page)
                .strokeBorder(.secondary, lineWidth: PageSketchMeasure.outline)
        }
        .accessibilityHidden(true)
    }
}

/// What a page is drawn with: the sketch of its design and the colours of its palette.
struct PageLook: Hashable {
    let sketch: PageSketch
    let palette: PagePalette
}

/// The two colours of a CV's own palette, content of the CV and not a role of the app: the ink of its headings and
/// rules, and its page. `Colours.swift` builds them from the red, green and blue the CV's palette gives.
struct PagePalette: Hashable {
    let ink: Color
    let page: Color
}

/// How a design lays out the top of its page, drawn small. A case lands with its design.
enum PageSketch: CaseIterable {
    /// The name at the leading side in the ink, a grey line under it, then a rule in the ink
    case professional
    /// A band of the ink across the top, with the name in it in the colour of the page
    case modern
    /// The name centred, a thin grey rule under it
    case minimal
    /// The name and its line, with no rule under them
    case compact
    /// Lines of text with no heading of its own: a design the app does not draw
    case plain
}

/// How large a page is drawn: its width, and its height by the shape of an A4 page.
enum PageThumbnailSize: CaseIterable {
    /// Beside the words of a row
    case small
    /// In the card of the CV saved last
    case card
    /// The page of the one CV, in the middle of the screen
    case large

    fileprivate var width: CGFloat {
        switch self {
        case .small: PageSketchMeasure.smallWidth
        case .card: PageSketchMeasure.cardWidth
        case .large: PageSketchMeasure.largeWidth
        }
    }
}

/// The measures of a sketch, as shares of the page's width or height, so that every size draws the same page.
private enum PageSketchMeasure {
    static let smallWidth: CGFloat = 40
    static let cardWidth: CGFloat = 96
    static let largeWidth: CGFloat = 180
    /// The line around the page
    static let outline: CGFloat = 0.5
    /// The side margins, of the width
    static let margin: CGFloat = 0.13
    /// The space above the first piece, of the height
    static let top: CGFloat = 0.1
    /// The space between two lines, of the height
    static let gap: CGFloat = 0.03
    /// The space above a heading of a section, of the height
    static let sectionGap: CGFloat = 0.06
    /// The height of the name, of a line of text, of a heading and of a rule, of the height
    static let name: CGFloat = 0.065
    static let text: CGFloat = 0.028
    static let heading: CGFloat = 0.036
    static let rule: CGFloat = 0.02
    static let thinRule: CGFloat = 0.008
    /// The height of the band of the modern design, of the height
    static let band: CGFloat = 0.25
    /// The width of the name, of its line, and of a heading, of the width between the margins
    static let nameWidth: CGFloat = 0.72
    static let subtitleWidth: CGFloat = 0.46
    static let headingWidth: CGFloat = 0.38
    /// The widths of the lines of a section, of the width between the margins
    static let lineWidths: [CGFloat] = [1, 0.86, 1, 0.64]
    /// How strong the ink is in a line of text, and in the line under the name
    static let textInk: Double = 0.16
    static let subtitleInk: Double = 0.4
    /// Half of a length: the middle of a bar, the round end of a bar
    static let half: CGFloat = 0.5
}

/// Draws a sketch on a canvas: each piece a rounded bar, from the top down.
private struct PageSketchDrawing {
    let look: PageLook?
    let area: CGSize

    private typealias M = PageSketchMeasure

    private var left: CGFloat { area.width * M.margin }
    private var span: CGFloat { area.width - left - left }

    func draw(in context: inout GraphicsContext) {
        var y = area.height * M.top
        switch look?.sketch ?? .plain {
        case .professional:
            bar(&context, y: &y, height: M.name, width: M.nameWidth, ink: .heading)
            bar(&context, y: &y, height: M.text, width: M.subtitleWidth, ink: .subtitle)
            bar(&context, y: &y, height: M.rule, width: 1, ink: .heading)
        case .modern:
            context.fill(Path(CGRect(x: 0, y: 0, width: area.width, height: area.height * M.band)), with: ink(.heading))
            bar(&context, y: &y, height: M.name, width: M.nameWidth, ink: .onBand)
            bar(&context, y: &y, height: M.text, width: M.subtitleWidth, ink: .onBand)
            y = area.height * (M.band + M.gap)
        case .minimal:
            bar(&context, y: &y, height: M.name, width: M.nameWidth, ink: .heading, centred: true)
            bar(&context, y: &y, height: M.text, width: M.subtitleWidth, ink: .subtitle, centred: true)
            bar(&context, y: &y, height: M.thinRule, width: 1, ink: .text)
        case .compact:
            bar(&context, y: &y, height: M.name, width: M.nameWidth, ink: .heading)
            bar(&context, y: &y, height: M.text, width: M.subtitleWidth, ink: .subtitle)
        case .plain:
            break
        }
        while y < area.height {
            y += area.height * M.sectionGap
            bar(&context, y: &y, height: M.heading, width: M.headingWidth, ink: .heading)
            for width in M.lineWidths { bar(&context, y: &y, height: M.text, width: width, ink: .text) }
        }
    }

    /// One bar `height` tall (a share of the page's height), `width` wide (a share of the width between the margins),
    /// at `y`, which moves below it and the gap.
    private func bar(
        _ context: inout GraphicsContext, y: inout CGFloat, height: CGFloat, width: CGFloat, ink: Ink, centred: Bool = false
    ) {
        let tall = area.height * height
        let wide = span * width
        let x = centred ? (area.width - wide) * M.half : left
        let rect = CGRect(x: x, y: y, width: wide, height: tall)
        context.fill(Path(roundedRect: rect, cornerRadius: tall * M.half), with: self.ink(ink))
        y += tall + area.height * M.gap
    }

    private enum Ink {
        case heading
        case subtitle
        case text
        case onBand
    }

    private func ink(_ ink: Ink) -> GraphicsContext.Shading {
        guard let palette = look?.palette else {
            return ink == .text ? .style(HierarchicalShapeStyle.quaternary) : .style(HierarchicalShapeStyle.tertiary)
        }
        switch ink {
        case .heading: return .color(palette.ink)
        case .subtitle: return .color(palette.ink.opacity(M.subtitleInk))
        case .text: return .color(palette.ink.opacity(M.textInk))
        case .onBand: return .color(palette.page)
        }
    }
}
