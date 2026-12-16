import Foundation
import Testing
@testable import Tern

struct BrowseForMeTests {
    private let pages = [
        "Quick brownies\nThis recipe takes 30 minutes and uses two cups of sugar with melted butter and walnuts.",
        "Holiday brownies\nPine cone brownies are a festive dessert with a playful design for holiday parties.",
    ]

    @Test func readsFindsWithTheirPages() {
        let answer = BrowseAnswer(summary: "They take 30 minutes [1], [2].", finds: """
            Here are some finds:
            - **Quick brownies**: Ready in 30 minutes with melted butter and walnuts. [1]
            - **Pine cone brownies**: A festive dessert for holiday parties [2].
            """, evidence: pages, isComplete: true)
        #expect(answer.summary == "They take 30 minutes.")
        #expect(answer.finds.map(\.title) == ["Quick brownies", "Pine cone brownies"])
        #expect(answer.finds.map(\.detail) == ["Ready in 30 minutes with melted butter and walnuts.", "A festive dessert for holiday parties."])
        #expect(answer.finds.map(\.source) == [0, 1])
    }

    @Test func readsLinesWrittenOtherWays() {
        let answer = BrowseAnswer(summary: "", finds: """
            - **Quick brownies** [1]
            - **Pine cone brownies** – A festive dessert. [2]
            - Uses melted butter and walnuts. [1]
            """, evidence: pages, isComplete: true)
        #expect(answer.finds.map(\.title) == ["Quick brownies", "Pine cone brownies", ""])
        #expect(answer.finds.map(\.detail) == ["", "A festive dessert.", "Uses melted butter and walnuts."])
    }

    @Test func correctsAWrongPageNumber() {
        #expect(BrowseAnswer.source(of: "Pine cone brownies: A festive dessert for holiday parties", cited: 0, in: pages) == 1)
        #expect(BrowseAnswer.source(of: "Pine cone brownies: A festive dessert for holiday parties", cited: 7, in: pages) == 1)
        #expect(BrowseAnswer.source(of: "Pine cone brownies: A festive dessert for holiday parties", cited: nil, in: pages) == 1)
    }

    @Test func leavesOutWhatNoPageSays() {
        let finds = """
            - **Quick brownies**: Ready in 45 minutes with melted butter and walnuts. [1]
            - **Sourdough bread**: Needs a starter that ferments overnight. [2]
            - **Pine cone brownies**: A festive dessert for holiday parties. [2]
            - **Pine cone brownies**: A playful design for holiday parties. [2]
            """
        let answer = BrowseAnswer(summary: "They take 45 minutes.", finds: finds, evidence: pages, isComplete: true)
        #expect(answer.summary.isEmpty)
        #expect(answer.finds.map(\.detail) == ["A festive dessert for holiday parties."])
    }

    @Test func holdsTheLastLineUntilItsDone() {
        let finds = "- **Quick brownies**: Ready in 30 minutes with melted butter. [1]\n- **Pine cone brownies**: A festive"
        #expect(BrowseAnswer(summary: "", finds: finds, evidence: pages, isComplete: false).finds.count == 1)
    }

    @Test(arguments: [
        ("Baked until crisp. [22]", "Baked until crisp."),
        ("Ten gifts to surprise, page [3].", "Ten gifts to surprise."),
        ("A playful topping, featured in [2].", "A playful topping."),
        ("Cooks evenly, found on page [1].", "Cooks evenly."),
        ("Cooks evenly, found [1].", "Cooks evenly."),
        ("Ready in 20 minutes [1, 2].", "Ready in 20 minutes."),
        ("Opened again (2025).", "Opened again (2025)."),
    ])
    func takesPageNumbersOut(text: String, expected: String) {
        #expect(BrowseAnswer.withoutCitations(text) == expected)
    }

    @Test func picksPassagesAboutTheSearch() {
        let filler = (1...40).map { "Paragraph \($0) is about something else entirely, like the weather or a long drive home." }
        let text = (filler.prefix(30) + ["Remove a wine stain from carpet with two parts hydrogen peroxide and one part dish soap."] + filler.suffix(10))
            .joined(separator: "\n")
        let picked = Passages.select(from: text, for: "how to remove red wine stains from carpet", limit: 900)
        #expect(picked.contains("hydrogen peroxide"))
        #expect(picked.count <= 900)
        #expect(Passages.terms(in: "best brownie recipes") == ["brownie", "recipe"])
    }
}
