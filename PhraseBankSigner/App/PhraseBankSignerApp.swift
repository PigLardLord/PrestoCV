import SwiftUI

/// The app that signs the phrase bank (ADR 0048, section 8, #868). Only the owner builds and uses it: nothing in the
/// release workflows names it.
///
/// It has no screen yet. Each goes to the designer and to the owner before it is written, over the view models of
/// `BankSigningPresentation`, which hold all that a screen shows and does.
@main
struct PhraseBankSignerApp: App {
    @State private var composition = SignerComposition()

    var body: some Scene {
        WindowGroup { EmptyView() }
    }
}
