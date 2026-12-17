import Foundation
import Testing
@testable import Tern

struct BrowseForMeTests {
    private let pages = BrowseEvidence([
        "Quick brownies\nThis recipe takes 30 minutes and uses two cups of sugar with melted butter and walnuts.",
        "Holiday brownies\nPine cone brownies are a festive dessert with a playful design for holiday parties.",
    ])

    private func answer(_ written: [BrowseQuestion: String], isComplete: Bool = true) -> BrowseAnswer {
        BrowseAnswer(written, evidence: pages, isComplete: isComplete)
    }

    @Test func readsEveryPart() {
        let answer = answer([
            .overview: "It comes down to time. The quick ones take 30 minutes [1], [2].",
            .ways: """
                **Pick your occasion**

                - **Quick**: Ready in 30 minutes with melted butter and walnuts. [1]
                - **Festive**: A playful design for holiday parties [2].
                """,
            .picks: "- **Pine cone brownies** – The festive dessert to bring. [2]",
            .tips: "- Melted butter and walnuts go into the quick recipe. [1]",
            .next: "- **Quick brownie recipes**: More like these\n- \"Holiday baking ideas\"\n- Holiday baking ideas",
        ])
        #expect(answer.overview == "It comes down to time. The quick ones take 30 minutes.")
        #expect(answer.heading == "Pick your occasion")
        #expect(answer.ways.map(\.title) == ["Quick", "Festive"])
        #expect(answer.ways.map(\.detail) == ["Ready in 30 minutes with melted butter and walnuts.", "A playful design for holiday parties."])
        #expect(answer.ways.map(\.source) == [0, 1])
        #expect(answer.picks.map(\.title) == ["Pine cone brownies"])
        #expect(answer.tips.map(\.title) == [""])
        #expect(answer.next == ["Quick brownie recipes", "Holiday baking ideas"])
    }

    @Test func neverShowsOnlyALink() {
        #expect(answer([.picks: "- **Quick brownies** [1]\n- **Pine cone brownies**: [2]"]).picks.isEmpty)
    }

    @Test func oneWrongNumberCostsOnlyItsSentence() {
        #expect(answer([.overview: "Quick ones use melted butter. They take 45 minutes."]).overview == "Quick ones use melted butter.")
        let way = answer([.ways: "- **Quick**: Uses melted butter and walnuts. It takes 45 minutes. [1]"]).ways.first
        #expect(way?.detail == "Uses melted butter and walnuts.")
    }

    @Test func leavesOutWhatNoPageSays() {
        let ways = """
            - **Sourdough bread**: Needs a starter that ferments overnight. [2]
            - **Pine cone brownies**: A festive dessert for holiday parties. [2]
            - **Pine cone brownies**: A playful design for holiday parties. [2]
            """
        #expect(answer([.ways: ways]).ways.map(\.detail) == ["A festive dessert for holiday parties."])
    }

    @Test func correctsAWrongPageNumber() {
        for cited in [0, 7, nil] {
            #expect(BrowseAnswer.source(of: "Pine cone brownies: A festive dessert for holiday parties", cited: cited, in: pages) == 1)
        }
    }

    @Test func linksAPickToThePageNamedLikeIt() {
        let pages = BrowseEvidence([
            "Classic dessert\nSeriously fudgy brownies are dense and rich with deep chocolate.",
            "Seriously Fudgy Brownies\nThey are dense, with chocolate.",
        ])
        #expect(BrowseAnswer.source(of: "Dense and rich with deep chocolate.", named: "Seriously Fudgy Brownies", cited: 0, in: pages) == 1)
    }

    @Test func holdsTheLastLineUntilItsDone() {
        let ways = "- **Quick**: Ready in 30 minutes with melted butter. [1]\n- **Festive**: A playful"
        #expect(answer([.ways: ways], isComplete: false).ways.count == 1)
        // It's done once the next part has started.
        #expect(answer([.ways: ways + " design.", .tips: ""], isComplete: false).ways.count == 2)
    }

    @Test func dropsASentenceThatWasCutOff() {
        #expect(BrowseAnswer.finished("They keep well. Store them in an") == "They keep well.")
        #expect(BrowseAnswer.finished("No end in sight") == "No end in sight")
    }

    @Test(arguments: [
        ("Baked until crisp. [22]", "Baked until crisp."),
        ("Ten gifts to surprise, page [3].", "Ten gifts to surprise."),
        ("A playful topping, featured in [2].", "A playful topping."),
        ("Cooks evenly, found on page [1].", "Cooks evenly."),
        ("Cooks evenly, found [1].", "Cooks evenly."),
        ("It adds depth—[3].", "It adds depth."),
        ("It adds depth. [none]", "It adds depth."),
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

    @Test func findsWhatPagesHaveInCommon() {
        let themes = Passages.themes(in: ["The fudgy brownie has a dense texture.", "A fudgy texture needs more butter.", "Walnuts add crunch."], for: "brownie")
        #expect(themes["fudgy"] != nil)
        #expect(themes["brownie"] == nil)
        #expect(themes["walnut"] == nil)
    }

    @Test func asksForPicksOnlyWhenThereAreSome() {
        #expect(BrowseQuestion.Kind(reply: " Ideas\n") == .ideas)
        #expect(BrowseQuestion.Kind(reply: "I can't help with that") == .answer)
        #expect(BrowseQuestion.Kind.ideas.questions.contains(.picks))
        #expect(!BrowseQuestion.Kind.answer.questions.contains(.picks))
    }
}
