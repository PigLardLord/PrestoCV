import SwiftUI
import Testing
@testable import PrestoCV

/// Every role of `Symbol` names a symbol the system has. A name the system does not know draws nothing, and the checks
/// on Linux only see that it is written as a symbol name.
@Suite("Symbols: the system has a symbol for every role")
struct SymbolTests {
    @Test("The system has a symbol of the name each role gives", arguments: Symbol.allCases)
    func everyRoleHasASymbol(role: Symbol) {
        #if os(iOS)
        let found = UIImage(systemName: role.name) != nil
        #elseif os(macOS)
        let found = NSImage(systemSymbolName: role.name, accessibilityDescription: nil) != nil
        #endif

        #expect(found, "The system has no symbol named `\(role.name)` (role `\(role)`).")
    }

    @Test("The test walks every role: the list of roles is not empty")
    func walksTheRoles() {
        #expect(Symbol.allCases.count >= 20, "Only \(Symbol.allCases.count) roles")
    }
}
