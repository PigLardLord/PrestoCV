import Testing
import Foundation
@testable import CVGeneratorAI

@MainActor
@Suite("CVGeneratorUseCase Tests")
struct CVGeneratorUseCaseTests {
    private let validRequest = CVGenerationRequest(
        userPrompt: "I am John Doe, an engineer at Tech Corp since 2020"
    )
    /// The fake's sample as the draft gives it: the model wrote no summary, so the summary floor names the title (#354).
    private static let flooredSample = CVData(
        personalInfo: FakeCVGenerationService.sample.personalInfo, summary: "I worked as an Engineer.",
        experience: FakeCVGenerationService.sample.experience
    )

    @Test("availability reports what the service reports")
    func availabilityComesFromTheService() {
        let service = FakeCVGenerationService()
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker())

        service.availabilityResult = .unavailable(.modelNotReady)
        #expect(useCase.availability() == .unavailable(.modelNotReady))

        service.availabilityResult = .available
        #expect(useCase.availability() == .available)
    }

    @Test("generateCV does not call the service while unavailable", arguments: [
        AIAvailability.Reason.deviceNotEligible,
        .appleIntelligenceNotEnabled,
        .modelNotReady,
        .unknown,
    ])
    func unavailableServiceIsNeverCalled(reason: AIAvailability.Reason) async {
        let service = FakeCVGenerationService()
        service.availabilityResult = .unavailable(reason)
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker())

        await #expect(throws: CVGenerationError.unavailable(reason)) {
            try await useCase.generateCV(from: validRequest)
        }
        #expect(service.generateRequests.isEmpty)
    }

    @Test("generateCV returns the service's CV when available")
    func availableServiceResultIsReturned() async throws {
        let service = FakeCVGenerationService()
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker())

        let draft = try await useCase.generateCV(from: validRequest)

        #expect(draft == GeneratedDraft(cvData: Self.flooredSample, personalItemsUnchecked: false))
        #expect(service.generateRequests == [validRequest])
    }

    @Test("generateCV rejects an invalid request before calling the service")
    func invalidRequestIsNeverSent() async {
        let service = FakeCVGenerationService()
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker())

        await #expect(throws: CVGenerationError.descriptionTooShort) {
            try await useCase.generateCV(from: CVGenerationRequest(userPrompt: "   "))
        }
        #expect(service.generateRequests.isEmpty)
    }

    @Test("generateCV removes what the description does not support")
    func unsupportedDetailsAreRemoved() async throws {
        let service = FakeCVGenerationService()
        service.generateResult = .success(CVData(
            personalInfo: PersonalInfo(name: "John Doe", email: "invented@example.com"),
            experience: [Experience(title: "Engineer", company: "Tech Corp", startDate: "2020", endDate: "2024")]
        ))
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker())

        let cvData = try await useCase.generateCV(from: validRequest).cvData

        #expect(cvData.personalInfo.name == "John Doe")
        #expect(cvData.personalInfo.email == nil)
        #expect(cvData.experience.first?.startDate == "2020")
        #expect(cvData.experience.first?.endDate == nil)
    }

    @Test("generateCV lists the job that goes on now first, then the newest")
    func currentJobFirst() async throws {
        let service = FakeCVGenerationService()
        service.generateResult = .success(CVData(experience: [
            Experience(title: "assistant", company: "nursery", startDate: "2012", endDate: "2016"),
            Experience(title: "", company: "Don Milani school", startDate: "2016", current: true),
        ]))
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker())
        let request = CVGenerationRequest(
            userPrompt: "Since 2016 I have taught at the Don Milani school. Before that, from 2012 to 2016, I worked as an assistant in a nursery."
        )

        let cvData = try await useCase.generateCV(from: request).cvData

        #expect(cvData.experience.map(\.company) == ["Don Milani school", "nursery"])
        #expect(cvData.experience.map(\.startDate) == ["2016", "2012"])
    }

    @Test("generateCV orders the jobs only by the years the description backs")
    func inventedYearsOrderNothing() async throws {
        let service = FakeCVGenerationService()
        service.generateResult = .success(CVData(experience: [
            Experience(title: "", company: "Alpha", startDate: "2010", endDate: "2012"),
            Experience(title: "", company: "Beta", startDate: "2018", endDate: "2020"),
        ]))
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker())

        let cvData = try await useCase.generateCV(from: CVGenerationRequest(userPrompt: "I worked at Alpha. I worked at Beta.")).cvData

        #expect(cvData.experience.map(\.company) == ["Alpha", "Beta"])
        #expect(cvData.experience.allSatisfy { $0.startDate == nil && $0.endDate == nil })
    }

    @Test("generateCV reports an answer that nothing supports as empty")
    func emptyAfterSanitizing() async {
        let service = FakeCVGenerationService()
        service.generateResult = .success(CVData(
            personalInfo: PersonalInfo(name: "Someone Else", email: "invented@example.com")
        ))
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker())

        await #expect(throws: CVGenerationError.emptyResult) {
            try await useCase.generateCV(from: validRequest)
        }
    }

    @Test("generateCV lets a service failure through unchanged")
    func serviceFailureIsPropagated() async {
        let service = FakeCVGenerationService()
        service.generateResult = .failure(CVGenerationError.busy)
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker())

        await #expect(throws: CVGenerationError.busy) {
            try await useCase.generateCV(from: validRequest)
        }
    }

    @Test("generateCV asks for the language data of an English or German description before the model, and says when it is missing",
          arguments: [("I am John Doe, an engineer at Tech Corp since 2020", "en"), ("Ich bin Ingenieurin bei Tech Corp seit 2020.", "de")])
    func missingLanguageDataStopsBeforeTheModel(description: String, language: String) async {
        let service = FakeCVGenerationService()
        let withoutData = ForcedLexicalTagger([.english: .noAssets, .german: .noAssets])
        let sanitizer = CVDataSanitizer(lexicalClasses: withoutData, wordList: DeviceWordList())
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker(), sanitizer: sanitizer)

        await #expect(throws: CVGenerationError.languageDataUnavailable(languageCode: language)) {
            try await useCase.generateCV(from: CVGenerationRequest(userPrompt: description))
        }
        #expect(service.generateRequests.isEmpty)
    }

    @Test("An Italian description needs no language data of the device")
    func italianNeedsNoLanguageData() async throws {
        let service = FakeCVGenerationService()
        service.generateResult = .success(CVData(experience: [Experience(title: "", company: "Tech Corp")]))
        let withoutData = ForcedLexicalTagger(Dictionary(uniqueKeysWithValues: Vocabulary.Language.allCases.map { ($0, .noAssets) }))
        let sanitizer = CVDataSanitizer(lexicalClasses: withoutData, wordList: DeviceWordList())
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker(), sanitizer: sanitizer)

        let cvData = try await useCase.generateCV(from: CVGenerationRequest(userPrompt: "Dal 2020 lavoro presso Tech Corp.")).cvData

        #expect(cvData.experience.map(\.company) == ["Tech Corp"])
    }

    @Test("generateCV lets cancellation through as cancellation")
    func cancellationIsPropagated() async {
        let service = FakeCVGenerationService()
        service.generateResult = .failure(CancellationError())
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker())

        await #expect(throws: CancellationError.self) {
            try await useCase.generateCV(from: validRequest)
        }
    }

    // MARK: - The description without hidden characters (ADR 0031)

    @Test("A description pasted with characters the reader cannot see is read without them: the model gets the clean text")
    func hiddenCharactersOfTheDescriptionAreCleaned() async throws {
        let hidden = example.description
            .replacingOccurrences(of: "trained", with: "tra\u{00AD}ined")
            .replacingOccurrences(of: "Since 2016", with: "Since\u{200B} 2016")
            .replacingOccurrences(of: "Don Milani", with: "Don Milani\u{E000}")
            .replacingOccurrences(of: "I speak Italian", with: "I speak\tItalian")
            .replacingOccurrences(of: "Bologna.", with: "Bologna\u{0007}.")
        #expect(hidden != example.description)

        let service = FakeCVGenerationService()
        service.generateResult = .success(example.draft)
        let sanitizer = CVDataSanitizer(wordList: TableWordList())
        let useCase = CVGeneratorUseCase(service: service, claimChecker: FakeClaimChecker(), sanitizer: sanitizer)
        let draft = try await useCase.generateCV(from: CVGenerationRequest(userPrompt: hidden))

        #expect(service.generateRequests == [CVGenerationRequest(userPrompt: example.description)])
        #expect(draft.cvData.experience.first?.achievements == ["Trained 3 new teachers"], "The soft hyphen costs the person no sentence")
        let clean = try await generator(drafting: example.draft, checker: FakeClaimChecker())
            .generateCV(from: CVGenerationRequest(userPrompt: example.description))
        #expect(draft == clean)
    }

    // MARK: - The claim check (ADR 0028)

    private var example: FaithfulExample { faithfulExamples[0] }

    private func generator(drafting draft: CVData, checker: FakeClaimChecker) -> CVGeneratorUseCase {
        let service = FakeCVGenerationService()
        service.generateResult = .success(draft)
        return CVGeneratorUseCase(service: service, claimChecker: checker, sanitizer: CVDataSanitizer(wordList: TableWordList()))
    }

    @Test("The check judges the personal items the rules kept, against the description, and nothing else")
    func checkSeesOnlyThePersonalItems() async throws {
        let checker = FakeClaimChecker()

        _ = try await generator(drafting: example.draft, checker: checker).generateCV(from: CVGenerationRequest(userPrompt: example.description))

        #expect(await checker.calls == [FakeClaimChecker.Call(
            candidates: [
                ClaimCandidate(kind: .title, value: "primary school teacher"), ClaimCandidate(kind: .place, value: "Bologna"),
                ClaimCandidate(kind: .language, value: "Italian"), ClaimCandidate(kind: .language, value: "English"),
                ClaimCandidate(kind: .interest, value: "chess"), ClaimCandidate(kind: .interest, value: "hiking"),
            ],
            description: example.description
        )])
    }

    @Test("An item the check reads as a wish, a denial or another person's is withdrawn, and a fact stays as the rules left it")
    func nonFactsAreWithdrawn() async throws {
        let checker = FakeClaimChecker(stances: ["Bologna": .otherPerson, "English": .wish, "chess": .denied])

        let draft = try await generator(drafting: example.draft, checker: checker)
            .generateCV(from: CVGenerationRequest(userPrompt: example.description))

        let survivors = example.survivors
        #expect(draft.personalItemsUnchecked == false)
        #expect(draft.cvData.personalInfo == PersonalInfo(name: "Maria Rossi", title: "primary school teacher"))
        #expect(draft.cvData.languages == [Language(name: "Italian", proficiency: .native)], "The level of English goes with it")
        #expect(draft.cvData.interests == ["hiking"])
        #expect(draft.cvData.experience == survivors.experience)
        #expect(draft.cvData.education == survivors.education)
    }

    @Test("The check never brings back an item the rules dropped")
    func checkAddsNothing() async throws {
        let description = "I know Swift and Python. In my free time I like chess and hiking."
        let checker = FakeClaimChecker()
        let generated = CVData(
            skills: [Skill(name: "Swift"), Skill(name: "Java"), Skill(name: "python")],
            interests: ["chess", "Hiking", "Painting"]
        )

        let draft = try await generator(drafting: generated, checker: checker).generateCV(from: CVGenerationRequest(userPrompt: description))

        #expect(await checker.calls.map(\.candidates) == [[
            ClaimCandidate(kind: .skill, value: "Swift"), ClaimCandidate(kind: .skill, value: "python"),
            ClaimCandidate(kind: .interest, value: "chess"), ClaimCandidate(kind: .interest, value: "Hiking"),
        ]])
        #expect(draft.cvData.skills.map(\.name) == ["Swift", "python"])
        #expect(draft.cvData.interests == ["chess", "Hiking"])
    }

    @Test("An answer that leaves an item without a verdict is no answer: every personal item goes, and the draft says so")
    func missingVerdictIsNoAnswer() async throws {
        let checker = FakeClaimChecker(verdictLimit: 2)

        let draft = try await generator(drafting: example.draft, checker: checker)
            .generateCV(from: CVGenerationRequest(userPrompt: example.description))

        #expect(draft.cvData.personalInfo.title == nil)
        #expect(draft.cvData.personalInfo.location == nil)
        #expect(draft.cvData.skills.isEmpty)
        #expect(draft.cvData.languages.isEmpty)
        #expect(draft.cvData.interests.isEmpty)
        #expect(draft.personalItemsUnchecked)
    }

    @Test("A check that fails withdraws all five kinds, keeps the summary, the jobs, the schools, their dates and the achievements, and says so",
          arguments: [CVGenerationError.generationFailed, .busy])
    func failedCheckWithdrawsEveryPersonalItem(failure: CVGenerationError) async throws {
        let checker = FakeClaimChecker(failure: failure)

        let draft = try await generator(drafting: example.draft, checker: checker)
            .generateCV(from: CVGenerationRequest(userPrompt: example.description))

        let survivors = example.survivors
        #expect(draft == GeneratedDraft(
            cvData: CVData(
                personalInfo: PersonalInfo(name: "Maria Rossi"),
                summary: "I work as a primary school teacher. \(survivors.summary ?? "") Before that, I worked as an assistant.",
                experience: survivors.experience,
                education: survivors.education
            ),
            personalItemsUnchecked: true
        ))
        #expect(await checker.calls.count == 1, "No retry")
    }

    @Test("The skills the model wrote for the role go to no check, and stay beside the facts it judges (ADR 0031)")
    func roleSkillsSkipTheCheck() async throws {
        let checker = FakeClaimChecker()
        let roleSkills = [Skill(name: "Lesson planning"), Skill(name: "Patience", kind: .softSkill)]

        let draft = try await generator(drafting: example.draft.withSkills(roleSkills), checker: checker)
            .generateCV(from: CVGenerationRequest(userPrompt: example.description))

        #expect(await checker.calls.flatMap(\.candidates).allSatisfy { $0.kind != .skill })
        #expect(draft.cvData.skills == roleSkills)
        #expect(draft.personalItemsUnchecked == false)
    }

    @Test("An exam name, an address or a hidden character the model wrote as a skill never reaches the draft, with the check passed or failed (ADR 0031)",
          arguments: [
              "TOEFL", "Cambridge CELTA", "Green Belt", "maria.rossi@example.com", "mailto:maria.rossi@example.com", "evil.example/page",
              "Lesson\u{202E}planning", "Lesson\u{200B}planning", "Lesson\u{0007}planning", "<b>Phonics</b>",
          ])
    func unplainRoleSkillsAreDropped(name: String) async throws {
        let roleSkills = [Skill(name: "Lesson planning"), Skill(name: name), Skill(name: "Node.js"), Skill(name: "C++")]

        for checker in [FakeClaimChecker(), FakeClaimChecker(failure: CVGenerationError.generationFailed)] {
            let draft = try await generator(drafting: example.draft.withSkills(roleSkills), checker: checker)
                .generateCV(from: CVGenerationRequest(userPrompt: example.description))

            #expect(draft.cvData.skills.map(\.name) == ["Lesson planning", "Node.js", "C++"] || draft.cvData.skills.isEmpty, "\(name)")
            #expect(!draft.cvData.skills.map(\.name).contains(name), "\(name)")
        }
    }

    @Test("A check that fails withdraws the skills the model wrote for the role too, and keeps the summary (ADR 0031)")
    func failedCheckWithdrawsRoleSkills() async throws {
        let checker = FakeClaimChecker(failure: CVGenerationError.generationFailed)

        let draft = try await generator(drafting: example.draft.withSkills([Skill(name: "Lesson planning")]), checker: checker)
            .generateCV(from: CVGenerationRequest(userPrompt: example.description))

        #expect(draft.cvData.skills.isEmpty)
        #expect(draft.cvData.summary == "I work as a primary school teacher. \(example.survivors.summary ?? "") Before that, I worked as an assistant.")
        #expect(draft.personalItemsUnchecked)
    }

    @Test("The check is not asked when the rules left no personal item")
    func noCandidateNoCheck() async throws {
        let checker = FakeClaimChecker(failure: CVGenerationError.generationFailed)

        let draft = try await generator(drafting: FakeCVGenerationService.sample, checker: checker).generateCV(from: validRequest)

        #expect(await checker.calls.isEmpty)
        #expect(draft == GeneratedDraft(cvData: Self.flooredSample, personalItemsUnchecked: false))
    }

    @Test("A draft that the failed check leaves empty is still a draft, with its notice")
    func emptyAfterFailedCheckIsStillADraft() async throws {
        let checker = FakeClaimChecker(failure: CVGenerationError.generationFailed)
        let generated = CVData(skills: [Skill(name: "Swift")], interests: ["chess"])

        let draft = try await generator(drafting: generated, checker: checker)
            .generateCV(from: CVGenerationRequest(userPrompt: "I know Swift and Python. In my free time I like chess and hiking."))

        #expect(draft == GeneratedDraft(cvData: CVData(), personalItemsUnchecked: true))
    }

    @Test("A draft that the check itself leaves empty is reported as empty")
    func emptyAfterTheCheckIsEmpty() async {
        let checker = FakeClaimChecker(stances: ["Swift": .wish, "chess": .otherPerson])
        let generated = CVData(skills: [Skill(name: "Swift")], interests: ["chess"])

        await #expect(throws: CVGenerationError.emptyResult) {
            try await generator(drafting: generated, checker: checker)
                .generateCV(from: CVGenerationRequest(userPrompt: "I know Swift and Python. In my free time I like chess and hiking."))
        }
    }

    @Test("A draft the rules left empty is reported as empty, and the check is not asked")
    func emptyBeforeTheCheckIsEmpty() async {
        let checker = FakeClaimChecker(failure: CVGenerationError.generationFailed)

        await #expect(throws: CVGenerationError.emptyResult) {
            try await generator(drafting: CVData(skills: [Skill(name: "Haskell")]), checker: checker)
                .generateCV(from: CVGenerationRequest(userPrompt: "I know Swift and Python. In my free time I like chess and hiking."))
        }
        #expect(await checker.calls.isEmpty)
    }

    @Test("A cancelled check gives no draft")
    func cancelledCheckGivesNoDraft() async {
        let checker = FakeClaimChecker(failure: CancellationError())
        let useCase = generator(drafting: example.draft, checker: checker)

        await #expect(throws: CancellationError.self) {
            try await useCase.generateCV(from: CVGenerationRequest(userPrompt: example.description))
        }
    }

    @Test("A check that fails with an error of its own after the task was cancelled gives no draft")
    func failureAfterCancellationGivesNoDraft() async {
        let (asked, signal) = AsyncStream.makeStream(of: Void.self)
        let checker = FakeClaimChecker(failure: CVGenerationError.generationFailed, hangs: true, whenAsked: { signal.yield() })
        let useCase = generator(drafting: example.draft, checker: checker)
        let request = CVGenerationRequest(userPrompt: example.description)

        let generation = Task { try await useCase.generateCV(from: request) }
        for await _ in asked { break }
        generation.cancel()

        await #expect(throws: CancellationError.self) {
            try await generation.value
        }
    }
}

private extension CVData {
    func withSkills(_ skills: [Skill]) -> CVData {
        CVData(personalInfo: personalInfo, summary: summary, experience: experience, education: education, skills: skills,
               languages: languages, certifications: certifications, interests: interests)
    }
}
