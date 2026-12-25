import Foundation
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCVsBundled
import TradeCoach

/// The forms the app bundles, with the fixtures of the coach's tests.
private func everyForm() async throws -> [TradeForm] {
    var forms = [try CoachForms.bricklayer(), try CoachForms.childcare(), try CoachForms.french()]
    let bundled = await BundledTradeForms().rawForms()
    #expect(bundled.unreadable.isEmpty, "\(bundled.unreadable)")
    for raw in bundled.forms {
        forms.append(TradeForm(cv: try raw.decoded(), hash: try #require(FormHash(SHA256.hex(raw.data)))))
    }
    return forms
}

@Suite("ADR 0036 · a line the coach proposes reads as the trade's form printed it")
struct CoachLineWordingTests {
    /// The years a person can give, around the singular: the noun after a number is the one rule the domain keeps a
    /// copy of (`LineSlot.printed`, beside the filler's `SlotText.noun`).
    static let years = ["0", "1", "2", "5", "11", "21", "60"]

    @Test("The domain's counted noun is the filler's: a line with no gap reads in the draft as filled, in every form")
    func countedNounsAgree() async throws {
        var compared = 0, singular = 0, seed = 0
        for form in try await everyForm() {
            let roles: [Answer] = [.ownWords("Mestiere")]
                + (form.cv.names.gendered == nil ? [] : [.choice(.roleName(.masculine)), .choice(.roleName(.feminine))])
            for years in Self.years {
                for role in roles {
                    seed += 1
                    let person = CoachedPerson(
                        name: "\(form.cv.trade) \(years)", market: form.cv.market, form: form,
                        answers: [.name: .text("Ada Rossi"), .roleForm: role, .years: .text(years),
                                  .employer: .text("Rossi Srl")],
                        seed: CVID(UUID(uuidString: String(format: "C0AC4000-0000-4000-8000-%012d", seed)) ?? UUID()))
                    let result = try person.result()
                    let cv = try CoachResultMapper().cv(from: result, form: form, seed: person.seed)
                    let filled = fill(form.cv, answers: result.answers, seed: person.seed.raw.uuidString, gaps: .kept)
                    let texts = Dictionary((filled.summary + filled.roles + filled.skills).map { ($0.id, $0.text) },
                                           uniquingKeysWith: { first, _ in first })
                    let draft = try #require(cv.draft, "\(person.name): every form's answers make a draft")
                    for proposal in draft.proposals {
                        guard let text = proposal.text else { continue }
                        #expect(text == texts[proposal.line.id.value], "\(person.name): \(proposal.line.id.value)")
                        compared += 1
                        let one = proposal.pieces.contains {
                            if case .answer(.counted, "1") = $0 { true } else { false }
                        }
                        if one { singular += 1 }
                    }
                }
            }
        }
        #expect(compared > 100, "the forms gave lines to compare")
        #expect(singular > 0, "a counted slot was answered with one")
    }
}
