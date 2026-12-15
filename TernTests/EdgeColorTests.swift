import Testing
@testable import Tern

struct EdgeColorTests {
    private let white = EdgeColor.Pixel(255, 255, 255), black = EdgeColor.Pixel(20, 20, 20), gray = EdgeColor.Pixel(230, 230, 230)

    /// An edge where every row looks the same.
    private func edge(_ pixel: (Int) -> EdgeColor.Pixel) -> [EdgeColor.Pixel] {
        (0..<EdgeColor.columns * EdgeColor.rows).map { pixel($0 % EdgeColor.columns) }
    }

    @Test func headerColorWinsOverItsTextAndIcons() {
        #expect(EdgeColor.color(of: edge { (8..<14).contains($0) ? white : black }, mixed: false) == black)
    }

    @Test func wideButtonPassingByIsIgnored() {
        #expect(EdgeColor.color(of: edge { (1..<31).contains($0) ? gray : white }, mixed: false) == white)
    }

    @Test func mostOfTheEdgeDecidesWhenTheSidesDiffer() {
        #expect(EdgeColor.color(of: edge { $0 == 0 ? white : black }, mixed: false) == black)
    }

    @Test func thinProgressLineIsIgnored() {
        let pixels = edge { _ in black } + Array(repeating: white, count: EdgeColor.columns * 2)
        #expect(EdgeColor.color(of: pixels, mixed: false) == black)
    }

    @Test func photoIsAveragedOnlyWhenAsked() {
        let photo = edge { EdgeColor.Pixel($0 * 8, $0 * 8, $0 * 8) }
        #expect(EdgeColor.color(of: photo, mixed: false) == nil)
        #expect(EdgeColor.color(of: photo, mixed: true) == EdgeColor.Pixel(124, 124, 124))
    }

    @Test func nothingDrawnGivesNoColor() {
        #expect(EdgeColor.color(of: [], mixed: true) == nil)
    }

    @Test func iconsGiveTheirStrongestColor() {
        let white = EdgeColor.Pixel(255, 255, 255), black = EdgeColor.Pixel(0, 0, 0)
        let red = EdgeColor.Pixel(200, 20, 30), blue = EdgeColor.Pixel(20, 40, 220)
        #expect(EdgeColor.accent(in: Array(repeating: white, count: 60) + Array(repeating: red, count: 30) + Array(repeating: blue, count: 10)) == red)
        #expect(EdgeColor.accent(in: Array(repeating: white, count: 50) + Array(repeating: black, count: 50)) == nil)
    }
}
