import CVRenderingTestSupport
import Testing

@Suite("#469 · what a side column's design may do to its edges")
struct SideColumnEdgesTests {
    @Test("the policy accepts every style the native checks print", arguments: SideColumnDocument.stylesThatMoveTheEdges)
    func accepted(css: String) throws { _ = try SideColumnDocument.design(adding: css, head: .twoLines) }
}
