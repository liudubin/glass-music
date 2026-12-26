import XCTest
@testable import GlassMusic

final class SearchGatewayTests: XCTestCase {
    private let enabledKey = "glass.search.relay"

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: enabledKey)
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: enabledKey)
        super.tearDown()
    }

    func testRelayIsOptInWhenUnset() {
        XCTAssertFalse(SearchGateway.isEnabled, "未设置时默认直连")
        UserDefaults.standard.set(true, forKey: enabledKey)
        XCTAssertTrue(SearchGateway.isEnabled)
        UserDefaults.standard.set(false, forKey: enabledKey)
        XCTAssertFalse(SearchGateway.isEnabled)
    }

    func testRelayURLUsesHTTPS() {
        XCTAssertEqual(SearchGateway.relayURL.scheme, "https")
        XCTAssertEqual(SearchGateway.relayURL.host, "glassmusic.xin")
        XCTAssertEqual(SearchGateway.relayURL.path, "/glassmusic/api/relay")
    }
}
