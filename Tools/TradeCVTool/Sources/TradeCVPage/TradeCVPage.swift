import Foundation
import TradeCVs

/// The page that shows the owner each CV of a market filled for invented people, and saves the owner's marks.
public enum TradeCVPage {
    /// The CVs of the market that the check passes (a warning does not stop one), and, for the others, the name of the
    /// trade and the number of errors.
    public static func passed(
        _ cvs: [TradeCV], market: Market, norms: [NormList]
    ) -> (passed: [TradeCV], leftOut: [(trade: String, errors: Int)]) {
        var passed: [TradeCV] = []
        var leftOut: [(trade: String, errors: Int)] = []
        for cv in cvs where cv.market == market {
            let errors = faults(of: cv, norms: norms).count { !$0.isWarning }
            if errors == 0 { passed.append(cv) } else { leftOut.append((cv.trade, errors)) }
        }
        return (passed, leftOut)
    }

    /// The marks the page starts with: one entry for each line it shows, with no mark, no correction and no note. The
    /// button of the page only fills them in from the fields and offers the file.
    public static func initialLabels(
        market: Market, cvs: [TradeCV], people: [Person], norms: [NormList], verdicts: [Verdict]?
    ) -> [LabelEntry] {
        Blocks.labels(of: blocks(market: market, cvs: cvs, people: people, norms: norms, verdicts: verdicts))
    }

    /// The blocks the page shows, and the marks start from: the CVs of the market that the check passes, filled for the
    /// people of their trade.
    private static func blocks(market: Market, cvs: [TradeCV], people: [Person], norms: [NormList], verdicts: [Verdict]?) -> [Block] {
        Blocks.of(cvs: passed(cvs, market: market, norms: norms).passed, people: people, verdicts: verdicts)
    }

    /// The whole page, one self-contained HTML document. Pure: CVs, people, norm lists and verdicts in, text out.
    public static func page(
        market: Market, cvs: [TradeCV], people: [Person], norms: [NormList], verdicts: [Verdict]?
    ) -> String {
        let checked = passed(cvs, market: market, norms: norms)
        let blocks = blocks(market: market, cvs: cvs, people: people, norms: norms, verdicts: verdicts)
        return PageHTML(
            market: market, blocks: blocks, norms: norms, leftOut: checked.leftOut, verdicts: verdicts != nil,
            unplaced: unplaced(market: market, cvs: cvs, people: people, norms: norms, verdicts: verdicts),
            marketCVs: cvs.filter { $0.market == market }
        ).document()
    }

    /// The people folders that match no CV of the market, the CVs that passed with no person, and the verdicts that
    /// match no line shown.
    public static func unplaced(
        market: Market, cvs: [TradeCV], people: [Person], norms: [NormList], verdicts: [Verdict]?
    ) -> Unplaced {
        Blocks.unplaced(
            allCVs: cvs.filter { $0.market == market }, passed: passed(cvs, market: market, norms: norms).passed, people: people,
            verdicts: verdicts)
    }
}
