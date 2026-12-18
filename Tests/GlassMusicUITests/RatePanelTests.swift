import XCTest

/// 倍速调节回归：经典样式的「更多」面板与 Apple Music 样式的「⋯」菜单里，
/// 0.75x 与 1x 必须能点中并切换（线上反馈过「1x / 0.75x 不能调节」）。
final class RatePanelTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// 演示模式点歌并进入播放页（迷你播放器按坐标点击），然后等待「更多」入口出现；
    /// 找不到时截图并打印当前按钮清单，方便在 CI 日志里定位是哪一层没出现。
    private func openPlayerAndFindMore(app: XCUIApplication, moreIdentifier: String, style: String) -> XCUIElement {
        let libraryTab = app.tabBars.buttons["音乐库"].firstMatch
        XCTAssertTrue(libraryTab.waitForExistence(timeout: 15), "没有找到「音乐库」Tab")
        libraryTab.tap()

        let playlistRow = app.staticTexts["演示歌单"].firstMatch
        XCTAssertTrue(playlistRow.waitForExistence(timeout: 15), "音乐库里没有「演示歌单」")
        playlistRow.tap()

        let song = UITestSupport.element(app, "song-netease--1")
        XCTAssertTrue(song.waitForExistence(timeout: 15), "歌单里没有演示歌曲行")
        song.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let miniPlayer = UITestSupport.element(app, "mini-player")
        XCTAssertTrue(miniPlayer.waitForExistence(timeout: 20), "点歌后没有出现迷你播放器")
        // iOS 26 的底部配件迷你播放器在 XCUITest 中偶发报告零尺寸 frame，直接点底栏配件位置；
        // 配件有入场动画，等一下再点，没打开就再点一次
        sleep(1)
        let more = UITestSupport.element(app, moreIdentifier)
        for _ in 0..<3 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.86)).tap()
            if more.waitForExistence(timeout: 6) { break }
            sleep(1)
        }
        UITestSupport.snapshot(app, name: "rate-player-open-\(style)", test: self)

        if !more.exists {
            let buttons = app.descendants(matching: .button).allElementsBoundByIndex.prefix(40)
            let texts = app.staticTexts.allElementsBoundByIndex.prefix(30).map(\.label)
            let dump = "buttons=" + buttons.map { "\($0.identifier)|\($0.label)" }.joined(separator: " ; ") + " || texts=" + texts.joined(separator: " ; ")
            XCTFail("\(style) 播放页没有找到 \(moreIdentifier)｜\(String(dump.prefix(1500)))")
        }
        return more
    }

    func testPlayerSettingsScrollsWithoutExpandingMediumSheet() throws {
        guard #available(iOS 16, *) else { throw XCTSkip("需要支持半屏的系统") }
        let app = XCUIApplication()
        app.launchArguments += ["-beans.playerSettings.playbackExpanded", "YES"]
        UITestSupport.launchDemo(app)
        openPlayerAndFindMore(app: app, moreIdentifier: "player-more", style: "classic").tap()
        let open = UITestSupport.element(app, "player-settings-open")
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()

        let list = app.scrollViews["player-settings-scroll"].firstMatch
        let first = UITestSupport.element(app, "player-settings-section-播放")
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        let initial = list.frame
        XCTAssertGreaterThan(initial.minY, app.frame.height * 0.3)
        XCTAssertTrue(first.isHittable)
        list.swipeUp()
        XCTAssertEqual(list.frame.minY, initial.minY, accuracy: 10, "滑动选项不应展开面板")
        XCTAssertFalse(first.exists && first.isHittable, "设置列表应向上滚动")
    }

    func testClassicMorePanelRateButtonsSelect() throws {
        let app = XCUIApplication()
        UITestSupport.launchDemo(app)
        let more = openPlayerAndFindMore(app: app, moreIdentifier: "player-more", style: "classic")
        more.tap()

        let rate075 = UITestSupport.element(app, "rate-0.75x")
        let rate1 = UITestSupport.element(app, "rate-1x")
        XCTAssertTrue(rate075.waitForExistence(timeout: 10), "「更多」面板里没有 0.75x 按钮")
        XCTAssertTrue(rate1.waitForExistence(timeout: 5), "「更多」面板里没有 1x 按钮")
        UITestSupport.snapshot(app, name: "rate-panel-classic", test: self)
        XCTAssertTrue(rate075.isHittable, "0.75x 按钮不可点击（被其它视图盖住）frame=\(rate075.frame)")
        XCTAssertTrue(rate1.isHittable, "1x 按钮不可点击（被其它视图盖住）frame=\(rate1.frame)")

        rate075.tap()
        XCTAssertEqual(rate075.value as? String, "selected", "点 0.75x 后没有被选中")
        rate1.tap()
        XCTAssertEqual(rate1.value as? String, "selected", "点 1x 后没有被选中")
        XCTAssertEqual(rate075.value as? String, "unselected", "切到 1x 后 0.75x 仍显示选中")
        UITestSupport.snapshot(app, name: "rate-panel-classic-after", test: self)
    }

    func testAppleMusicMenuRateOptionsSelect() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-beans.coverPlayerStyle", "appleMusic"]
        UITestSupport.launchDemo(app)
        let more = openPlayerAndFindMore(app: app, moreIdentifier: "reference-more", style: "applemusic")
        more.tap()

        let rate075 = app.buttons["0.75x"].firstMatch
        XCTAssertTrue(rate075.waitForExistence(timeout: 10), "「⋯」菜单里没有 0.75x")
        UITestSupport.snapshot(app, name: "rate-menu-applemusic", test: self)
        rate075.tap()

        // 重新打开菜单：0.75x 应带 ✓，1x 不带
        more.tap()
        let checked075 = app.buttons["0.75x  ✓"].firstMatch
        XCTAssertTrue(checked075.waitForExistence(timeout: 10), "选了 0.75x 后菜单里没有标记 ✓")
        let rate1 = app.buttons["1x"].firstMatch
        XCTAssertTrue(rate1.waitForExistence(timeout: 5), "菜单里没有 1x")
        rate1.tap()

        more.tap()
        XCTAssertTrue(app.buttons["1x  ✓"].firstMatch.waitForExistence(timeout: 10), "选了 1x 后菜单里没有标记 ✓")
        XCTAssertEqual(app.buttons["0.75x  ✓"].firstMatch.exists, false, "切到 1x 后 0.75x 仍标记 ✓")
        UITestSupport.snapshot(app, name: "rate-menu-applemusic-after", test: self)
    }
}
