#if os(macOS)   // macOS only (R11)
import Testing
import CVRendering
import CVRenderingMacOS
import CVRenderingWebKitSupport
import CVRenderingNativeTestSupport

@MainActor
@Suite("#1041 · signs and scripts printed by the macOS renderer", .serialized, .timeLimit(.minutes(5)))
struct PrintedSignsTests {
    @Test("a CV with them is complete in every design, and incomplete without one of its texts", arguments: PrintedSigns.allCases)
    func complete(_ signs: PrintedSigns) async throws {
        let renderer = MacPDFRenderer(rules: try await SecureWebViewConfiguration.compileRules())
        let faults = try await PrintedSignsChecks(renderer: renderer).faults(of: signs)
        #expect(faults == [])
    }
}
#endif
