import Foundation
import Testing
@testable import Tern

struct AddressInputTests {
    @Test(arguments: [
        ("example.com", "https://example.com"),
        ("  example.com  ", "https://example.com"),
        ("www.example.co.uk/path?q=1#top", "https://www.example.co.uk/path?q=1#top"),
        ("http://example.com", "http://example.com"),
        ("HTTPS://Example.com", "HTTPS://Example.com"),
        ("example.com:8080/a", "https://example.com:8080/a"),
        ("localhost", "http://localhost"),
        ("localhost:3000/app", "http://localhost:3000/app"),
        ("192.168.1.1", "http://192.168.1.1"),
        ("[::1]:8080", "http://[::1]:8080"),
        ("xn--bcher-kva.example", "https://xn--bcher-kva.example"),
        ("example.js/docs", "https://example.js/docs"),
    ])
    func recognizesAddresses(input: String, expected: String) {
        #expect(AddressInput(input) == .url(URL(string: expected)!))
    }

    @Test(arguments: [
        "terns", "how do terns migrate", "example.com opening hours", "what is example.com?", "3.14", "1.2.3",
        "300.1.1.1", "node.js", "index.html", "me@example.com", "e.g.", "..", ".com", "-a.com", "a..com",
        "example.com:99999", "example.com:abc", "https://", "mailto:me@example.com", "note: buy milk", "C++",
    ])
    func treatsEverythingElseAsSearch(input: String) {
        #expect(AddressInput(input) == .search(input))
    }

    @Test(arguments: ["", "   ", "\n"])
    func ignoresEmptyText(input: String) {
        #expect(AddressInput(input) == nil)
    }

    @Test func handlesInternationalDomains() {
        guard case .url(let url) = AddressInput("bücher.example") else {
            Issue.record("Expected an address")
            return
        }
        #expect(url.scheme == "https")
        #expect(url.host()?.contains("cher") == true)
    }
}
