import Foundation
import Testing

// MARK: - The test plans of the screen walk

/// The screen walk (`PrestoCVNextUITests/ScreenWalkUITests.swift`) asks a watcher on a Mac to shoot each screen and
/// waits at every stop for its answer, so it runs only through its own plan, `TestPlans/ScreenWalk.xctestplan`, which
/// `Tools/ScreenWalk/walk.sh` runs. Every other plan that runs the UI tests leaves it out: in the usual run each of its
/// stops would wait for a watcher that is not there. The scheme lists every plan, or `xcodebuild -testPlan` does not
/// know it, and no two plans share a configuration id, which Xcode and the result bundles take for a configuration's
/// identity.
@Suite("The screen walk runs only through its own test plan")
struct ScreenWalkPlanTests {

    // MARK: - The rule

    private static let walkClass = "ScreenWalkUITests"
    private static let walkFile = "PrestoCVNextUITests/ScreenWalkUITests.swift"
    private static let uiTarget = "PrestoCVNextUITests"
    private static let walkPlan = "TestPlans/ScreenWalk.xctestplan"
    private static let usualPlan = "TestPlans/PrestoCV.xctestplan"
    private static let scheme = "PrestoCV.xcodeproj/xcshareddata/xcschemes/PrestoCV.xcscheme"

    /// The plans the repository holds today: the check reads at least these, so that a wrong folder or suffix fails.
    private static let knownPlans = [
        "TestPlans/CI.xctestplan", usualPlan, "TestPlans/StoreScreenshots.xctestplan", walkPlan,
    ]

    /// The parts of a test plan the checks read
    struct Plan: Decodable {
        struct Configuration: Decodable {
            let id: String
        }

        struct Target: Decodable {
            struct Reference: Decodable {
                let name: String
            }

            let target: Reference
            let selectedTests: [String]?
            let skippedTests: [String]?
        }

        let configurations: [Configuration]
        let testTargets: [Target]
    }

    static func plan(_ text: String) throws -> Plan {
        try JSONDecoder().decode(Plan.self, from: Data(text.utf8))
    }

    /// Whether `target` of a plan runs the class `name`. A target that selects tests runs only those, and a test is
    /// named by its class or by its class and method (`Class/testMethod`); one that selects none runs every class it
    /// does not skip whole.
    static func runs(_ name: String, in target: Plan.Target) -> Bool {
        if let selected = target.selectedTests {
            return selected.contains { $0 == name || $0.hasPrefix(name + "/") }
        }
        return !(target.skippedTests ?? []).contains(name)
    }

