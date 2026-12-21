import Foundation
import TradeCVs

/// Writes the HTML of the page. Labels are English, the CV text is in the language of its CV (`lang` on each CV).
struct PageHTML {
    let market: Market
    let blocks: [Block]
    let norms: [NormList]
    let leftOut: [(trade: String, errors: Int)]
    let verdicts: Bool
    let unplaced: Unplaced
    /// Every CV of the market, those the check left out included: a trade is named on the page by the name its CV
    /// shows, never by its id.
    let marketCVs: [TradeCV]

    func document() -> String {
        var html = """
            <!DOCTYPE html>
            <html lang="en">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'">
            <title>Trade CVs for \(esc(market.rawValue))</title>
            <style>\(Self.style)</style>
            </head>
            <body>
            <header>
            <h1>Trade CVs for \(esc(market.rawValue))</h1>
            <p>\(verdicts
                ? "Only the lines the second model doubted or judged wrong are shown, each with its reason."
                : "Every line of each CV is shown, filled for an invented person.") \
            Mark each line good or bad, write the right wording where it is wrong, then save the marks.</p>
            <p class="note">The people are invented. Nothing here is a real person's data.</p>
            </header>
            <main>

            """
        if !leftOut.isEmpty {
            html += "<section class=\"left-out\"><h2>CVs left out</h2><ul>"
            for item in leftOut {
                html += "<li>\(esc(item.trade)): the check found \(item.errors) error\(item.errors == 1 ? "" : "s")</li>"
            }
            html += "</ul></section>\n"
        }
        if !unplaced.isEmpty {
            html += "<section class=\"left-out\"><h2>Not placed</h2><ul>"
            for trade in unplaced.peopleTrades { html += "<li>\(esc(trade)): people with no CV of \(esc(market.rawValue))</li>" }
            for trade in unplaced.cvTrades { html += "<li>\(esc(trade)): a CV with no people</li>" }
            for verdict in unplaced.verdicts { html += "<li>\(esc(PageCommand.describe(verdict))), matches no line of \(esc(market.rawValue))</li>" }
            html += "</ul></section>\n"
        }
        if blocks.isEmpty { html += "<p>No line to show.</p>\n" }
        var index = 0
        for block in blocks {
            html += section(of: block, firstIndex: &index)
        }
        html += "</main>\n"
        html += """
            <footer>
            <button type="button" id="save">Save the marks as labels.json</button>
            </footer>
            <script type="application/json" id="initial-labels">\(Escaping.jsonInScript(initialLabelsJSON()))</script>
            <script>\(Self.script)</script>
            </body>
            </html>

            """
        return html
    }

    // MARK: - One person's CV

    private func section(of block: Block, firstIndex index: inout Int) -> String {
        let cv = block.cv
        var html = "<section class=\"cv\" lang=\"\(esc(cv.language))\">\n"
        html += "<h2>\(esc(cv.names.shown)) <span class=\"who\">\(esc(block.person.id))</span></h2>\n"
        html += "<p class=\"names\" lang=\"en\">Trade \(esc(cv.trade))"
        if !cv.names.aliases.isEmpty {
            html += "; also found as <span lang=\"\(esc(cv.language))\">\(esc(cv.names.aliases.joined(separator: ", ")))</span>"
        }
        html += ".</p>\n"
        html += "<p class=\"answers\" lang=\"en\">\(esc(describe(block.person.answers)))</p>\n"
        let outside = block.person.answers.outside(cv.vocabulary)
        if !outside.isEmpty {
            html += "<p class=\"warning\" lang=\"en\">Answers outside this trade's form: \(esc(outside.joined(separator: ", "))).</p>\n"
        }
        // A trade that names the job at a workplace (#858) shows each person's title and the name of their job, so
        // that the reader sees which workplace renamed it; a trade that names nothing per workplace shows neither, as
        // before.
        if !cv.roleNames.isEmpty, let title = block.filled.title, let role = block.filled.role {
            html += "<p class=\"role\" lang=\"en\">Title \(inLanguage(of: cv, title)); job named "
                + (role == title ? "the same.</p>\n" : "\(inLanguage(of: cv, role)) after the workplace.</p>\n")
        }
        // In place of the CV, which has no line for them: a message that the answers do not fit, never an empty CV.
        // Both trades are named as their CVs show them; a trade the market has no CV of is said to have none.
        if let picked = block.filled.anotherTrade {
            let theirs = marketCVs.first { $0.trade == picked }.map { " (\(shownName(of: $0)))" }
                ?? ", which has no CV of \(esc(market.rawValue)) yet,"
            html += "<p class=\"no-cv\" lang=\"en\">No CV: these answers are of another trade\(theirs) "
                + "and do not fit this one (\(shownName(of: cv))).</p>\n"
        }
        for part in block.sections where !part.lines.isEmpty {
            html += "<h3 lang=\"en\">\(esc(part.title))</h3>\n<ol>\n"
            for line in part.lines {
                html += row(line, cv: cv, person: block.person, index: index)
                index += 1
            }
            html += "</ol>\n"
        }
        if !verdicts {
            html += normsList(block.filled.norms)
            html += ownWords("Goals", block.filled.goals)
            html += ownWords("Qualities", block.filled.qualities)
        }
        html += "</section>\n"
        return html
    }

