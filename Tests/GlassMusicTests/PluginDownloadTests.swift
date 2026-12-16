import XCTest
@testable import GlassMusic

final class PluginDownloadTests: XCTestCase {
    func testPluginDownloadPreservesRequiredHeaders() throws {
        let source = try XCTUnwrap(ResolvedDownloadURL.pluginSource([
            "url": "https://audio.example.com/song.flac",
            "headers": ["Referer": "https://example.com", "Authorization": "test-token"]
        ], quality: .flac))
        XCTAssertEqual(source.url.host, "audio.example.com")
        XCTAssertEqual(source.headers["Referer"], "https://example.com")
        XCTAssertEqual(source.headers["Authorization"], "test-token")
        XCTAssertEqual(source.actualQuality, .flac)
    }

    func testExplicitUserAgentReplacesHeaderRegardlessOfCase() throws {
        let source = try XCTUnwrap(ResolvedDownloadURL.pluginSource([
            "url": "https://example.com/song.mp3",
            "headers": ["user-agent": "old"],
            "userAgent": "plugin-agent"
        ], quality: .kb320))
        XCTAssertEqual(source.headers, ["User-Agent": "plugin-agent"])
    }

    func testRejectsMissingAndNonHTTPDownloadURLs() {
        for raw in [[:], ["url": "/song.mp3"], ["url": "file:///private/song.mp3"]] {
            XCTAssertNil(ResolvedDownloadURL.pluginSource(raw, quality: .kb128))
        }
    }
}
