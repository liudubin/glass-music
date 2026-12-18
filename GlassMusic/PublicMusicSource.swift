import Foundation

/// 只有用户明确导入后才启用。接口返回 JSON，解析逻辑由本地提供。
enum PublicMusicSource: String, CaseIterable, Identifiable {
    case audius = "https://api.audius.co/v1/tracks/search"
    case openverse = "https://api.openverse.org/v1/audio/"

    var id: String { "beans.music." + name.lowercased() }
    var name: String { self == .audius ? "Audius" : "Openverse" }

    var source: ThirdPartySource {
        ThirdPartySource(id: id, name: name, kind: MusicFreePluginManager.kind,
                         template: "", script: script)
    }

    private var script: String {
        let config = "const endpoint = '\(rawValue)', platform = '\(name)';\n"
        return config + #"""
        const agent = "GlassMusic/2.1 (https://github.com/liudubin/glass-music)";
        async function load(query) {
            const response = await fetch(endpoint + query, {headers: {"User-Agent": agent}});
            if (!response.ok) throw Error(platform + " HTTP " + response.status);
            return response.json();
        }

        function audiusItems(tracks) {
            return tracks.filter(t => t.is_streamable && !t.is_stream_gated && !t.is_delete &&
                t.title && t.id && /^[a-zA-Z0-9_-]+$/.test(t.id)).map(t => ({
                id: t.id, title: t.title, artist: t.user && t.user.name || platform,
                duration: t.duration, artwork: t.artwork && t.artwork["480x480"],
                album: t.genre
            }));
        }

        function openverseItems(tracks) {
            return tracks.filter(t => t.id && t.title && /^https:\/\//i.test(t.url) &&
                /^(mp3|mp32|m4a|aac|wav|flac)$/i.test(t.filetype)).map(t => ({
                id: t.id, title: t.title, artist: t.creator || platform,
                duration: (t.duration || 0) / 1000, stream: t.url,
                album: [t.source, t.license, t.license_version].filter(Boolean).join(" · "),
                licenseURL: t.license_url, sourceURL: t.foreign_landing_url
            }));
        }

        module.exports = {
            platform,
            supportedSearchType: ["music"],
            async search(query, page, type) {
                if (page > 1 || type !== "music") return {isEnd: true, data: []};
                const q = encodeURIComponent(query);
                const data = platform === "Audius"
                    ? audiusItems((await load("?query=" + q + "&limit=10")).data)
                    : openverseItems((await load("?q=" + q + "&category=music")).results);
                return {isEnd: true, data};
            },
            async getMediaSource(item) {
                if (platform === "Audius") {
                    if (!item.id || !/^[a-zA-Z0-9_-]+$/.test(item.id)) return null;
                    return {url: "https://api.audius.co/v1/tracks/" + item.id + "/stream", userAgent: agent};
                }
                return /^https:\/\//i.test(item.stream) ? {url: item.stream} : null;
            }
        };
        """#
    }
}
