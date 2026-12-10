import Foundation
import Testing

/// The run marker lives or dies by its wiring, which the holder's tests reach only through a fake of the app's phase (#674):
/// the holder starts in the app's `init`, and the Mac's notifications map to the phases the marker needs.
@Suite("The run marker's wiring")
struct RunMarkerWiringTests {
    private static func squeezed(_ path: String) throws -> String {
        try Repository.text(path).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    @Test("The app starts the holder in its init, so the marker and the observer exist before any window")
    func holderStartsInInit() throws {
        let text = try Self.squeezed("PrestoCVNext/App/PrestoCVNextApp.swift")
        #expect(text.contains("init() { Self.holder.start() }"), "PrestoCVNextApp.init must call Self.holder.start()")
    }

    @Test("The Mac's notifications map to active, inactive and terminating, and terminating ends the run")
    func macMappings() throws {
        let platform = try Self.squeezed("PrestoCVNext/Platform/SystemApplicationPhases.swift")
        for pair in [
            "(NSApplication.didBecomeActiveNotification, .active)",
            "(NSApplication.didResignActiveNotification, .inactive)",
            "(NSApplication.willTerminateNotification, .terminating)",
        ] {
            #expect(platform.contains(pair), "\(pair) is gone")
        }
        let holder = try Self.squeezed("PrestoCVApp/Sources/PrestoCVComposition/CompositionHolder.swift")
        #expect(holder.contains("case .terminating: .ended"), "terminating no longer ends the run")
        #expect(holder.contains("case .active: .foreground"))
    }

    @Test("The iOS notifications map to active and background")
    func iosMappings() throws {
        let platform = try Self.squeezed("PrestoCVNext/Platform/SystemApplicationPhases.swift")
        #expect(platform.contains("(UIApplication.didBecomeActiveNotification, .active)"))
        #expect(platform.contains("(UIApplication.didEnterBackgroundNotification, .background)"))
    }
}
