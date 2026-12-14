import XCTest

/// UI 测试公共工具：以演示模式启动 App，并把截图同时写入 xcresult 附件与指定目录。
enum UITestSupport {
    static var screenshotDirectory: String {
        ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? NSTemporaryDirectory()
    }

    /// 演示模式启动：注入本地演示歌曲，不联网、不登录。
    static func launchDemo(_ app: XCUIApplication) {
        app.launchArguments += ["-UITestMode"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "App 未在 30 秒内进入前台")
    }

    /// 保存截图：附件（xcresult）+ 文件（CI 通过 TEST_RUNNER_SCREENSHOT_DIR 收集）。
    static func snapshot(_ app: XCUIApplication, name: String, test: XCTestCase, file: StaticString = #filePath, line: UInt = #line) {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        test.add(attachment)

        let dir = URL(fileURLWithPath: screenshotDirectory, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        do {
            try shot.pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
        } catch {
            // 写文件失败不影响测试结论（xcresult 里仍有附件）
            print("screenshot \(name) not written: \(error)")
        }
    }

    static func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }
}
