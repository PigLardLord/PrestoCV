import SwiftUI

/// The heart that opens the tip page. It beats, and it bounces once when a tip is given; with Reduce Motion it stands
/// still. It says nothing to VoiceOver: the words of the page do.
struct BeatingHeart: View {
    private let isThanking: Bool
    @State private var thanks = 0

    init(isThanking: Bool) {
        self.isThanking = isThanking
    }

    var body: some View {
        SymbolTile(.tips, colour: TileColour.pink, size: .opening)
            .heartbeat()
            .bounce(on: thanks)
            .onChange(of: isThanking) { _, isThanking in
                // Only when the thanks begin: the end of them is no reason to bounce
                if isThanking { thanks += 1 }
            }
    }
}
