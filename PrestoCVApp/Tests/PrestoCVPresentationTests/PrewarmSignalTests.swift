import PrestoCVPresentation
import Testing

@Suite("The prewarm signal")
struct PrewarmSignalTests {
    @Test("Only the variable the system sets, with the value 1, is a prewarm")
    func signal() {
        #expect(PrewarmSignal.isSet(in: ["ActivePrewarm": "1"]))
        #expect(!PrewarmSignal.isSet(in: [:]))
        #expect(!PrewarmSignal.isSet(in: ["ActivePrewarm": "0"]))
        #expect(!PrewarmSignal.isSet(in: ["ActivePrewarm": "true"]))
    }
}
