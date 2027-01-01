/// The builder's own rules for the containers of a side column (#469, ADR 0050), which a design cannot override:
/// - `div.cv-columns` is a table and the two columns its cells. Table cells go on across pages with no line cut and no
///   text lost on iPhone, iPad and Mac, and both are as tall as the longer one; grid cells cut lines there, and a float
///   left a section's title alone.
/// - The widths are the builder's, and shares of the page: nothing stands beside the columns, the table's layout is fixed,
///   so no long word can widen a column, and such a word wraps. Alone, the main column takes the page.
/// - Nothing is painted past a column's sides. A design may make a box wider than its column, and the box's border or
///   background would cover the text beside it. Text cut there is still in the PDF: `ColumnCompleteness` refuses it.
/// - Nothing follows the last line of the side column either, as `DocumentHTMLBuilder.baseStyle` says of the main one.
enum ColumnStyle {
    /// The side column's share of the page's width, in percent.
    static let sidePercent = 33
    /// How many elements the containers add between `main.cv` and a section.
    static let depth = 2

    static func rules(sectionDepth: Int) -> String {
        "body{margin:0!important}.cv{margin:0!important;padding-left:0!important;padding-right:0!important;"
            + "width:auto!important;max-width:none!important}"
            + ".cv-columns{display:table!important;table-layout:fixed!important;width:100%!important;max-width:none!important;"
            + "margin-left:0!important;margin-right:0!important}"
            + ".cv-side,.cv-main{display:table-cell!important;vertical-align:top!important;box-sizing:border-box!important;"
            + "max-width:none!important;overflow:hidden!important;overflow-wrap:anywhere!important}"
            + ".cv-side{width:\(sidePercent)%!important}.cv-main{width:\(100 - sidePercent)%!important}"
            + ".cv-main:only-child{width:100%!important}"
            + ".cv-columns,.cv-side,.cv-main{padding-bottom:0!important}"
            + (1...sectionDepth).map { ".cv-side" + String(repeating: ">:last-child", count: $0) }.joined(separator: ",")
            + "{margin-bottom:0!important}"
    }
}