    /// The plans the scheme lists, as paths from the root of the repository: `container:TestPlans/X.xctestplan`.
    static func planReferences(in scheme: String) -> [String] {
        let withoutComments = scheme.replacing(/<!--.*?-->/.dotMatchesNewlines(), with: "")
        return withoutComments.matches(of: /<TestPlanReference\s+reference\s*=\s*"container:([^"]+)"/)
            .map { String($0.output.1) }
    }

    /// The test plans of the repository
    private static func plans() throws -> [String] {
        try Repository.presentFiles().filter { $0.hasSuffix(".xctestplan") }
    }

    // MARK: - Tests

    @Test("the check reads every test plan of the repository, the walk's and the usual one among them")
    func checkReadsThePlans() throws {
        let plans = try Self.plans()

        #expect(Set(Self.knownPlans).isSubset(of: Set(plans)), "The plans found: \(plans)")
    }

    @Test("the usual plan, the one that runs the UI tests, skips the walk")
    func theUsualPlanSkipsTheWalk() throws {
        let plan = try Self.plan(try Repository.text(Self.usualPlan))
        let ui = plan.testTargets.filter { $0.target.name == Self.uiTarget }

        #expect(ui.count == 1, "\(Self.usualPlan) runs \(Self.uiTarget) \(ui.count) times")
        #expect(
            ui.allSatisfy { ($0.skippedTests ?? []).contains(Self.walkClass) },
            "\(Self.usualPlan) does not skip \(Self.walkClass)")
        #expect(ui.allSatisfy { !Self.runs(Self.walkClass, in: $0) })
    }

    @Test("the walk's plan runs only the walk, in the UI tests of the new stack")
    func theWalksPlanRunsOnlyTheWalk() throws {
        let plan = try Self.plan(try Repository.text(Self.walkPlan))
        let targets = plan.testTargets

        #expect(targets.map(\.target.name) == [Self.uiTarget])
        #expect(
            targets.first?.selectedTests == [Self.walkClass],
            "\(Self.walkPlan) selects \(targets.first?.selectedTests ?? [])")
        #expect(targets.first?.skippedTests == nil)
        #expect(plan.configurations.count == 1)
    }

    @Test("no plan but the walk's runs the walk")
    func onlyTheWalksPlanRunsIt() throws {
        var running: [String] = []
        for path in try Self.plans() {
            let plan = try Self.plan(try Repository.text(path))
            let runsTheWalk = plan.testTargets.contains {
                $0.target.name == Self.uiTarget && Self.runs(Self.walkClass, in: $0)
            }
            if runsTheWalk {
                running.append(path)
            }
        }

        #expect(running == [Self.walkPlan], "The plans that run \(Self.walkClass): \(running)")
    }

    @Test("the class the plans name is the walk's own")
    func theClassIsTheWalks() throws {
        let code = SwiftCode(try Repository.text(Self.walkFile)).code.joined(separator: "\n")

        #expect(
            code.contains("final class \(Self.walkClass): RuntimeIssueFailingTestCase"),
            "\(Self.walkFile) declares no \(Self.walkClass)")
    }

    @Test("no two test plans share a configuration id")
    func configurationIdsAreTheirOwn() throws {
        var owners: [String: [String]] = [:]
        for path in try Self.plans() {
            for configuration in try Self.plan(try Repository.text(path)).configurations {
                owners[configuration.id.uppercased(), default: []].append(path)
            }
        }
        let shared = owners.filter { $0.value.count > 1 }

        #expect(owners.count >= Self.knownPlans.count, "Only \(owners.count) configurations found")
        #expect(shared.isEmpty, "Plans that share a configuration id: \(shared)")
    }

    @Test("the scheme lists every test plan of the repository, the walk's among them, and no other")
    func theSchemeListsThePlans() throws {
        let listed = Self.planReferences(in: try Repository.text(Self.scheme))

        #expect(listed.contains(Self.walkPlan), "\(Self.scheme) does not list \(Self.walkPlan)")
        #expect(Set(listed) == Set(try Self.plans()), "\(Self.scheme) lists \(listed)")
    }

    // MARK: - The readers on plans and schemes made up for them

    @Test("a target that selects tests runs a class it selects whole or by a method, and no other")
    func selectedTests() throws {
        let plan = try Self.plan("""
            {"configurations": [{"id": "A"}], "testTargets": [
              {"selectedTests": ["ScreenWalkUITests"], "target": {"name": "UI"}},
              {"selectedTests": ["ScreenWalkUITests/test01FirstRun"], "target": {"name": "UI"}},
              {"selectedTests": ["ScreenWalkUITestsOld", "StoreScreenshotsUITests"], "target": {"name": "UI"}}
            ]}
            """)

        #expect(plan.testTargets.map { Self.runs("ScreenWalkUITests", in: $0) } == [true, true, false])
    }

    @Test("a target that selects no test runs every class it does not skip whole")
    func skippedTests() throws {
        let plan = try Self.plan("""
            {"configurations": [{"id": "A"}], "testTargets": [
              {"target": {"name": "UI"}},
              {"skippedTests": ["ScreenWalkUITests"], "target": {"name": "UI"}},
              {"skippedTests": ["ScreenWalkUITests/test01FirstRun"], "target": {"name": "UI"}},
              {"skippedTests": ["StoreScreenshotsUITests"], "target": {"name": "UI"}}
            ]}
            """)

        #expect(plan.testTargets.map { Self.runs("ScreenWalkUITests", in: $0) } == [true, false, true, true])
    }

    @Test("the scheme's plans are read from its references, whatever the spaces around them")
    func schemeReferences() {
        let scheme = """
            <TestPlans>
               <TestPlanReference
                  reference = "container:TestPlans/PrestoCV.xctestplan"
                  default = "YES">
               </TestPlanReference>
               <TestPlanReference reference="container:TestPlans/ScreenWalk.xctestplan">
               </TestPlanReference>
            </TestPlans>
            <!-- container:TestPlans/Other.xctestplan -->
            """

        #expect(Self.planReferences(in: scheme) == ["TestPlans/PrestoCV.xctestplan", "TestPlans/ScreenWalk.xctestplan"])
    }
}