    private func row(_ line: ShownLine, cv: TradeCV, person: Person, index: Int) -> String {
        let group = "mark-\(index)"
        var html = "<li class=\"line\" id=\"line-\(index)\" data-cv=\"\(esc(cv.trade))\" data-person=\"\(esc(person.id))\" "
        html += "data-line=\"\(esc(line.filled.id))\" data-wording=\"\(line.filled.wording)\">\n"
        html += "<p class=\"text\">\(esc(line.filled.text))</p>\n"
        html += "<p class=\"origin\" lang=\"en\">\(esc(line.filled.id)), wording \(line.filled.wording). \(origin(of: line))</p>\n"
        if let verdict = line.verdict {
            html += "<p class=\"reason\" lang=\"en\">Second model: \(esc(verdict.verdict.rawValue)). \(esc(verdict.reason))</p>\n"
        }
        html += "<fieldset lang=\"en\"><legend>Mark this line</legend>"
        for (value, label) in [("good", "Good"), ("bad", "Bad")] {
            html += "<label><input type=\"radio\" name=\"\(group)\" value=\"\(value)\"> \(label)</label> "
        }
        html += "</fieldset>\n"
        html += "<label lang=\"en\">Corrected wording <textarea rows=\"2\" name=\"correction-\(index)\"></textarea></label>\n"
        html += "<label lang=\"en\">Note <input type=\"text\" name=\"note-\(index)\"></label>\n</li>\n"
        return html
    }

    /// Where the line comes from, in words: the person's answer, or the typical lines of the trade with the entry of
    /// its origin.
    private func origin(of line: ShownLine) -> String {
        var text = line.isFromAnswer
            ? "From the person's answer. Line from \(esc(line.source.origin.rawValue))"
            : "Typical of the trade, from \(esc(line.source.origin.rawValue))"
        if line.source.source.isEmpty { return text + "." }
        if Escaping.link(line.source.source) != nil {
            return text + ": " + anchor(line.source.source, text: line.source.source) + "."
        }
        text += ": " + esc(line.source.source) + "."
        return text
    }

    private func normsList(_ refs: [NormRef]) -> String {
        guard !refs.isEmpty else { return "" }
        var html = "<h3 lang=\"en\">Norms</h3>\n<ul class=\"norms\">\n"
        for ref in refs {
            let entry = norms.first { $0.list == ref.list && $0.market == market }?.entries.first { $0.id == ref.id }
            html += "<li><strong>\(esc(ref.name))</strong>: \(esc(ref.title)) <span lang=\"en\">(\(esc(ref.id)) in \(esc(ref.list))"
            if let address = entry?.url, Escaping.link(address) != nil {
                html += ", " + anchor(address, text: "official page")
            } else {
                html += ", no address for the norm"
            }
            html += ")</span></li>\n"
        }
        return html + "</ul>\n"
    }

