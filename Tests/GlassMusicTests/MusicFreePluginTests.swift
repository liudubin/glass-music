import XCTest
@testable import GlassMusic

/// MusicFree 插件宿主：加载 / 搜索 / 播放地址 / 歌词 / 超时 / require 内置库
final class MusicFreePluginTests: XCTestCase {
    static let samplePlugin = """
    const CryptoJS = require('crypto-js');
    async function search(query, page, type) {
        if (type !== 'music' || page > 1) { return { isEnd: true, data: [] }; }
        return {
            isEnd: true,
            data: [
                {
                    id: 'p1',
                    platform: 'demo',
                    title: '演示歌曲 ' + CryptoJS.MD5(query).toString().slice(0, 6),
                    artist: 'Glass Demo',
                    album: '演示专辑',
                    artwork: 'https://example.com/cover.png',
                    duration: 180,
                    extra: { hash: 'abc123' }
                }
            ]
        };
    }
    async function getMediaSource(musicItem, quality) {
        if (!musicItem || musicItem.id !== 'p1') { return null; }
        return { url: 'https://example.com/' + quality + '.mp3', headers: { Referer: 'https://example.com/' }, quality: quality };
    }
    async function getLyric(musicItem) {
        return { rawLrc: '[00:01.00]Hello\\n[00:02.00]World', translation: '[00:01.00]你好' };
    }
    module.exports = {
        platform: 'demo-plugin',
        version: '1.0.0',
        srcUrl: 'https://example.com/plugin.js',
        supportedSearchType: ['music'],
        search: search,
        getMediaSource: getMediaSource,
        getLyric: getLyric
    };
    """

    func testRuntimeLoadsPluginMetadataAndRequiresCryptoJS() throws {
        let runtime = try XCTUnwrap(MusicFreePluginRuntime(pluginID: "p1", name: "demo", source: Self.samplePlugin))
        XCTAssertEqual(runtime.platform, "demo-plugin")
        XCTAssertEqual(runtime.version, "1.0.0")
        XCTAssertEqual(runtime.srcUrl, "https://example.com/plugin.js")
        XCTAssertEqual(runtime.supportedSearchTypes, ["music"])
        XCTAssertTrue(runtime.supportedMethods.isSuperset(of: ["search", "getMediaSource", "getLyric"]))

        let result = try runtime.search(query: "周杰伦", page: 1, type: "music")
        XCTAssertTrue(result.isEnd)
        XCTAssertEqual(result.items.count, 1)
        // CryptoJS.MD5("周杰伦") 前 6 位
        XCTAssertEqual(result.items.first?["title"] as? String, "演示歌曲 \(md5Prefix("周杰伦", 6))")
        XCTAssertEqual((result.items.first?["extra"] as? [String: Any])?["hash"] as? String, "abc123")
    }

    func testSearchWireTypeFallsBackToSheetForLegacyPlugins() throws {
        let legacy = Self.samplePlugin
            .replacingOccurrences(of: "if (type !== 'music' || page > 1)", with: "if (type !== 'sheet' || page > 1)")
            .replacingOccurrences(of: "supportedSearchType: ['music']", with: "supportedSearchType: ['sheet']")
        let runtime = try XCTUnwrap(MusicFreePluginRuntime(pluginID: "legacy", name: "legacy", source: legacy))
        let result = try runtime.search(query: "x", page: 1, type: "playlist")
        XCTAssertEqual(result.items.count, 1, "旧插件用 sheet 表示歌单搜索")
    }

    func testMediaSourceAndLyric() throws {
        let runtime = try XCTUnwrap(MusicFreePluginRuntime(pluginID: "p2", name: "demo", source: Self.samplePlugin))
        let item: [String: Any] = ["id": "p1", "title": "t", "artist": "a", "album": "al", "artwork": "", "duration": 180]
        let source = try XCTUnwrap(runtime.mediaSource(item: item, quality: "high"))
        XCTAssertEqual(source["url"] as? String, "https://example.com/high.mp3")
        XCTAssertEqual((source["headers"] as? [String: String])?["Referer"], "https://example.com/")
        XCTAssertNil(try runtime.mediaSource(item: ["id": "other"] as [String: Any], quality: "high"))

        let lyric = try XCTUnwrap(runtime.lyric(item: item))
        let lines = LyricParser.parse(lyric["rawLrc"] as? String ?? "", translationRaw: lyric["translation"] as? String)
        XCTAssertEqual(lines.map(\.text), ["Hello", "World"])
        XCTAssertEqual(lines.first?.translation, "你好")
    }

    func testProbeAndSupportedMethods() throws {
        let runtime = try XCTUnwrap(MusicFreePluginRuntime(pluginID: "p3", name: "demo", source: Self.samplePlugin))
        XCTAssertTrue(runtime.supportedMethods.contains("search"))
        XCTAssertFalse(runtime.supportedMethods.contains("getTopLists"))
        XCTAssertTrue(try runtime.test(), "测试探测应执行一次搜索并成功")
    }

