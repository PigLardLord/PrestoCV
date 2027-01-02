import SwiftUI

/// What a look card shows above its name: the part of the look it chooses, drawn with its sample. The sample is content
/// of the CV, drawn as the PDF prints it: a design's page, a palette's colours, a font scheme's face.
enum LookCardSample {
    /// A design: its page, from its picture; a plain page when it has none
    case page(Image?)
    /// A palette: a circle of its colours. One colour fills it; two split it, as the design's own does with its main
    /// colour and its ground; none leave it empty, for a palette the app cannot draw
    case colours([SampleColour])
    /// A font scheme: the letters "Aa" in its face
    case letters(SampleTypeface)
    /// A choice drawn as a symbol at the size of the letters, such as the design's own fonts
    case symbol(Symbol)
}

/// A colour of a palette, as its red, green and blue from 0 to 1: content of the CV, drawn as the PDF prints it.
struct SampleColour: Equatable {
    let red: Double
    let green: Double
    let blue: Double
}

/// The face of a font scheme's sample.
enum SampleTypeface {
    /// The system's face
    case system
    /// A face with serifs
    case serif
    /// A rounded face
    case rounded
    /// Avenir Next, which every system the app runs on holds
    case avenir
}

/// One choice of the look of the PDF (#699): its sample, its name under it, and a ring with a tick when it is the one
/// the PDF is made with. A colour shows no name: its circle is the choice, and VoiceOver reads the name. At the
/// accessibility text sizes the card is a row instead, the sample beside the name and the tick at the end, so the name
/// has the whole width. The whole card takes the tap, it is at least a tap target tall, VoiceOver reads its name with
/// the selected trait when it is chosen, and it skips the sample. The words and the identifier stay with the caller;
/// what the tap does is the caller's.
struct LookCard: View {
    /// The size of the letters of a font scheme's sample at the default text size; they grow with the text
    private static let lettersAtTheDefaultSize: CGFloat = 24
    /// The hairline around a small page and around a colour's circle
    private static let pageEdge: CGFloat = 0.5

    private let name: LocalizedStringResource
    private let sample: LookCardSample
    private let isChosen: Bool
    private let action: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .title2) private var letterSize = LookCard.lettersAtTheDefaultSize

    init(_ name: LocalizedStringResource, sample: LookCardSample, isChosen: Bool, action: @escaping () -> Void) {
        self.name = name
        self.sample = sample
        self.isChosen = isChosen
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            label
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    @ViewBuilder
    private var label: some View {
        if textSize.isAccessibilitySize {
            HStack(spacing: Spacing.medium) {
                ringed
                    .frame(width: LookThumbnail.width)
                WholeWordsText(name)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isChosen {
                    Image(symbol: .selected)
                        .foregroundStyle(.tint)
                }
            }
            .frame(minHeight: TapTarget.minimumHeight)
            .contentShape(Rectangle())
        } else {
            VStack(spacing: Spacing.small) {
                ringed
                if showsName {
                    WholeWordsText(name)
                        .font(.note)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(minWidth: showsName ? LookTile.minimumWidth(at: textSize) : nil, minHeight: TapTarget.minimumHeight)
            .contentShape(Rectangle())
        }
    }

    /// A colour is its circle alone; the other samples show their name under them
    private var showsName: Bool {
        if case .colours = sample { false } else { true }
    }

    /// The sample, with room for the ring around it, and the ring and the tick when the card is chosen
    private var ringed: some View {
        drawing
            .accessibilityHidden(true)
            .padding(SelectionRing.outset)
            .overlay {
                if isChosen {
                    RoundedRectangle(cornerRadius: ringRadius)
                        .strokeBorder(.tint, lineWidth: SelectionRing.width)
                }
            }
            .overlay(alignment: .topTrailing) {
                if isChosen && !textSize.isAccessibilitySize {
                    Image(symbol: .selectedBadge)
                        .foregroundStyle(.tileSymbol, Color.filledControl)
                        .accessibilityHidden(true)
                }
            }
    }

    /// A colour's ring is round, as its sample; the others follow the corners of a box
    private var ringRadius: CGFloat {
        if case .colours = sample { Swatch.ringRadius } else { CornerRadius.box }
    }

    @ViewBuilder
    private var drawing: some View {
        switch sample {
        case .page(let picture): page(picture)
        case .colours(let colours): circle(of: colours)
        case .letters(let face): inLetters(of: face, Text(verbatim: "Aa"))
        case .symbol(let symbol): inLetters(of: .system, Image(symbol: symbol))
        }
    }

    /// A page in the shape of A4: the design's picture on the white of a page, or a plain page with the symbol of a page
    /// when there is none
    @ViewBuilder
    private func page(_ picture: Image?) -> some View {
        let shape = RoundedRectangle(cornerRadius: CornerRadius.page)
        Group {
            if let picture {
                picture
                    .resizable()
                    .scaledToFit()
                    .background(.paper)
            } else {
                shape
                    .fill(.background.secondary)
                    .overlay {
                        Image(symbol: .samplePage)
                            .foregroundStyle(Color.secondary)
                    }
            }
        }
        .clipShape(shape)
        .overlay {
            shape
                .strokeBorder(Color.secondary, lineWidth: Self.pageEdge)
        }
        .aspectRatio(PageShape.a4, contentMode: .fit)
        .frame(width: textSize.isAccessibilitySize ? nil : LookTile.pageWidth)
    }

    /// A circle of a palette's colours, side by side; an empty circle when there are none
    private func circle(of colours: [SampleColour]) -> some View {
        HStack(spacing: 0) {
            ForEach(colours.indices, id: \.self) { index in
                Rectangle()
                    .fill(Self.color(colours[index]))
            }
        }
        .frame(width: Swatch.diameter, height: Swatch.diameter)
        .clipShape(Circle())
        .overlay {
            Circle()
                .strokeBorder(Color.secondary, lineWidth: Self.pageEdge)
        }
    }

    private static func color(_ rgb: SampleColour) -> Color {
        Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    /// The letters, or a symbol, in the face of a font scheme, at a size that follows the person's text size
    private func inLetters(of face: SampleTypeface, _ content: some View) -> some View {
        content
            .font(Self.font(of: face, size: letterSize))
            .frame(minWidth: Swatch.diameter, minHeight: Swatch.diameter)
    }

    private static func font(of face: SampleTypeface, size: CGFloat) -> Font {
        switch face {
        case .system: .system(size: size, weight: .semibold)
        case .serif: .system(size: size, weight: .semibold, design: .serif)
        case .rounded: .system(size: size, weight: .semibold, design: .rounded)
        case .avenir: .custom("Avenir Next", fixedSize: size).weight(.semibold)
        }
    }
}
