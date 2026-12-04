import Foundation
import Testing
@testable import PrestoCVPresentation

@MainActor
@Suite("Settings")
struct SettingsViewModelTests {

    private func settings(
        address: String, version: String = "1.1", build: String = "140", diagnostics: DiagnosticsFake = DiagnosticsFake(),
        tips: TipsOfferedFake = TipsOfferedFake()
    ) throws -> SettingsViewModel {
        SettingsViewModel(
            supportAddress: address, privacyPolicy: try #require(URL(string: "https://example.org/privacy.html")),
            sourceCode: try #require(URL(string: "https://example.org/source.html")), version: version, build: build,
            appName: "PrestoCV", diagnostics: diagnostics, tips: tips
        )
    }

    @Test("SettingsViewModel lists the groups in order")
    func groupsInOrder() async throws {
        let settings = try settings(address: "help@example.org", diagnostics: DiagnosticsFake(available: false))
        await settings.appear()

        #expect(settings.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about])
        #expect(settings.groups.map(\.rows) == [
            [.contactSupport(try #require(URL(string: "mailto:help@example.org")))],
            [.tips],
            [.privacyPolicy(try #require(URL(string: "https://example.org/privacy.html")))],
            [.openSourceStatement, .licences, .sourceCode(try #require(URL(string: "https://example.org/source.html")))],
            [.version("1.1"), .build("140")],
        ])
    }

    @Test("SettingsViewModel passes the version and build it was given")
    func versionAndBuildAsGiven() throws {
        let settings = try settings(address: "help@example.org", version: "1.1.2", build: "152.3")

        #expect(settings.groups.last?.rows == [.version("1.1.2"), .build("152.3")])
        #expect(settings.appName == "PrestoCV")
    }

    @Test("the support row is a mail link to the address with nothing attached, and the address shows under it")
    func supportRowIsAMailLink() throws {
        let settings = try settings(address: "help+cv@example.org")

        #expect(settings.groups.first?.rows.map(\.mailLink) == ["mailto:help+cv@example.org"])
        #expect(settings.supportAddress == "help+cv@example.org")
    }

    @Test("an address that makes no mail link leaves the row out and still shows the address")
    func addressWithoutLinkKeepsTheAddress() throws {
        let settings = try settings(address: "//help")

        #expect(settings.groups.first == SettingsGroup(kind: .support, rows: []))
        #expect(settings.supportAddress == "//help")
    }

    @Test("a link the composition could not make leaves its row out, and Legal with it")
    func missingLinksLeaveTheirRowsOut() async {
        let settings = SettingsViewModel(
            supportAddress: "help@example.org", privacyPolicy: nil, sourceCode: nil, version: "1.1", build: "140",
            appName: "PrestoCV", diagnostics: DiagnosticsFake(available: false), tips: TipsOfferedFake()
        )
        await settings.appear()

        #expect(settings.groups.map(\.kind) == [.support, .tips, .openSource, .about])
        #expect(settings.groups[2].rows == [.openSourceStatement, .licences])
    }

    // MARK: The Diagnostics row (decision 7)

    @Test("SettingsViewModel shows the diagnostics row only when the gate is open")
    func diagnosticsRowWhenOpen() async throws {
        let open = try settings(address: "help@example.org", diagnostics: DiagnosticsFake(available: true))
        let closed = try settings(address: "help@example.org", diagnostics: DiagnosticsFake(available: false))

        await open.appear()
        await closed.appear()

        #expect(open.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about, .diagnostics])
        #expect(open.groups.last?.rows == [.diagnostics])
        #expect(closed.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about])
    }

    @Test("SettingsViewModel treats a gate that has not answered as closed")
    func diagnosticsRowFailsClosedUntilTheAnswer() async throws {
        let reading = DiagnosticsFake(available: true)
        await reading.answer.close()
        let settings = try settings(address: "help@example.org", diagnostics: reading)

        #expect(!settings.groups.contains { $0.kind == .diagnostics })
        let appearing = Task { await settings.appear() }
        #expect(try await reading.answer.holds(1))
        #expect(!settings.groups.contains { $0.kind == .diagnostics })
        await reading.answer.open()
        await appearing.value

        #expect(settings.groups.last?.kind == .diagnostics)
    }

    @Test("SettingsViewModel asks the gate once, however often the sheet appears")
    func asksOnce() async throws {
        let reading = DiagnosticsFake(available: false)
        let settings = try settings(address: "help@example.org", diagnostics: reading)

        await settings.appear()
        await settings.appear()

        #expect(reading.asked == 1)
        #expect(!settings.groups.contains { $0.kind == .diagnostics })
    }

    @Test("SettingsViewModel asks again while the first answer is pending, and the newest answer shows", .timeLimit(.minutes(1)))
    func asksAgainWhilePending() async throws {
        let reading = DiagnosticsFake(available: true)
        await reading.answer.close()
        let settings = try settings(address: "help@example.org", diagnostics: reading)
        let first = Task { await settings.appear() }
        #expect(try await reading.answer.holds(1))
        let second = Task { await settings.appear() }
        #expect(try await reading.answer.holds(2))

        await reading.answer.open()
        await first.value
        await second.value

        #expect(reading.asked == 2)
        #expect(settings.groups.last?.kind == .diagnostics)
    }
}

// MARK: The tips row (#630)

extension SettingsViewModelTests {

    @Test("SettingsViewModel has no tips group before the sheet appears")
    func noTipsGroupBeforeAppear() throws {
        let settings = try settings(address: "help@example.org")

        #expect(settings.groups.map(\.kind) == [.support, .legal, .openSource, .about])
    }

    @Test("SettingsViewModel has no tips group, and no empty group in its place, when the store sells no tip")
    func noTipsGroupWhenNotOnSale() async throws {
        let tips = TipsOfferedFake(onSale: false)
        let settings = try settings(address: "help@example.org", diagnostics: DiagnosticsFake(available: false), tips: tips)

        await settings.appear()

        #expect(settings.groups.map(\.kind) == [.support, .legal, .openSource, .about])
    }

    @Test("SettingsViewModel puts the tips group second once the store sells a tip")
    func tipsGroupWhenOnSale() async throws {
        let settings = try settings(address: "help@example.org", diagnostics: DiagnosticsFake(available: false), tips: TipsOfferedFake(onSale: true))

        await settings.appear()

        #expect(settings.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about])
        #expect(settings.groups[1] == SettingsGroup(kind: .tips, rows: [.tips]))
    }

    @Test("SettingsViewModel keeps the tips group before the diagnostics group when both are offered")
    func tipsAndDiagnosticsTogether() async throws {
        let settings = try settings(address: "help@example.org", diagnostics: DiagnosticsFake(available: true), tips: TipsOfferedFake(onSale: true))

        await settings.appear()

        #expect(settings.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about, .diagnostics])
    }

    @Test("SettingsViewModel treats a store that has not answered as not selling")
    func tipsFailClosedUntilTheAnswer() async throws {
        let store = TipsOfferedFake(onSale: true)
        await store.answer.close()
        let settings = try settings(address: "help@example.org", tips: store)

        let appearing = Task { await settings.appear() }
        #expect(try await store.answer.holds(1))
        #expect(!settings.groups.contains { $0.kind == .tips })
        await store.answer.open()
        await appearing.value

        #expect(settings.groups.contains { $0.kind == .tips })
    }

    @Test("SettingsViewModel asks the store once, however often the sheet appears")
    func asksTheStoreOnce() async throws {
        let store = TipsOfferedFake(onSale: true)
        let settings = try settings(address: "help@example.org", tips: store)

        await settings.appear()
        await settings.appear()

        #expect(store.asked == 1)
    }

    @Test("SettingsViewModel asks the store again while the first answer is pending, and the newest answer shows", .timeLimit(.minutes(1)))
    func asksTheStoreAgainWhilePending() async throws {
        let store = TipsOfferedFake(onSale: true)
        await store.answer.close()
        let settings = try settings(address: "help@example.org", tips: store)
        let first = Task { await settings.appear() }
        #expect(try await store.answer.holds(1))
        let second = Task { await settings.appear() }
        #expect(try await store.answer.holds(2))

        await store.answer.open()
        await first.value
        await second.value

        #expect(store.asked == 2)
        #expect(settings.groups.contains { $0.kind == .tips })
    }

    @Test("SettingsViewModel keeps the newest answer when an older ask is released after it", .timeLimit(.minutes(1)))
    func anOlderAnswerNeverOverwritesANewerOne() async throws {
        let store = TipsOfferedFake(onSale: true)
        await store.answer.close()
        let settings = try settings(address: "help@example.org", tips: store)
        let first = Task { await settings.appear() }
        #expect(try await store.answer.holds(1))
        let second = Task { await settings.appear() }
        #expect(try await store.answer.holds(2))

        await store.answer.releaseNewest()
        await second.value
        #expect(settings.groups.contains { $0.kind == .tips })

        await store.answer.open()
        await first.value

        #expect(settings.groups.contains { $0.kind == .tips })
    }

    @Test("a sheet that applied an answer asks nothing more, even after a cancelled ask")
    func anAppliedAnswerIsNotAskedAgain() async throws {
        let store = TipsOfferedFake(onSale: true)
        let settings = try settings(address: "help@example.org", tips: store)

        await settings.appear()
        await settings.appear()
        await Task { await settings.appear() }.value

        #expect(store.asked == 1)
        #expect(settings.groups.contains { $0.kind == .tips })
    }

    @Test("a new sheet asks the store again, so that tips that came on sale show")
    func aNewSheetAsksAgain() async throws {
        let store = TipsOfferedFake(onSale: true)

        await (try settings(address: "help@example.org", tips: store)).appear()
        await (try settings(address: "help@example.org", tips: store)).appear()

        #expect(store.asked == 2)
    }

    @Test("a sheet whose first ask was cancelled before the store answered asks again at the next appear")
    func aCancelledAskIsAskedAgain() async throws {
        let store = TipsOfferedFake(onSale: true)
        await store.answer.close()
        let settings = try settings(address: "help@example.org", diagnostics: DiagnosticsFake(available: false), tips: store)
        let first = Task { await settings.appear() }
        #expect(try await store.answer.holds(1))

        first.cancel()
        await store.answer.open()
        await first.value
        #expect(!settings.groups.contains { $0.kind == .tips })
        #expect(store.asked == 1)

        await settings.appear()

        #expect(store.asked == 2)
        #expect(settings.groups.contains { $0.kind == .tips })
    }

    @Test(
        "a sheet whose cancelled ask is still waiting asks again, and the late cancelled answer changes nothing",
        .timeLimit(.minutes(1))
    )
    func aStillWaitingCancelledAskDoesNotBlockTheNext() async throws {
        let store = TipsOfferedFake(onSale: true)
        await store.answer.close()
        let settings = try settings(address: "help@example.org", diagnostics: DiagnosticsFake(available: false), tips: store)
        let first = Task { await settings.appear() }
        #expect(try await store.answer.holds(1))
        first.cancel()

        let second = Task { await settings.appear() }
        #expect(try await store.answer.holds(2))
        #expect(store.asked == 2)
        await store.answer.releaseNewest()
        await second.value
        #expect(settings.groups.contains { $0.kind == .tips })

        await store.answer.open()
        await first.value

        #expect(settings.groups.contains { $0.kind == .tips })
    }

    @Test("SettingsViewModel asks both questions at once", .timeLimit(.minutes(1)))
    func asksBothAtOnce() async throws {
        let reading = DiagnosticsFake(available: true)
        let store = TipsOfferedFake(onSale: true)
        await reading.answer.close()
        await store.answer.close()
        let settings = try settings(address: "help@example.org", diagnostics: reading, tips: store)

        let appearing = Task { await settings.appear() }
        #expect(try await reading.answer.holds(1))
        #expect(try await store.answer.holds(1))
        await reading.answer.open()
        await store.answer.open()
        await appearing.value

        #expect(settings.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about, .diagnostics])
    }
}

private extension SettingsRow {
    /// The link of a support row as text, nil for any other row.
    var mailLink: String? {
        if case .contactSupport(let link) = self { link.absoluteString } else { nil }
    }
}