    func testBusyScriptTimesOutInsteadOfHanging() throws {
        // 忙循环约 3 秒（有限，避免卡死测试进程），调用超时设为 1 秒 → 应在超时后返回并标记卡死
        let busy = """
        async function search() { var t = Date.now(); while (Date.now() - t < 3000) {} }
        async function searchNever() { return new Promise(function() {}); }
        module.exports = { platform: 'busy', search: search, getMusicInfo: searchNever };
        """
        let start = Date()
        let runtime = try XCTUnwrap(MusicFreePluginRuntime(pluginID: "busy", name: "busy", source: busy))
        XCTAssertThrowsError(try runtime.search(query: "x", page: 1, type: "music", timeout: 1)) { error in
            guard case PluginError.timeout = error else {
                return XCTFail("expected timeout, got \(error)")
            }
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
        XCTAssertTrue(runtime.isStuck, "超时后运行时应被标记为卡死以便重建")
    }

    func testNeverResolvingPromiseTimesOut() throws {
        let never = """
        async function getLyric() { return new Promise(function() {}); }
        module.exports = { platform: 'never', getLyric: getLyric };
        """
        let runtime = try XCTUnwrap(MusicFreePluginRuntime(pluginID: "never", name: "never", source: never))
        let start = Date()
        XCTAssertThrowsError(try runtime.lyric(item: ["id": "x"] as [String: Any], timeout: 1)) { error in
            guard case PluginError.timeout = error else {
                return XCTFail("expected timeout, got \(error)")
            }
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
    }

    func testSongMappingFromPluginItem() throws {
        let item: [String: Any] = [
            "id": "abc", "title": "T", "artist": ["A", "B"], "album": "AL", "artwork": "https://example.com/c.png",
            "duration": 90, "hash": "h1",
        ]
        let song = try XCTUnwrap(Song(pluginItem: item, pluginID: "plugin-1", pluginName: "demo-plugin"))
        XCTAssertEqual(song.source, .plugin)
        XCTAssertEqual(song.pluginID, "plugin-1")
        XCTAssertEqual(song.pluginItemID, "abc")
        XCTAssertEqual(song.artists, "A / B")
        XCTAssertEqual(song.duration, 90)
        XCTAssertEqual(song.identityKey, "plugin-plugin-1-\(song.id)")
        XCTAssertFalse(song.isVIP)
        XCTAssertEqual(song.pluginItem?["hash"] as? String, "h1")
        XCTAssertEqual(song.pluginItem?["platform"] as? String, "demo-plugin")

        // Codable 往返保留插件字段
        let data = try JSONEncoder().encode(song)
        let decoded = try JSONDecoder().decode(Song.self, from: data)
        XCTAssertEqual(decoded.pluginRawJSON, song.pluginRawJSON)
        XCTAssertEqual(decoded.identityKey, song.identityKey)
    }

    func testImportParserDetectsMusicFreePlugin() {
        XCTAssertTrue(ThirdPartySourceImportParser.isMusicFreePlugin(Self.samplePlugin))
        let lx = "globalThis.lx.on(lx.EVENT_NAMES.request, async ({ action, info }) => { }); lx.send(lx.EVENT_NAMES.inited, { status: 1 }); module.exports = { getMusicUrl() {} };"
        XCTAssertFalse(ThirdPartySourceImportParser.isMusicFreePlugin(lx), "LX 脚本不应被识别为 MusicFree 插件")
        XCTAssertThrowsError(try ThirdPartySourceImportParser.parse(text: "just some plain text"))
    }

    func testStableHashIsDeterministic() {
        XCTAssertEqual(Song.stableHash("plugin-1|abc"), Song.stableHash("plugin-1|abc"))
        XCTAssertNotEqual(Song.stableHash("plugin-1|abc"), Song.stableHash("plugin-1|abd"))
    }

    private func md5Prefix(_ text: String, _ count: Int) -> String {
        let digest = Data(text.utf8).md5Hex()
        return String(digest.prefix(count))
    }
}

final class PublicMusicSourceTests: XCTestCase {
    func testOptionalSongSources() throws {
        let fixtures = """
        async function fetch(url) {
            if (!url.includes("a%26b")) throw Error("unescaped query");
            return {ok:true, json:async () => ({
                data: [
                    {id:"song1",title:"Song",is_streamable:true,user:{name:"Artist"},duration:150},
                    {id:"locked",title:"Locked",is_streamable:true,is_stream_gated:true}
                ],
                results: [
                    {id:"song1",title:"Song",creator:"Artist",duration:150000,filetype:"mp32",
                     url:"https://example.org/song.mp3"},
                    {id:"bad",title:"Bad",filetype:"mp3",url:"http://example.org/bad.mp3"}
                ]
            })};
        }
        """
        XCTAssertEqual(Set(PublicMusicSource.allCases.map(\.id)).count, 2)
        for preset in PublicMusicSource.allCases {
            let plugin = preset.source
            XCTAssertEqual(plugin.id, preset.source.id)
            XCTAssertEqual(plugin.kind, MusicFreePluginManager.kind)
            let script = try XCTUnwrap(plugin.script)
            let runtime = try XCTUnwrap(MusicFreePluginRuntime(
                pluginID: plugin.id, name: plugin.name, source: fixtures + "\n" + script))
            let result = try runtime.search(query: "a&b", page: 1, type: "music")
            XCTAssertEqual(result.items.count, 1)
            let item = try XCTUnwrap(result.items.first)
            let song = try XCTUnwrap(Song(pluginItem: item, pluginID: plugin.id, pluginName: plugin.name))
            XCTAssertEqual(song.duration, 150)
            XCTAssertEqual(song.artists, "Artist")
            let media = try runtime.mediaSource(item: item, quality: "standard")
            let expected = preset == .audius ? "https://api.audius.co/v1/tracks/song1/stream" : "https://example.org/song.mp3"
            XCTAssertEqual(media?["url"] as? String, expected)
        }
    }
}
