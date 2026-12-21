import SwiftUI

/// The welcome of the first run and the ways to start under it. The welcome stands on the deep green of the brand
/// (`brand`), with three small CV covers that open like a fan once (`Motion.fan`; with Reduce Motion they are open from
/// the start), then the caller's title and line in white. The header keeps whether they opened, so they stay open when
/// the layout comes back from its dense form. The caller gives the welcome's words and the ways to start;
/// the identifiers stay with the caller.
///
/// At the accessibility text sizes and in compact height, an iPhone on its side, the ways to start come first and the
/// welcome follows them without its covers, so that each way can be tapped without scrolling past the welcome. The ways
/// keep their place in the stack whatever the density, so that turning the iPhone does not close a sheet they opened;
/// the welcome moves around them. The covers are decoration: VoiceOver skips them.
struct FirstRunHeader<Welcome: View, Choices: View>: View {
    private let welcome: Welcome
    private let choices: Choices
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// Whether the covers opened: kept here, outside the branch that shows them, so that they open once.
    @State private var coversOpen = false

    init(@ViewBuilder welcome: () -> Welcome, @ViewBuilder choices: () -> Choices) {
        self.welcome = welcome()
        self.choices = choices()
    }

    var body: some View {
        let choicesFirst = textSize.isAccessibilitySize || verticalSizeClass == .compact
        VStack(spacing: choicesFirst ? Spacing.medium : Spacing.large) {
            if !choicesFirst {
                ground(showingCovers: true)
            }
            choices
            if choicesFirst {
                ground(showingCovers: false)
            }
        }
    }

    /// The welcome on the brand's green, its words in white.
    private func ground(showingCovers: Bool) -> some View {
        VStack(spacing: Spacing.medium) {
            if showingCovers {
                FannedCovers(isOpen: $coversOpen)
            }
            VStack(spacing: Spacing.small) {
                welcome
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.tileSymbol)
        }
        .padding(Spacing.large)
        .frame(maxWidth: .infinity)
        .background(Color.brand, in: .rect(cornerRadius: CornerRadius.card, style: .continuous))
    }
}

/// Three CV covers in the colours of the tiles: they lie on one another, and open like a fan when they first appear.
private struct FannedCovers: View {
    @Binding var isOpen: Bool

    /// How far each side cover turns, in degrees, and how far it moves from the middle one
    private static let tilt = 10.0
    private static let spread: CGFloat = 56

    var body: some View {
        ZStack {
            CoverPage(colour: TileColour.orange)
                .rotationEffect(.degrees(isOpen ? -Self.tilt : 0))
                .offset(x: isOpen ? -Self.spread : 0)
            CoverPage(colour: TileColour.azure)
                .rotationEffect(.degrees(isOpen ? Self.tilt : 0))
                .offset(x: isOpen ? Self.spread : 0)
            CoverPage(colour: TileColour.accent)
        }
        .motion(.fan, value: isOpen)
        .onAppear { isOpen = true }
        .accessibilityHidden(true)
    }
}

/// One cover: a small page in the colour of a tile, with a bar for its name and a few white lines.
private struct CoverPage: View {
    let colour: TileColour

    private static let width: CGFloat = 84
    private static let height: CGFloat = 112
    private static let nameBar: CGFloat = 6
    private static let line: CGFloat = 3
    /// The share of the page's inner width that the name and each line take
    private static let nameShare: CGFloat = 0.7
    private static let lineShares: [CGFloat] = [0.45, 1, 0.9, 1, 0.65]

    var body: some View {
        GeometryReader { proxy in
            VStack(alignment: .leading, spacing: Spacing.tight) {
                Rectangle()
                    .frame(width: proxy.size.width * Self.nameShare, height: Self.nameBar)
                ForEach(Self.lineShares.indices, id: \.self) { index in
                    Rectangle()
                        .frame(width: proxy.size.width * Self.lineShares[index], height: Self.line)
                }
            }
        }
        .foregroundStyle(Color.tileSymbol)
        .padding(Spacing.small)
        .frame(width: Self.width, height: Self.height)
        .background(colour.fill, in: .rect(cornerRadius: CornerRadius.tile, style: .continuous))
    }
}
