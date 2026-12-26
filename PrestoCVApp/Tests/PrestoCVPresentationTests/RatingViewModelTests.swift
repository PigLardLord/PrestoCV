import PrestoCVWorkflowPorts
import Testing
@testable import PrestoCVPresentation

@MainActor
@Suite("The request for a rating")
struct RatingViewModelTests {

    private actor Records: RatingRecordKeeping {
        private(set) var kept: RatingRecord
        init(_ record: RatingRecord = RatingRecord()) { kept = record }
        func record() -> RatingRecord { kept }
        func keep(_ record: RatingRecord) { kept = record }
    }

    private func model(_ records: Records, version: String = "1.1.4") -> RatingViewModel {
        RatingViewModel(records: records, version: version, clock: ContinuousClock(), pause: .zero)
    }

    @Test("The first PDF saved or sent asks for nothing, the second asks once")
    func secondPDFAsks() async {
        let records = Records()
        let rating = model(records)

        rating.pdfShared()
        await rating.settled()
        #expect(rating.asks == 0)

        rating.pdfShared()
        await rating.settled()
        #expect(rating.asks == 1)
        #expect(await records.kept == RatingRecord(sharedPDFs: 2, askedVersion: "1.1.4"))
    }

    @Test("Two PDFs told of in a row are both counted")
    func quickPDFsAreBothCounted() async {
        let records = Records()
        let rating = model(records)

        rating.pdfShared()
        rating.pdfShared()
        await rating.settled()

        #expect(await records.kept.sharedPDFs == 2)
        #expect(rating.asks == 1)
    }

    @Test("A version that asked does not ask again, a new version does")
    func oncePerVersion() async {
        let records = Records(RatingRecord(sharedPDFs: 2, askedVersion: "1.1.4"))

        let same = model(records)
        same.pdfShared()
        await same.settled()
        #expect(same.asks == 0)

        let next = model(records, version: "1.2")
        next.pdfShared()
        await next.settled()
        #expect(next.asks == 1)
        #expect(await records.kept == RatingRecord(sharedPDFs: 4, askedVersion: "1.2"))
    }
}
