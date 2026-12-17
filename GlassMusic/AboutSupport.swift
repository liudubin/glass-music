import SwiftUI
import UIKit

// MARK: - 更新日志

struct VersionLog: Identifiable {
    let id: String
    let version: String
    let title: String
    let features: [String]
    let fixes: [String]
}

enum ChangelogStore {
    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.1.8"
    }

    static let logs: [VersionLog] = [
        VersionLog(
            id: "2.1.8",
            version: "2.1.8",
            title: "液态玻璃回归与倍速面板修复",
            features: [
                "「默认液态 / Apple 简洁」样式下，卡片、列表与面板恢复 Liquid Glass 实时折射效果（iOS 26）；2.1.5 为了滚动帧率把它全局关掉改成了磨砂材质，导致选了液态样式看到的也全是磨砂面板",
                "我的 → 设置 → 全局 UI 样式新增「液态玻璃实时折射」开关（默认开启）：觉得滑动掉帧时关掉即可换回轻量磨砂材质"
            ],
            fixes: [
                "修复播放页「更多」面板里 0.75x 与 1x 两个倍速按钮点不中：面板改为挂在播放页最顶层，不再被顶部标题 / 提示条盖住；每格点击区域改为整格矩形"
            ]
        ),
        VersionLog(
            id: "2.1.7",
            version: "2.1.7",
            title: "内置默认更新服务器与回退",
            features: [
                "默认更新服务器改为 http://8.163.69.242/glassmusic/update.json，检查更新与本地下载 IPA 都走自己的服务器",
                "更新服务器设置里可随时改为其他地址、切回 GitHub 官方，或一键恢复默认服务器"
            ],
            fixes: [
                "自定义更新服务器不可用时自动回退 GitHub Releases（两方都失败才提示失败并说明原因）"
            ]
        ),
        VersionLog(
            id: "2.1.6",
            version: "2.1.6",
            title: "自定义更新服务器与更新检测修复",
            features: [
                "设置 → 关于与支持 → 更新服务器：可填写自己的更新服务器（JSON）地址，检查更新与本地下载 IPA 都走这个服务器；留空则使用 GitHub 官方",
                "服务器兼容简化 JSON（version / build / ipa_url / notes）与 GitHub Releases 格式（含 assets）",
                "检查更新支持对比构建号：同一版本重新打包（构建号变大）也会提示更新"
            ],
            fixes: [
                "修复软件检测不到更新的问题",
                "检查更新失败时会显示具体原因，方便确认是网络还是服务器配置问题"
            ]
        ),
        VersionLog(
            id: "2.1.5",
            version: "2.1.5",
            title: "标签切换动画进一步调慢与倍速修复",
            features: [
                "底部标签切换动画进一步调慢：缩放回弹过渡约 0.85 秒弹簧，更舒缓"
            ],
            fixes: [
                "修复倍速调节失效：倍速同时写入播放器 defaultRate，缓冲恢复 / 来电结束 / 后台返回 / 切歌后都保持所选倍速（之前会被系统重置回 1.0）",
                "倍速按钮改为两行网格排列（之前只有最左 0.5x 与最右 2x 能点中），每个档位都能切换",
                "Apple Music 播放页的「⋯」菜单直接列出各倍速选项并标记当前倍速",
                "优化所有界面滑动掉帧：卡片与列表不再叠加 Liquid Glass 实时折射效果，改用轻量磨砂材质；卡片阴影收敛",
                "修复「编辑音源」页面（含长脚本编辑器）滑动 / 输入掉帧"
            ]
        ),
        VersionLog(
            id: "2.1.4",
            version: "2.1.4",
            title: "标签切换动画节奏与播放修复",
            features: [
                "底部标签切换动画调慢：缩放回弹过渡更舒缓（约 0.52 秒弹簧）",
                "检查更新支持在 App 内直接下载最新 IPA 到本地（完成后可分享 / 保存 / 用签名工具打开）",
                "播放器设置新增「后台播放」开关（默认开启）：锁屏 / 切到其他 App 时继续播放"
            ],
            fixes: [
                "修复 Apple Music 按钮样式下中间暂停键向下偏移 14pt、放大 5% 的错位问题",
                "修复倍速按钮过宽被裁掉导致 1.75x / 2x 无法点击；倍速显示更精确（1.25x / 1.75x）",
                "修复听歌时长不准：只统计真正出声的时间（缓冲 / 暂停不计），后台与锁屏播放也能准确累计",
                "优化播放器设置界面滑动卡顿：设置页独立全屏呈现，卡片不再叠加 Liquid Glass 实时效果",
                "修复切换自定义头像后，主页 / 详情页 / 我的头像不实时更新的问题",
                "修复标签切换动画的编译错误（泛型类型中的静态存储属性）"
            ]
        ),
        VersionLog(
            id: "2.1.3",
            version: "2.1.3",
            title: "标签切换动画防闪修复",
            features: [
                "底部标签切换改为轻微缩放入场动画（不再改变页面透明度）"
            ],
            fixes: [
                "修复切换标签时页面瞬间发白 / 变暗（看起来像闪一下）的问题",
                "首次加载标签时同样只做轻微缩放入场；从播放页 / 设置页等全屏页面返回不会重复动画"
            ]
        ),
        VersionLog(
            id: "2.1.2",
            version: "2.1.2",
            title: "标签切换动画与稳定性修复",
            features: [
                "底部标签切换新增柔和过渡动画：页面内容淡入、上浮并轻微缩放（约 0.34 秒弹簧）"
            ],
            fixes: [
                "修复切换标签时页面短暂空白 / 变暗（像闪一下）的问题：不再在切换瞬间重置页面透明度",
                "修复播放进度 / 歌词偶尔不刷新；封面预取不再重复下载，开始播放最多等待约 0.45 秒",
                "修复底部标签栏排序、长按菜单与滑动返回的若干边界问题",
                "修复清理缓存 / 详情缓存写回竞态与缓存大小重复统计；进入后台时立即保存累计听歌时长",
                "更新检查跳过预发布版本，检查更新可正确识别正式发行版"
            ]
        ),
        VersionLog(
            id: "2.1.1",
            version: "2.1.1",
            title: "侧滑返回与细节修复",
            features: [
                "返回动画改为侧滑 + 视差：详情页 / 歌单使用系统原生推入转场，设置 / 播放器 / 自定义字体等全屏页使用双快照视差滑出",
                "二级菜单与弹窗统一使用磨砂玻璃背景（主页 / 搜索 / 音乐库 / 我的 仍保留自定义壁纸）",
                "设置 → 外观与界面新增「底部标签栏排序」，可拖动调整顺序并恢复默认",
                "设置页脚移除 AI 字样；App 图标更新"
            ],
            fixes: [
                "修复返回动画结束时的闪一下（状态栏遮挡 / 下层快照时机 / 收尾淡出）",
                "修复底部标签栏排序「恢复默认」不生效",
                "修复清理缓存按钮只能点击文字才能清理",
                "优化自定义头像：自动压缩到 512px 并缓存，避免大图反复解码卡顿",
                "修复主页缓存并发访问风险；缩短封面等待时间，加快开始播放"
            ]
        ),
        VersionLog(
            id: "2.1.0",
            version: "2.1.0",
            title: "体验优化与自定义增强",
            features: [
                "全新非液态极简渐变 App 图标；启动页去掉封面图，仅保留纯背景",
                "设置 → 外观与界面 → 底部标签栏排序：可拖动调整主页 / 搜索 / 音乐库 / 我的 顺序",
                "「我的」页波形图标可点击自定义头像（长按恢复账号头像）；移除 ID 与交流群入口",
                "内置聆澜音源（LX 脚本），首次启动自动加入并启用，可在「管理导入音源」中管理或移除",
                "投喂页新增赞赏二维码与投喂榜；问题反馈跳转 QQ 1293606314",
                "播放页「更多操作」与账号退出确认改为顶部玻璃面板",
                "设置页新增投喂入口与关于与支持：更新日志、检查更新、诊断与日志、缓存清理、免责声明、运行环境",
                "播放队列行距收紧；平台切换浮层滑动自动收起"
            ],
            fixes: [
                "修复播放时滑动屏幕掉帧（播放进度不再全局 5Hz 重绘）",
                "修复锁屏 / 灵动岛不显示歌曲封面：切歌与播放前预取封面并缓存",
                "修复弹层位置与「清理缓存」无反馈（全局 Toast 窗口 + 后台清理 + 面板内结果提示）",
                "修复使用第三方音源时会员提示重复弹出、内置音源与手动导入重复",
                "修复迷你播放器文字显示不全（紧凑控制按钮与自适应文字），保留上一首 / 下一首",
                "搜索页平台切换按钮改为圆形 Logo 按钮"
            ]
        ),
        VersionLog(
            id: "2.0.3",
            version: "2.0.3",
            title: "界面重做与播放修复",
            features: [
                "全新「我的」界面：个人卡片、听歌时长、音乐收藏、自定义字体入口",
                "设置页重新分组；设置搜索可用；新增音源与音质、播放来源、按网络选择音质",
                "支持导入多个自定义字体并随时切换，可调节全局字号",
                "今日推荐 / 榜单详情页改版：全宽封面、渐隐深色、透明顶栏 + 头像",
                "主页、音乐库、搜索的平台切换浮层改为显示各平台 Logo",
                "新增更新日志、检查更新、问题反馈、诊断与日志、缓存清理、免责声明、运行环境"
            ],
            fixes: [
                "修复网易云歌曲播放失败（eapi 被风控返回 -460，改用 weapi）",
                "修复锁屏与灵动岛不显示正在播放控件和封面",
                "修复歌曲列表行距过大、深色详情页歌名看不清",
                "修复播放器设置展开动画过快、设置搜索失效",
                "修复高刷新率开关无法关闭、自定义强调色未覆盖页面标题"
            ]
        ),
        VersionLog(
            id: "2.0.0",
            version: "2.0.0",
            title: "多平台与自定义",
            features: [
                "支持网易云音乐 / QQ 音乐 / 酷狗音乐多账号同时登录与切换",
                "支持 MusicFree 插件、LX 音源与 HTTP 订阅音源导入",
                "支持自定义壁纸、字体、字号、播放器布局",
                "120Hz 高刷新率优化"
            ],
            fixes: []
        )
    ]

    static var latest: VersionLog? { logs.first }
}

