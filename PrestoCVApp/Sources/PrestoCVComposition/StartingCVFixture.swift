#if DEBUG
public import PrestoCVPresentation

/// The stored CV the shell opens once it shows (`-PrestoCVNextStartInCV`), through the call a tap on its row makes, so
/// that a UI test of the editor starts in it. Only a Debug build has the type (`ReleaseHygieneTests`).
public struct StartingCVFixture: Sendable {
    let cv: CVReference

    /// Opens the CV in `shell`; the editor then reads it from the store, as after a tap.
    @MainActor
    public func open(in shell: ShellNavigationModel) {
        _ = shell.open(.stored(cv))
    }
}
#endif
