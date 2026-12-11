import PrestoCVPresentation

/// A Contact support screen that reads nothing, for the tests of factories that need one to make the import (#680).
@MainActor
func supportStub() -> SupportViewModel {
    SupportViewModel(reading: EmptySupport(), mail: NoMail(), supportAddress: "help@example.org", subject: "Support")
}