    private func ownWords(_ title: String, _ items: [String]) -> String {
        guard !items.isEmpty else { return "" }
        return "<h3 lang=\"en\">\(title) (the person's own words)</h3>\n<ul>"
            + items.map { "<li>\(esc($0))</li>" }.joined() + "</ul>\n"
    }

    private func anchor(_ address: String, text: String) -> String {
        "<a href=\"\(esc(address))\" rel=\"noopener noreferrer\" referrerpolicy=\"no-referrer\">\(esc(text))</a>"
    }

    // MARK: - The person

    private func describe(_ answers: TradeAnswers) -> String {
        var parts = ["gender: " + (answers.gender?.rawValue ?? "not given"), "band: " + (answers.band?.rawValue ?? "not given")]
        for (name, value) in answers.slots.sorted(by: { $0.key < $1.key }) { parts.append("\(name) = \(value)") }
        for (label, set) in [("flags", answers.flags), ("roles", answers.roles), ("employers", answers.employerTypes)]
        where !set.isEmpty {
            parts.append("\(label): " + set.sorted().joined(separator: ", "))
        }
        return "Answers. " + parts.joined(separator: "; ")
    }

    // MARK: - The marks

    private func initialLabelsJSON() -> String {
        let entries = Blocks.labels(of: blocks)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(entries) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    private func esc(_ text: String) -> String { Escaping.html(text) }

    /// The name a list of trades shows for the CV's trade, in the language of the CV.
    private func shownName(of cv: TradeCV) -> String { inLanguage(of: cv, cv.names.shown) }

    /// A text of the CV, escaped, in the language of the CV.
    private func inLanguage(of cv: TradeCV, _ text: String) -> String {
        "<span lang=\"\(esc(cv.language))\">\(esc(text))</span>"
    }

    // MARK: - Style and script

    static let style = """
        body{font:16px/1.5 system-ui,sans-serif;margin:0 auto;max-width:48rem;padding:1rem;color:#1b1b1b;background:#fff}
        .cv{border-top:2px solid #444;margin-top:2rem}.line{margin:1rem 0;padding:.5rem;border:1px solid #bbb;border-radius:.4rem}
        .text{font-size:1.1rem;margin:.2rem 0}.origin,.answers,.note{color:#444;font-size:.9rem;margin:.2rem 0}
        .reason{background:#fff3cd;padding:.3rem;margin:.2rem 0}.warning{background:#fde2e2;padding:.3rem}
        .no-cv{font-size:1.1rem;border:1px solid #bbb;border-radius:.4rem;padding:.5rem}
        fieldset{border:0;padding:0;margin:.4rem 0}legend{font-size:.9rem}label{display:block;margin:.3rem 0}
        textarea,input[type=text]{display:block;width:100%;box-sizing:border-box;font:inherit}
        input[type=radio]{margin-right:.3rem}fieldset label{display:inline-block;margin-right:1rem}
        button{font:inherit;padding:.6rem 1rem}a{color:#0b4ea2}
        @media (prefers-color-scheme:dark){body{background:#161616;color:#eee}.origin,.answers,.note{color:#bbb}
        .line,.no-cv{border-color:#555}.reason{background:#4a3f10}.warning{background:#5a2222}a{color:#8ab4ff}}
        """

    /// Reads the fields into the entries the page started with and offers them as a file. Nothing is stored or sent.
    static let script = """
        (function () {
          var initial = JSON.parse(document.getElementById('initial-labels').textContent);
          function collect() {
            return initial.map(function (entry, i) {
              var row = document.getElementById('line-' + i);
              var checked = row.querySelector('input[type=radio]:checked');
              return {
                cv: entry.cv, person: entry.person, line: entry.line, wording: entry.wording,
                mark: checked ? checked.value : null,
                correction: row.querySelector('textarea').value,
                note: row.querySelector('input[type=text]').value
              };
            });
          }
          document.getElementById('save').addEventListener('click', function () {
            var blob = new Blob([JSON.stringify(collect(), null, 2) + '\\n'], { type: 'application/json' });
            var link = document.createElement('a');
            link.href = URL.createObjectURL(blob);
            link.download = 'labels.json';
            document.body.appendChild(link);
            link.click();
            link.remove();
          });
        })();
        """
}
