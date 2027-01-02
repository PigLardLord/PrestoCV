#if os(macOS)   // macOS only (R11)
import Testing
import CVRendering
import CVRenderingMacOS
import CVRenderingWebKitSupport
import CVRenderingNativeTestSupport

/// Nested in the serialized suite, so no other test's print runs beside these.
extension MacPDFRendererTests {
    @MainActor
    @Suite("#1041 · signs and scripts printed by the macOS renderer")
    struct PrintedSignsTests {
        @Test("a CV with them is complete in every design and incomplete without one of its texts; from right to left, as it was", arguments: PrintedSigns.allCases)
        func complete(_ signs: PrintedSigns) async throws {
            let renderer = MacPDFRenderer(rules: try await SecureWebViewConfiguration.compileRules(), clock: ContinuousClock())
            let faults = try await PrintedSignsChecks(renderer: renderer).faults(of: signs)
            #expect(faults == [])
        }
    }
}
#endif