struct ChangelogSheet: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        BeansNavigationStack {
            ZStack {
                GlassBackdrop(frosted: true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("当前版本 v\(ChangelogStore.currentVersion)")
                            .font(BeansFont.appFont(12, .medium))
                            .foregroundStyle(Color.beansComment)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                        ForEach(ChangelogStore.logs) { log in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 8) {
                                    Text("v\(log.version)")
                                        .font(BeansFont.appFont(18, .bold))
                                        .foregroundStyle(Color.beansAmber)
                                    Text(LocalizedStringKey(log.title))
                                        .font(BeansFont.appFont(14, .semibold))
                                        .foregroundStyle(Color.beansLabel)
                                    Spacer(minLength: 0)
                                }
                                if !log.features.isEmpty {
                                    ForEach(log.features, id: \.self) { item in
                                        HStack(alignment: .top, spacing: 6) {
                                            Text("·")
                                            Text(LocalizedStringKey(item))
                                        }
                                        .font(BeansFont.appFont(13))
                                        .foregroundStyle(Color.beansSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                if !log.fixes.isEmpty {
                                    ForEach(log.fixes, id: \.self) { item in
                                        HStack(alignment: .top, spacing: 6) {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 10))
                                                .foregroundStyle(Color.beansAmber.opacity(0.8))
                                                .padding(.top, 3)
                                            Text(LocalizedStringKey(item))
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        .font(BeansFont.appFont(12.5))
                                        .foregroundStyle(Color.beansComment)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background { BeansGlass(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .beansScrollIndicatorsHidden()
            }
            .navigationTitle("更新日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 检查更新

struct UpdateChecker {
    static let repoPath = "liudubin/glass-music"
    static let releasePageURL = URL(string: "https://github.com/\(repoPath)/releases")!
    private static let releasesAPI = URL(string: "https://api.github.com/repos/\(repoPath)/releases?per_page=20")!

    /// 用户自定义更新服务器（完整 update.json URL）。存储约定：
    /// - 从未设置过 → 使用内置默认服务器；
    /// - 存空字符串 → 明确使用 GitHub 官方 Releases；
    /// - 存非空地址 → 使用该地址。
    static let serverURLKey = "beans.update.serverURL"

    /// 内置默认更新服务器（阿里云 ECS 广州）：可由用户在设置里修改或切回 GitHub
    static let builtInServerURLString = "http://8.163.69.242/glassmusic/update.json"

    static var customServerURL: URL? {
        let defaults = UserDefaults.standard
        let stored = defaults.object(forKey: serverURLKey) as? String
        let raw = (stored ?? builtInServerURLString)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty,
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else { return nil }
        return url
    }

    static var customServerDisplayText: String {
        guard let url = customServerURL else { return "GitHub 官方" }
        return url.host ?? url.absoluteString
    }

    struct ReleaseInfo {
        let version: String
        let name: String
        let body: String
        let htmlURL: URL
        /// Release 里的未签名 IPA 资源（用于 App 内直接下载到本地）
        let assetURL: URL?
        let assetName: String?
        /// 从 IPA 文件名解析出的构建号（GlassMusic-61-unsigned.ipa → 61）
        let buildNumber: Int?
    }

    enum CheckResult {
        case update(ReleaseInfo)
        case upToDate
        case failed(String?)

        var failureReason: String? {
            if case .failed(let reason) = self { return reason }
            return nil
        }
    }

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.1.8"
    }

    static var currentBuild: Int {
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
    }

    static func checkNow() async -> CheckResult {
        if let custom = customServerURL {
            do {
                let release = try await fetchCustomServerRelease(from: custom)
                return evaluate(release)
            } catch {
                BeansLogger.shared.log("自定义更新服务器失败：\(error.localizedDescription)，尝试回退 GitHub", level: .error)
                do {
                    let release = try await fetchLatestVersionedRelease()
                    return evaluate(release)
                } catch {
                    return .failed("自定义更新服务器：\(error.localizedDescription)\nGitHub：\(error.localizedDescription)")
                }
            }
        }
        do {
            return evaluate(try await fetchLatestVersionedRelease())
        } catch {
            BeansLogger.shared.log("检查更新失败：\(error.localizedDescription)", level: .error)
            return .failed(error.localizedDescription)
        }
    }

    private static func evaluate(_ release: ReleaseInfo) -> CheckResult {
        if isNewer(release.version, than: currentVersion) { return .update(release) }
        // 同版本但发行版里有更新的构建（例如 2.1.6 重新打包）也算有更新
        if release.version == currentVersion, let build = release.buildNumber, build > currentBuild {
            return .update(release)
        }
        return .upToDate
    }

    static func fetchLatestVersionedRelease() async throws -> ReleaseInfo {
        var request = URLRequest(url: releasesAPI)
        request.timeoutInterval = 15
        request.setValue("GlassMusic/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        guard let list = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw URLError(.cannotParseResponse)
        }
        guard let best = releaseCandidates(from: list).max(by: { isNewer($1.0, than: $0.0) }) else {
            throw URLError(.cannotParseResponse)
        }
        return best.1
    }

    /// 解析 GitHub Releases 风格数组（也用于自定义更新服务器的 GitHub 格式）
    private static func releaseCandidates(from list: [[String: Any]]) -> [(String, ReleaseInfo)] {
        // 只考虑语义化版本 tag（v1.2.3 这种），跳过 ci-latest 等滚动构建
        var candidates: [(String, ReleaseInfo)] = []
        for json in list {
            if (json["draft"] as? Bool) == true { continue }
            if (json["prerelease"] as? Bool) == true { continue }
            let tag = (json["tag_name"] as? String) ?? (json["version"] as? String)
            guard let tag else { continue }
            let version = normalizedVersion(tag)
            guard !version.isEmpty else { continue }
            let html = (json["html_url"] as? String).flatMap(URL.init(string:)) ?? releasePageURL
            var assetName: String?
            var assetURL: URL?
            var assetBuild: Int?
            if let assets = json["assets"] as? [[String: Any]] {
                let picked = ipaAsset(from: assets)
                assetName = picked.name.isEmpty ? nil : picked.name
                assetURL = picked.url
                assetBuild = picked.build
            }
            let info = ReleaseInfo(
                version: version,
                name: json["name"] as? String ?? tag,
                body: json["body"] as? String ?? "",
                htmlURL: html,
                assetURL: assetURL,
                assetName: assetName,
                buildNumber: assetBuild
            )
            candidates.append((version, info))
        }
        return candidates
    }

    /// 从 assets 数组里挑出合适的 IPA：同一个 tag 可能被多次打包，优先带 unsigned、构建号最大的那个
    private static func ipaAsset(from assets: [[String: Any]]) -> (name: String, url: URL?, build: Int?) {
        let ipaAssets = assets
            .filter { (($0["name"] as? String) ?? "").lowercased().hasSuffix(".ipa") }
            .map { asset -> (asset: [String: Any], name: String, build: Int) in
                let name = (asset["name"] as? String) ?? ""
                return (asset, name, buildNumber(fromAssetName: name) ?? 0)
            }
            .sorted { $0.build > $1.build }
        let preferred = ipaAssets.first(where: { $0.name.contains("unsigned") }) ?? ipaAssets.first
        guard let preferred else { return ("", nil, nil) }
        let url = (preferred.asset["browser_download_url"] as? String).flatMap(URL.init(string:))
        return (preferred.name, url, preferred.build > 0 ? preferred.build : nil)
    }

    /// 自定义更新服务器：请求用户填写的 JSON 地址。
    /// 兼容三种格式：① 简化对象；② GitHub Release 对象（tag_name / assets）；③ GitHub Releases 数组。
    static func fetchCustomServerRelease(from url: URL) async throws -> ReleaseInfo {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("GlassMusic/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json, application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        let object = try JSONSerialization.jsonObject(with: data)
        if let list = object as? [[String: Any]] {
            guard let best = releaseCandidates(from: list).max(by: { isNewer($1.0, than: $0.0) }) else {
                throw URLError(.cannotParseResponse)
            }
            return best.1
        }
        guard let dict = object as? [String: Any] else { throw URLError(.cannotParseResponse) }
        if (dict["version"] as? String) == nil, dict["assets"] != nil || dict["tag_name"] != nil {
            guard let best = releaseCandidates(from: [dict]).max(by: { isNewer($1.0, than: $0.0) }) else {
                throw URLError(.cannotParseResponse)
            }
            return best.1
        }
        return try simpleRelease(from: dict, fallbackURL: url)
    }

    static func simpleRelease(from json: [String: Any], fallbackURL: URL) throws -> ReleaseInfo {
        func string(_ keys: [String]) -> String? {
            for key in keys {
                if let value = json[key] as? String {
                    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { return trimmed }
                }
            }
            return nil
        }
        func integer(_ keys: [String]) -> Int? {
            for key in keys {
                if let value = json[key] as? Int { return value }
                if let value = json[key] as? Double { return Int(value) }
                if let value = json[key] as? String, let n = Int(value) { return n }
            }
            return nil
        }
        let versionRaw = string(["version", "latest_version", "latestVersion", "tag_name", "tag", "ver"]) ?? ""
        let version = normalizedVersion(versionRaw)
        guard !version.isEmpty else { throw URLError(.cannotParseResponse) }
        var assetName: String? = string(["ipa_name", "ipaName", "asset_name", "assetName", "file"])
        var assetURL: URL? = string(["ipa_url", "ipaUrl", "download_url", "downloadUrl", "url", "ipa"]).flatMap(URL.init(string:))
        var assetBuild: Int? = integer(["build", "build_number", "buildNumber"])
        if let assets = json["assets"] as? [[String: Any]] {
            let picked = ipaAsset(from: assets)
            if !picked.name.isEmpty { assetName = picked.name }
            if picked.url != nil { assetURL = picked.url }
            if picked.build != nil { assetBuild = picked.build }
        }
        if assetName == nil, let url = assetURL { assetName = url.lastPathComponent }
        if assetBuild == nil, let name = assetName { assetBuild = buildNumber(fromAssetName: name) }
        let name = string(["name", "title", "release_name", "releaseName"]) ?? "Glass Music \(version)"
        let body = string(["notes", "body", "changelog", "release_notes", "releaseNotes", "description"]) ?? ""
        let html = string(["page_url", "pageUrl", "html_url", "release_url", "releaseUrl", "homepage"]).flatMap(URL.init(string:)) ?? assetURL ?? fallbackURL
        return ReleaseInfo(
            version: version,
            name: name,
            body: body,
            htmlURL: html,
            assetURL: assetURL,
            assetName: assetName,
            buildNumber: assetBuild
        )
    }

    /// 从 `GlassMusic-61-unsigned.ipa` 这类文件名里解析构建号
    static func buildNumber(fromAssetName name: String) -> Int? {
        let base = (name as NSString).deletingPathExtension           // GlassMusic-61-unsigned
        let parts = base.split(separator: "-")                        // ["GlassMusic", "61", "unsigned"]
        guard parts.count >= 2, let build = Int(parts[1]) else { return nil }
        return build
    }

    static func normalizedVersion(_ tag: String) -> String {
        var s = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") { s.removeFirst() }
        let parts = s.split(separator: ".")
        guard !parts.isEmpty, parts.allSatisfy({ Int($0) != nil }) else { return "" }
        return s
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        let av = a.split(separator: ".").compactMap { Int($0) }
        let bv = b.split(separator: ".").compactMap { Int($0) }
        let count = max(av.count, bv.count)
        for i in 0..<count {
            let x = i < av.count ? av[i] : 0
            let y = i < bv.count ? bv[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}

// MARK: - 缓存清理

enum AppCacheManager {
    static func totalSize() -> Int64 {
        var total: Int64 = 0
        let fm = FileManager.default
        // URLCache 的磁盘库位于 Caches 目录内，下面统计目录时已经包含，这里只加内存占用，避免重复计算
        total += Int64(URLCache.shared.currentMemoryUsage)
        if let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first {
            total += directorySize(caches)
        }
        total += directorySize(fm.temporaryDirectory)
        // 详情缓存保存在 UserDefaults
        if let data = UserDefaults.standard.data(forKey: "beans.detailSongsCache.v1") {
            total += Int64(data.count)
        }
        return total
    }

    @discardableResult
    static func clear() -> Int64 {
        URLCache.shared.removeAllCachedResponses()
        BeansImageFileCache.removeAll()
        PlayerManager.clearNowPlayingArtworkCache()
        DetailSongsCache.shared.clear()
        DiscoverCache.shared.clear()
        let fm = FileManager.default
        if let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first {
            removeContents(of: caches)
        }
        removeContents(of: fm.temporaryDirectory)
        return totalSize()
    }

    static func formatted(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .file)
    }

    private static func directorySize(_ url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true,
                  let size = values.fileSize else { continue }
            total += Int64(size)
        }
        return total
    }

    private static func removeContents(of url: URL) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else { return }
        for item in items {
            try? fm.removeItem(at: item)
        }
    }
}

// MARK: - 免责声明 & 运行环境

struct DisclaimerText: View {
    @AppStorage("beans.language") private var languageRaw = AppLanguage.chinese.rawValue
    private var isEnglish: Bool { languageRaw == AppLanguage.english.rawValue }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(isEnglish ? "· Glass Music is for personal learning and research only. Commercial and illegal use is prohibited." : "· Glass Music 只用作个人学习研究，禁止用于商业及非法用途，如产生法律纠纷与本人无关。")
            Text(isEnglish ? "· Music APIs come from open-source GitHub projects. This app does not store audio. Please support official music services." : "· 音乐 API 来自于 GitHub 开源项目（非官方版 API），本软件不提供任何音频存储服务，如需下载音频，请支持正版！")
            Text(isEnglish ? "· Music copyrights belong to their respective platforms. Glass Music assumes no related legal liability." : "· 音乐版权归各网站所有，本站不承担任何法律责任和连带责任。")
        }
        .font(BeansFont.appFont(12.5))
        .foregroundStyle(Color.beansSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct RuntimeEnvironmentRows: View {
    @AppStorage("beans.language") private var languageRaw = AppLanguage.chinese.rawValue
    @AppStorage("beans.uiStyle") private var uiStyleRaw = BeansUIStyle.liquid.rawValue
    @AppStorage("beans.themeMode") private var themeModeRaw = BeansThemeMode.system.rawValue

    private var isEnglish: Bool { languageRaw == AppLanguage.english.rawValue }

    private var deviceModel: String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machineMirror = Mirror(reflecting: systemInfo.machine)
        return machineMirror.children.reduce("") { identifier, element in
            guard let value = element.value as? Int8, value != 0 else { return identifier }
            return identifier + String(UnicodeScalar(UInt8(value)))
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.1.8"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-"
    }

    private var uiStyleTitle: String {
        (BeansUIStyle(rawValue: uiStyleRaw) ?? .liquid).title
    }

    private var themeModeTitle: String {
        (BeansThemeMode(rawValue: themeModeRaw) ?? .system).title
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            row("应用版本", "v\(appVersion) (\(buildNumber))")
            row("设备型号", deviceModel)
            row("系统版本", "iOS \(UIDevice.current.systemVersion)")
            row("系统语言", isEnglish ? "English" : "简体中文")
            row("界面样式", uiStyleTitle)
            row("主题模式", themeModeTitle)
            row("最高帧率", "\(max(UIScreen.main.maximumFramesPerSecond, 60)) Hz")
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(BeansFont.appFont(12.5))
                .foregroundStyle(Color.beansComment)
            Spacer(minLength: 8)
            Text(value)
                .font(BeansFont.appFont(12.5, .medium))
                .foregroundStyle(Color.beansLabel)
                .multilineTextAlignment(.trailing)
        }
    }
}


// MARK: - 投喂

struct DonationSheet: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("beans.language") private var languageRaw = AppLanguage.chinese.rawValue

    private var isEnglish: Bool { languageRaw == AppLanguage.english.rawValue }

    struct Donor {
        let name: String
        let amount: Double
    }

    /// 投喂榜（按金额从高到低）；暂时没有接入线上榜单，默认不展示任何虚假排名
    private let donors: [Donor] = []

    var body: some View {
        BeansNavigationStack {
            ZStack {
                GlassBackdrop(frosted: true)
                ScrollView {
                    VStack(spacing: 18) {
                        Image("DonationQR")
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 300)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(Color.beansComment.opacity(0.14), lineWidth: 0.8)
                            }
                            .padding(.horizontal, 24)

                        Text(isEnglish ? "Thank you for supporting Glass Music" : "感谢投喂 Glass Music")
                            .font(BeansFont.appFont(17, .bold))
                            .foregroundStyle(Color.beansLabel)

                        Text(isEnglish ? "Scan the QR code with WeChat to buy the author a coffee. Voluntary only — all features stay free." : "使用微信扫一扫即可请作者喝杯咖啡；完全自愿，不影响任何功能使用。")
                            .font(BeansFont.appFont(12.5))
                            .foregroundStyle(Color.beansComment)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 28)

                        Button {
                            BeansHaptics.tap()
                            if let url = URL(string: "weixin://") {
                                UIApplication.shared.open(url) { ok in
                                    if !ok { ToastCenter.shared.show("未检测到微信，请直接扫码") }
                                }
                            }
                        } label: {
                            Label(isEnglish ? "Open WeChat" : "打开微信", systemImage: "arrow.up.forward.app")
                                .font(BeansFont.appFont(14, .semibold))
                                .foregroundStyle(Color.beansAmber)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.beansAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .padding(.horizontal, 24)
                        }
                        .buttonStyle(GlassPressButtonStyle(scale: 0.98))

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: "list.number")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color.beansAmber)
                                Text(isEnglish ? "Supporters" : "投喂榜")
                                    .font(BeansFont.appFont(15, .semibold))
                                    .foregroundStyle(Color.beansLabel)
                                Spacer()
                                Text(isEnglish ? "Sorted by amount" : "按金额排序")
                                    .font(BeansFont.appFont(11))
                                    .foregroundStyle(Color.beansComment)
                            }
                            if donors.isEmpty {
                                Text(isEnglish ? "No supporters yet — be the first!" : "还没有人投喂，快来成为第一个吧。")
                                    .font(BeansFont.appFont(12))
                                    .foregroundStyle(Color.beansComment)
                            } else {
                                ForEach(Array(donors.enumerated()), id: \.offset) { index, donor in
                                    HStack(spacing: 10) {
                                        Text("\(index + 1)")
                                            .font(BeansFont.appFont(13, .bold))
                                            .foregroundStyle(index == 0 ? Color.beansAmber : Color.beansComment)
                                            .frame(width: 24, height: 24)
                                            .background((index == 0 ? Color.beansAmber : Color.beansComment).opacity(index == 0 ? 0.16 : 0.08), in: Circle())
                                        Text(donor.name)
                                            .font(BeansFont.appFont(13, .medium))
                                            .foregroundStyle(Color.beansLabel)
                                        Spacer()
                                        Text(String(format: "¥ %.2f", donor.amount))
                                            .font(BeansFont.appFont(13, .semibold))
                                            .foregroundStyle(index == 0 ? Color.beansAmber : Color.beansLabel)
                                    }
                                    if index < donors.count - 1 {
                                        Divider().overlay(Color.beansComment.opacity(0.12))
                                    }
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: 420, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .background { BeansGlass(shape: RoundedRectangle(cornerRadius: 20, style: .continuous)) }
                        .beansCardShadow(radius: 8, y: 3)
                    }
                    .padding(.vertical, 18)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
                .beansScrollIndicatorsHidden()
            }
            .navigationTitle(isEnglish ? "Support" : "投喂")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Done" : "完成") { dismiss() }
                }
            }
        }
    }
}


// MARK: - 更新服务器设置

struct UpdateServerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var theme: ThemeStore
    @AppStorage(UpdateChecker.serverURLKey) private var serverURLRaw = UpdateChecker.builtInServerURLString
    @State private var draft = ""
    @State private var testing = false
    @State private var testResult: String?
    @State private var testFailed = false

    var body: some View {
        BeansNavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("更新服务器地址")
                            .font(BeansFont.appFont(14, .bold))
                            .foregroundStyle(Color.beansLabel)
                        TextField("https://你的服务器/glassmusic/update.json", text: $draft)
                            .font(BeansFont.appFont(13))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.primary.opacity(0.05))
                            }
                        Text("填写 App 检查更新时请求的完整 JSON 地址。默认使用你自己的服务器；留空 / 点「GitHub」则使用 GitHub 官方 Releases。检查更新与本地下载 IPA 都会走这个地址。")
                            .font(BeansFont.appFont(11))
                            .foregroundStyle(Color.beansComment)
                        HStack(spacing: 10) {
                            Button {
                                save()
                            } label: {
                                Text("保存")
                                    .font(BeansFont.appFont(13, .semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Color.beansAmber, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            Button {
                                useBuiltInServer()
                            } label: {
                                Text("我的服务器")
                                    .font(BeansFont.appFont(13, .semibold))
                                    .foregroundStyle(Color.beansLabel)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            Button {
                                resetToGitHub()
                            } label: {
                                Text("GitHub")
                                    .font(BeansFont.appFont(13, .semibold))
                                    .foregroundStyle(Color.beansLabel)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Button {
                            testServer()
                        } label: {
                            HStack(spacing: 6) {
                                if testing { ProgressView().controlSize(.small) }
                                Text(testing ? "正在测试…" : "测试连接")
                            }
                            .font(BeansFont.appFont(12, .semibold))
                            .foregroundStyle(Color.beansAmber)
                        }
                        .buttonStyle(.plain)
                        .disabled(testing)
                        if let testResult {
                            Text(testResult)
                                .font(BeansFont.appFont(11))
                                .foregroundStyle(testFailed ? Color.red.opacity(0.9) : Color.beansSage)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.ultraThinMaterial)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("服务器 JSON 格式")
                            .font(BeansFont.appFont(13, .bold))
                            .foregroundStyle(Color.beansLabel)
                        Text("""
                        {
                          "version": "2.1.6",
                          "build": 62,
                          "ipa_url": "https://你的服务器/glassmusic/GlassMusic-62-unsigned.ipa",
                          "notes": "更新说明"
                        }
                        """)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.beansLabel)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                        }
                        Text("可选字段：name / notes / page_url / ipa_name。也支持 GitHub Releases 格式（tag_name + assets）或 Releases 数组。同版本重新打包时，用 build 字段或 IPA 文件名中的构建号判断是否需要更新。")
                            .font(BeansFont.appFont(11))
                            .foregroundStyle(Color.beansComment)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.ultraThinMaterial)
                    }
                }
                .padding(16)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background { GlassBackdrop(frosted: true) }
            .navigationTitle("更新服务器")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .onAppear {
            draft = serverURLRaw
        }
    }

    private func save() {
        serverURLRaw = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        ToastCenter.shared.show(UpdateChecker.customServerURL == nil ? "已恢复 GitHub 官方更新源" : "更新服务器已保存")
        dismiss()
    }

    private func resetToGitHub() {
        draft = ""
        serverURLRaw = ""
        testResult = nil
        ToastCenter.shared.show("已恢复 GitHub 官方更新源")
        dismiss()
    }

    private func useBuiltInServer() {
        draft = UpdateChecker.builtInServerURLString
        serverURLRaw = UpdateChecker.builtInServerURLString
        testResult = nil
        ToastCenter.shared.show("已切换到我的更新服务器")
        dismiss()
    }

    private func testServer() {
        let raw = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            testFailed = true
            testResult = "地址为空：保存后将使用 GitHub 官方更新源"
            return
        }
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", url.host != nil else {
            testFailed = true
            testResult = "地址无效，请输入完整的 http(s) URL"
            return
        }
        testing = true
        testResult = nil
        Task {
            do {
                let release = try await UpdateChecker.fetchCustomServerRelease(from: url)
                await MainActor.run {
                    testing = false
                    testFailed = false
                    let build = release.buildNumber.map { "（构建 \($0)）" } ?? ""
                    let ipaNote = release.assetURL == nil ? "；但未找到 IPA 下载地址" : ""
                    testResult = "连接成功：v\(release.version)\(build)\(ipaNote)"
                }
            } catch {
                await MainActor.run {
                    testing = false
                    testFailed = true
                    testResult = "连接失败：\(error.localizedDescription)"
                }
            }
        }
    }
}
