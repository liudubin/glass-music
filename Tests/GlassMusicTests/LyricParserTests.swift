import XCTest
@testable import GlassMusic

final class LyricParserTests: XCTestCase {
    func testParsesSortedLinesWithTranslation() {
        let lines = LyricParser.parse("[00:02.50]World\n[00:01.00]Hello", translationRaw: "[00:01.00]你好")
        XCTAssertEqual(lines.map(\.text), ["Hello", "World"])
        XCTAssertEqual(lines.first?.translation, "你好")
        XCTAssertEqual(lines.first?.time ?? 0, 1.0, accuracy: 0.001)
        XCTAssertEqual(lines.last?.time ?? 0, 2.5, accuracy: 0.001)
    }

    func testOffsetTagShiftsTime() {
        let lines = LyricParser.parse("[offset:500]\n[00:01.00]A")
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines.first?.time ?? 0, 1.5, accuracy: 0.001)
    }

    func testMultipleTimestampsOnOneLine() {
        let lines = LyricParser.parse("[00:01.00][00:03.00]A")
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines.map(\.text), ["A", "A"])
    }

    func testIgnoresMalformedLines() {
        let lines = LyricParser.parse("[ti:Song]\nplain text without time\n[00:05.20]Ok")
        XCTAssertEqual(lines.map(\.text), ["Ok"])
    }

    func testStripsAllTimestampFormatsAcceptedByParser() {
        let lines = LyricParser.parse(
            "[1:02.00]One-digit minute\n[00:01:50]Colon fraction\n[100:00.00]Three-digit minute\n[00:03.25]Normal"
        )
        XCTAssertEqual(lines.map(\.text), ["Colon fraction", "Normal", "One-digit minute", "Three-digit minute"])
        XCTAssertEqual(lines.map(\.time), [1.5, 3.25, 62.0, 6000.0])
    }

    func testTranslationMatchesSameTimeAcrossTimestampFormats() {
        let lines = LyricParser.parse("[1:02.00]Hello", translationRaw: "[01:02.00]你好")
        XCTAssertEqual(lines.first?.text, "Hello")
        XCTAssertEqual(lines.first?.translation, "你好")
    }
}
