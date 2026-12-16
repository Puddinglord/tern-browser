import Foundation
import Testing
@testable import Tern

struct SearchEngineTests {
    @Test(arguments: [
        (SearchEngine.duckDuckGo, "https://duckduckgo.com/?q=arctic%20tern"),
        (.google, "https://www.google.com/search?q=arctic%20tern"),
        (.bing, "https://www.bing.com/search?q=arctic%20tern"),
        (.kagi, "https://kagi.com/search?q=arctic%20tern"),
    ])
    func buildsSearchURL(engine: SearchEngine, expected: String) {
        #expect(engine.searchURL(for: "arctic tern").absoluteString == expected)
    }

    @Test(arguments: ["a&b=c", "c++", "50% off", "a#b", "what? why/how", "naïve 日本"])
    func keepsSpecialCharacters(query: String) {
        for engine in SearchEngine.allCases where engine != .custom {
            let items = URLComponents(url: engine.searchURL(for: query), resolvingAgainstBaseURL: false)?.queryItems
            #expect(items?.first { $0.name == "q" }?.value == query)
            #expect(items?.count == 1)
        }
    }

    @Test func usesCustomTemplate() {
        let url = SearchEngine.custom.searchURL(for: "a b", customTemplate: " https://search.example/find?term=%s&lang=en ")
        #expect(url.absoluteString == "https://search.example/find?term=a%20b&lang=en")
    }

    @Test(arguments: ["", "https://search.example/", "%s", "javascript:alert(%s)", "ftp://search.example/%s", "https:///%s"])
    func fallsBackWhenTemplateIsUnusable(template: String) {
        #expect(!SearchEngine.isValidTemplate(template))
        #expect(SearchEngine.custom.searchURL(for: "tern", customTemplate: template).host() == "duckduckgo.com")
    }

    @Test func parsesSuggestions() {
        #expect(Suggestions.parse(Data(#"["te",["tern","tennis"],[],{"x":1}]"#.utf8)) == ["tern", "tennis"])
        #expect(Suggestions.parse(Data("<html>".utf8)).isEmpty)
        #expect(Suggestions.parse(Data(#"{"a":1}"#.utf8)).isEmpty)
    }
}
