#if os(iOS)   // iOS only (R11)
import Testing
import CVRendering
import CVRenderingIOS
import CVRenderingWebKitSupport
import CVRenderingPDFKitInspector
import CVRenderingNativeTestSupport

/// Nested in the serialized suite, so no other test's print runs beside these.
extension IOSPDFRendererTests {
    @MainActor
    @Suite("#1041 · signs and scripts printed by the iOS renderer")
    struct PrintedSignsTests {
        @Test("a CV with them is complete in every design and incomplete without one of its texts; from right to left, as it was", arguments: PrintedSigns.allCases)
        func complete(_ signs: PrintedSigns) async throws {
            let renderer = IOSPDFRenderer(rules: try await SecureWebViewConfiguration.compileRules(), linkFinder: PDFKitLinkFinder(), clock: ContinuousClock())
            let faults = try await PrintedSignsChecks(renderer: renderer).faults(of: signs)
            #expect(faults == [])
        }
    }
}
#endif
