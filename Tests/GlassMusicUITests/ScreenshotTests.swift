import XCTest

/// 截图套件：四个 Tab + 演示歌单 + 播放页 + 账号面板 + 设置页。
/// 亮色 / 暗色由 CI 用 `simctl ui booted appearance` 切换后各跑一次。
final class ScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    func testCaptureMainScreens() throws {
        let app = XCUIApplication()
        UITestSupport.launchDemo(app)
        sleep(2)
        UITestSupport.snapshot(app, name: "01-discover", test: self)

        tapTab(app, "搜索")
        sleep(1)
        UITestSupport.snapshot(app, name: "02-search", test: self)

        tapTab(app, "我的")
        sleep(1)
        UITestSupport.snapshot(app, name: "03-profile", test: self)

        tapTab(app, "音乐库")
        sleep(1)
        UITestSupport.snapshot(app, name: "04-library", test: self)

        let playlistRow = app.staticTexts["演示歌单"].firstMatch
        if playlistRow.waitForExistence(timeout: 10) {
            playlistRow.tap()
            sleep(1)
            UITestSupport.snapshot(app, name: "05-demo-playlist", test: self)
            let song = UITestSupport.element(app, "song-netease--1")
            if song.waitForExistence(timeout: 10) {
                song.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                let miniPlayer = UITestSupport.element(app, "mini-player")
                if miniPlayer.waitForExistence(timeout: 20) {
                    // 底部配件在 XCUITest 中可能报告零尺寸 frame，按坐标点击
                    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.86)).tap()
                    if app.staticTexts["晨光"].firstMatch.waitForExistence(timeout: 15) {
                        sleep(2)
                        UITestSupport.snapshot(app, name: "06-player", test: self)
                    }
                }
            }
        }

        // 播放页是全屏 cover：重新启动后进入账号面板与设置页
        app.terminate()
        UITestSupport.launchDemo(app)
        tapTab(app, "我的")
        sleep(1)

        let accountCard = UITestSupport.element(app, "profile-account-card")
        if accountCard.waitForExistence(timeout: 10) {
            accountCard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            sleep(2)
            UITestSupport.snapshot(app, name: "07-accounts", test: self)
            let done = app.buttons["完成"].firstMatch
            if done.waitForExistence(timeout: 5) { done.tap() }
            sleep(1)
        }

        let settings = UITestSupport.element(app, "profile-settings-button")
        if settings.waitForExistence(timeout: 10) {
            settings.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            sleep(2)
            UITestSupport.snapshot(app, name: "08-settings", test: self)
        }
    }

    private func tapTab(_ app: XCUIApplication, _ label: String) {
        let tab = app.tabBars.buttons[label].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 15), "没有找到「\(label)」Tab")
        tab.tap()
    }
}
