import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/services/plugin/lx_script_runtime.dart';
import 'package:glass_music/services/plugin/musicfree_runtime.dart';
import 'package:glass_music/services/plugin/plugin_manager.dart';
import 'package:glass_music/services/plugin/plugin_models.dart';
import 'package:glass_music/services/plugin/plugin_store.dart';
import 'package:glass_music/services/plugin/unblock_service.dart';

void main() {
  group('ThirdPartyAudioQuality（与 iOS ThirdPartyAudioQuality 对齐）', () {
    test('别名解析', () {
      expect(
        ThirdPartyAudioQuality.fromSourceValue('320'),
        ThirdPartyAudioQuality.kb320,
      );
      expect(
        ThirdPartyAudioQuality.fromSourceValue('LOSSLESS'),
        ThirdPartyAudioQuality.flac,
      );
      expect(
        ThirdPartyAudioQuality.fromSourceValue('24bit'),
        ThirdPartyAudioQuality.flac24bit,
      );
      expect(
        ThirdPartyAudioQuality.fromSourceValue('atmos_plus'),
        ThirdPartyAudioQuality.atmosPlus,
      );
      expect(ThirdPartyAudioQuality.fromSourceValue('nope'), isNull);
      expect(
        ThirdPartyAudioQuality.fromSourceValueOrDefault('nope'),
        ThirdPartyAudioQuality.kb320,
      );
    });

    test('存储键与 iOS 一致', () {
      expect(ThirdPartyAudioQuality.storageKey, 'glass.thirdPartyAudioQuality');
      expect(
        ThirdPartyAudioQuality.downloadStorageKey,
        'glass.downloadAudioQuality',
      );
      expect(ThirdPartyAudioQuality.kb320.rawValue, '320k');
    });

    test('降级链从高到低', () {
      expect(
        ThirdPartyAudioQuality.hires.fallbackChain
            .map((q) => q.rawValue)
            .toList(),
        ['hires', 'flac24bit', 'flac', '320k', '128k'],
      );
      expect(ThirdPartyAudioQuality.kb128.fallbackChain, [
        ThirdPartyAudioQuality.kb128,
      ]);
      expect(ThirdPartyAudioQuality.master.fallbackChain, hasLength(8));
    });

    test('平台能力表', () {
      expect(
        ThirdPartyAudioQuality.supported('tx'),
        ThirdPartyAudioQuality.values,
      );
      expect(
        ThirdPartyAudioQuality.supported('wy').map((q) => q.name),
        isNot(contains('atmosPlus')),
      );
      expect(
        ThirdPartyAudioQuality.supportedFor(SongSource.kugou),
        hasLength(7),
      );
      expect(ThirdPartyAudioQuality.supported('git').map((q) => q.rawValue), [
        '128k',
        '320k',
        'flac',
      ]);
    });

    test('官方档位映射', () {
      expect(ThirdPartyAudioQuality.kb320.glassQuality, AudioQuality.exhigh);
      expect(ThirdPartyAudioQuality.flac.glassQuality, AudioQuality.lossless);
      expect(
        ThirdPartyAudioQuality.fromAudioQuality(AudioQuality.hires),
        ThirdPartyAudioQuality.hires,
      );
      expect(
        ThirdPartyAudioQuality.fromAudioQuality(AudioQuality.higher),
        ThirdPartyAudioQuality.kb320,
      );
      expect(ThirdPartyAudioQuality.kb128.defaultFileExtension, 'mp3');
      expect(ThirdPartyAudioQuality.flac.defaultFileExtension, 'flac');
      expect(ThirdPartyAudioQuality.kb320.qqBR, 'M800');
      expect(ThirdPartyAudioQuality.flac.neteaseLevel, 'lossless');
    });
  });

  group('UnblockService 纯函数', () {
    test('explicitQualities 按分隔符拆分并去重', () {
      expect(UnblockService.explicitQualities('128k, 320k|flac;["hires"]'), [
        ThirdPartyAudioQuality.kb128,
        ThirdPartyAudioQuality.kb320,
        ThirdPartyAudioQuality.flac,
        ThirdPartyAudioQuality.hires,
      ]);
      expect(UnblockService.explicitQualities(''), isEmpty);
      expect(UnblockService.explicitQualities('unknown,320k'), [
        ThirdPartyAudioQuality.kb320,
      ]);
    });

    test('scriptQualities 从脚本 qualitys: [...] 提取', () {
      const script =
          'const MUSIC_QUALITY = {"wy":["128k","320k"]}; const qualitys = ["128k","320k","flac"];';
      expect(UnblockService.scriptQualities(script), [
        ThirdPartyAudioQuality.kb128,
        ThirdPartyAudioQuality.kb320,
        ThirdPartyAudioQuality.flac,
      ]);
      expect(UnblockService.scriptQualities('no qualities here'), isNull);
    });

    test('supportedQualities：headers 声明优先，其次脚本，再退回平台能力表', () {
      final headerSource = PluginSource.create(
        name: 'a',
        kind: PluginKind.http,
        headers: {'qualities': '128k,320k,atmos_plus'},
      );
      expect(
        UnblockService.supportedQualities(
          headerSource,
          providerCode: 'wy',
        ).map((q) => q.name),
        ['kb128', 'kb320'],
      );
      final scriptSource = PluginSource.create(
        name: 'b',
        kind: PluginKind.lx,
        script: 'qualitys: ["128k", "flac"]',
        headers: {'source': 'tx'},
      );
      expect(
        UnblockService.supportedQualities(scriptSource).map((q) => q.name),
        ['kb128', 'flac'],
      );
      final plain = PluginSource.create(
        name: 'c',
        kind: PluginKind.http,
        headers: {'source': 'kg'},
      );
      expect(
        UnblockService.supportedQualities(plain),
        ThirdPartyAudioQuality.supported('kg'),
      );
      expect(
        UnblockService.supportedQualities(
          PluginSource.create(name: 'd', kind: PluginKind.http),
        ),
        ThirdPartyAudioQuality.values,
      );
    });

    test('qualityCandidates：首选链 → 源默认 → 平台默认，按能力表过滤并去重', () {
      final source = PluginSource.create(
        name: 's',
        kind: PluginKind.lx,
        quality: 'flac',
        script: 'qualitys: ["128k","320k","flac"]',
      );
      expect(
        UnblockService.qualityCandidates(
          forSource: source,
          songSource: SongSource.netease,
          preferredQuality: ThirdPartyAudioQuality.hires,
        ),
        ['flac', '320k', '128k'],
      );
      // 源只声明非标准档位时至少尝试它声明的档位
      final odd = PluginSource.create(
        name: 'odd',
        kind: PluginKind.http,
        headers: {'qualities': 'master'},
      );
      expect(
        UnblockService.qualityCandidates(
          forSource: odd,
          songSource: SongSource.qq,
          preferredQuality: ThirdPartyAudioQuality.kb128,
        ),
        ['master'],
      );
      // 没有任何声明：按平台能力表
      final none = PluginSource.create(name: 'none', kind: PluginKind.http);
      expect(
        UnblockService.qualityCandidates(
          forSource: none,
          songSource: SongSource.kugou,
          preferredQuality: ThirdPartyAudioQuality.flac,
        ).first,
        'flac',
      );
    });

    test('canUse：平台代码 / QQ mid / 酷狗 id / 网易 id', () {
      final txOnly = PluginSource.create(
        name: 'tx',
        kind: PluginKind.http,
        headers: {'source': 'tx'},
      );
      expect(
        UnblockService.canUse(
          txOnly,
          songSource: SongSource.qq,
          neteaseID: 0,
          qqMid: 'm1',
        ),
        isTrue,
      );
      expect(
        UnblockService.canUse(
          txOnly,
          songSource: SongSource.netease,
          neteaseID: 1,
        ),
        isFalse,
      );
      final any = PluginSource.create(name: 'any', kind: PluginKind.http);
      expect(
        UnblockService.canUse(
          any,
          songSource: SongSource.netease,
          neteaseID: 1,
        ),
        isTrue,
      );
      expect(
        UnblockService.canUse(
          any,
          songSource: SongSource.netease,
          neteaseID: 0,
        ),
        isFalse,
      );
      expect(
        UnblockService.canUse(
          any,
          songSource: SongSource.qq,
          neteaseID: 1,
          qqMid: '',
        ),
        isFalse,
      );
      expect(
        UnblockService.canUse(
          any,
          songSource: SongSource.kugou,
          neteaseID: 1,
          kugouID: 'h',
        ),
        isTrue,
      );
    });

    test('qqIDCandidates：数字 id / mediaMid / songmid 去重', () {
      expect(
        UnblockService.qqIDCandidates(songID: 0, songMid: 'm', mediaMid: 'mm'),
        ['mm', 'm'],
      );
      expect(
        UnblockService.qqIDCandidates(songID: 7, songMid: 'm', mediaMid: 'm'),
        ['7', 'm'],
      );
      expect(
        UnblockService.qqIDCandidates(
          songID: 7,
          songMid: ' m ',
          mediaMid: null,
        ),
        ['7', 'm'],
      );
    });

    test('responseCode / valueAtAnyPath', () {
      expect(UnblockService.responseCode({'code': 200}), 200);
      expect(UnblockService.responseCode({'code': '404'}), 404);
      expect(UnblockService.responseCode({'msg': 'x'}), isNull);
      expect(
        UnblockService.valueAtAnyPath({
          'data': {'url': 'https://a'},
        }, 'url|data.url'),
        'https://a',
      );
      expect(UnblockService.valueAtAnyPath({'a': 1}, 'b.c'), isNull);
    });

    test('sourceAPIKeys：apiKeys 逗号拆分 + apiKey，去重', () {
      final source = PluginSource.create(
        name: 'k',
        kind: PluginKind.http,
        headers: {'apiKeys': 'a, b,,a', 'apiKey': 'c'},
      );
      expect(UnblockService.sourceAPIKeys(source), ['a', 'b', 'c']);
    });

    test('requestFingerprint 忽略 source 头并按 key 排序', () {
      final a = PluginSource.create(
        name: 'a',
        kind: PluginKind.http,
        template: 'https://x/{id}',
        headers: {'source': 'wy', 'apiKey': 'k'},
      );
      final b = PluginSource.create(
        name: 'b',
        kind: PluginKind.http,
        template: 'https://x/{id}',
        headers: {'apiKey': 'k', 'source': 'tx'},
      );
      expect(
        UnblockService.requestFingerprint(a),
        UnblockService.requestFingerprint(b),
      );
    });

    test('QQ CDN 备用节点：换 host 保留路径与查询，非 QQ 域名原样返回', () {
      final candidates = UnblockService.qqPlaybackURLCandidates(
        Uri.parse('https://isure6.ptqqmusic.gitv.tv/a.mp3?x=1'),
      );
      expect(candidates.first.host, 'isure6.ptqqmusic.gitv.tv');
      expect(candidates.map((u) => u.host).toSet().length, candidates.length);
      expect(candidates.last.path, '/a.mp3');
      expect(candidates.last.query, 'x=1');
      expect(
        UnblockService.qqPlaybackURLCandidates(
          Uri.parse('https://other.test/a.mp3'),
        ),
        hasLength(1),
      );
      expect(
        UnblockService.playablePlaybackURL(
          Uri.parse('https://other.test/a.mp3'),
          excludedHosts: {'other.test'},
        ),
        isNull,
      );
      expect(
        UnblockService.playablePlaybackURL(
          Uri.parse('https://a.qq.com/x'),
          excludedHosts: {'a.qq.com'},
        )!.host,
        isNot('a.qq.com'),
      );
      expect(
        UnblockService.replacingQualityPlaceholders(
          'q={quality}&br={br}&l={level}',
          '128k',
        ),
        'q=128k&br=128k&l=128k',
      );
    });

    test('AudioPreviewClipDetector.totalBytes：206 看 Content-Range，200 看 Content-Length', () {
      Headers headers(int status, {String? range, String? length}) {
        final h = Headers.fromMap({
          if (range != null) 'content-range': [range],
          if (length != null) 'content-length': [length],
        });
        return h;
      }

      expect(
        AudioPreviewClipDetector.totalBytes(
          headers(206, range: 'bytes 0-2047/900000'),
          206,
        ),
        900000,
      );
      expect(
        AudioPreviewClipDetector.totalBytes(
          headers(206, range: 'bytes 0-2047/*'),
          206,
        ),
        isNull,
      );
      expect(
        AudioPreviewClipDetector.totalBytes(headers(200, length: '12345'), 200),
        12345,
      );
      expect(
        AudioPreviewClipDetector.totalBytes(headers(206, length: '12345'), 206),
        isNull,
      );
      expect(AudioPreviewClipDetector.previewClipMaxBytes, 1200000);
    });
  });

  group('extractUrlString（脚本返回值 → 播放地址）', () {
    test('字符串 / 协议相对 / JSON 字符串 / 数组 / 字典多路径', () {
      expect(extractUrlString('https://a.test/1.mp3'), 'https://a.test/1.mp3');
      expect(extractUrlString(' //cdn.test/1.mp3 '), 'https://cdn.test/1.mp3');
      expect(
        extractUrlString('{"data":{"musicUrl":"https://a.test/2.mp3"}}'),
        'https://a.test/2.mp3',
      );
      expect(
        extractUrlString([null, 'x', 'https://a.test/3.mp3']),
        'https://a.test/3.mp3',
      );
      expect(
        extractUrlString({
          'result': {'play_url': 'https://a.test/4.mp3'},
        }),
        'https://a.test/4.mp3',
      );
      expect(
        extractUrlString({
          'response': {'purl': 'https://a.test/5.mp3'},
        }),
        'https://a.test/5.mp3',
      );
      expect(
        extractUrlString({
          'cover': 'https://img.test/c.jpg',
          'data': {'url': 'https://a.test/6.mp3'},
        }),
        'https://a.test/6.mp3',
      );
      expect(
        extractUrlString({'cover': 'https://img.test/c.jpg'}),
        isNull,
        reason: '不误取封面',
      );
      expect(extractUrlString('not a url'), isNull);
      expect(extractUrlString(null), isNull);
    });
  });

  group('musicInfoPayload（与 iOS 完全一致的字段铺平）', () {
    test('QQ 歌曲：musicId 取 songmid，mediaMid 各别名字段一致', () {
      final payload = const LxScriptSourceRunner().musicInfoPayload(
        songSource: SongSource.qq,
        songID: '123',
        qqMid: 'mid',
        qqMediaMid: 'media',
        name: '歌',
        artists: 'A / B & C',
      );
      expect(payload['source'], 'tx');
      expect(payload['musicId'], 'mid');
      expect(payload['mid'], 'mid');
      expect(payload['mediaId'], 'media');
      expect(payload['media_mid'], 'media');
      expect(payload['strMediaMid'], 'media');
      expect(payload['hash'], '123');
      expect(payload['artists'], ['A', 'B', 'C']);
      expect(payload['id'], '123');
    });

    test('酷狗歌曲：hash 取 kugouID；网易云 hash 取 id', () {
      final kg = const LxScriptSourceRunner().musicInfoPayload(
        songSource: SongSource.kugou,
        songID: '9',
        kugouID: 'HASH',
        name: 'n',
        artists: 'a',
      );
      expect(kg['hash'], 'HASH');
      expect(kg['musicId'], '9');
      final wy = const LxScriptSourceRunner().musicInfoPayload(
        songSource: SongSource.netease,
        songID: '9',
        name: 'n',
        artists: 'a',
      );
      expect(wy['source'], 'wy');
      expect(wy['hash'], '9');
      expect(providerCodeFor(SongSource.plugin), '');
    });
  });

  group('插件歌曲构造与匹配', () {
    final plugin = PluginSource.create(
      name: '测试',
      kind: PluginKind.musicfree,
      headers: {'platform': 'p1'},
    );

    test('songFromPluginItem：id 哈希、artists 拼接、毫秒时长换算、platform 注入', () {
      final song = songFromPluginItem({
        'id': 'abc',
        'title': '歌名',
        'artist': ['甲', '乙'],
        'album': '专辑',
        'artwork': 'https://img.test/c.jpg',
        'duration': 245000,
        'extra': {'x': 1},
      }, plugin)!;
      expect(song.source, SongSource.plugin);
      expect(song.pluginID, plugin.id);
      expect(song.pluginItemID, 'abc');
      expect(song.id, stableHash('${plugin.id}|abc'));
      expect(song.artists, '甲 / 乙');
      expect(song.duration, 245);
      expect(song.isVip, isFalse);
      final item = pluginItemOf(song)!;
      expect(item['platform'], 'p1');
      expect(item['extra'], {'x': 1});
      expect(songFromPluginItem({'id': '', 'title': 'x'}, plugin), isNull);
      expect(songFromPluginItem({'id': '1'}, plugin), isNull);
      expect(
        songFromPluginItem({
          'id': '1',
          'title': 'ok',
          'duration': 180,
        }, plugin)!.duration,
        180,
      );
    });

    test('matchPluginSong：歌手 + 时长优先；时长未知时按标题 + 歌手', () {
      final target = const Song(
        id: 1,
        name: '晴天',
        artists: '周杰伦',
        album: '',
        duration: 269,
        source: SongSource.netease,
      );
      Song pluginSong(
        String name,
        String artists,
        double duration, {
        String id = 'x',
      }) => Song(
        id: stableHash('$name-$artists-$id'),
        name: name,
        artists: artists,
        album: '',
        duration: duration,
        source: SongSource.plugin,
        pluginID: 'p',
        pluginItemID: id,
      );
      final exact = pluginSong('晴天', '周杰伦', 265, id: 'exact');
      final cover = pluginSong('晴天 (翻唱)', '某人', 270, id: 'cover');
      final wrongDuration = pluginSong('晴天', '周杰伦', 180, id: 'wrong');
      final nearest = pluginSong('晴天 (Live)', '周杰伦', 285, id: 'live');
      expect(
        matchPluginSong(
          [cover, exact, wrongDuration],
          name: target.name,
          artists: target.artists,
          durationSeconds: target.duration,
        ),
        exact,
      );
      // 严格模式：没有歌手 + 时长都匹配的直接放弃
      expect(
        matchPluginSong(
          [cover, nearest],
          name: target.name,
          artists: target.artists,
          durationSeconds: target.duration,
          strict: true,
        ),
        isNull,
      );
      // 其次：仅时长接近（<20s）——与 iOS 一致，不区分翻唱 / Live
      expect(
        matchPluginSong(
          [wrongDuration, nearest],
          name: target.name,
          artists: target.artists,
          durationSeconds: target.duration,
        ),
        nearest,
      );
      // iOS 行为：非严格模式下时长最接近者优先，即便是翻唱
      expect(
        matchPluginSong(
          [cover, nearest],
          name: target.name,
          artists: target.artists,
          durationSeconds: target.duration,
        ),
        cover,
      );
      // 时长差太多：宁可不播
      expect(
        matchPluginSong(
          [wrongDuration],
          name: target.name,
          artists: target.artists,
          durationSeconds: target.duration,
        ),
        isNull,
      );
      // 时长未知：标题一致 + 歌手匹配
      expect(
        matchPluginSong(
          [exact, cover],
          name: target.name,
          artists: target.artists,
          durationSeconds: 0,
        ),
        exact,
      );
      // iOS 别名规则：搜索词含 "jay chou"，结果歌手为「周杰伦」也算匹配（反向不成立）
      final alias = pluginSong('晴天', '周杰伦', 269, id: 'alias');
      expect(
        matchPluginSong(
          [alias],
          name: target.name,
          artists: 'Jay Chou',
          durationSeconds: 269,
        ),
        alias,
      );
      final reverse = pluginSong('晴天', 'Jay Chou', 269, id: 'reverse');
      expect(
        matchPluginSong(
          [reverse],
          name: target.name,
          artists: target.artists,
          durationSeconds: 269,
          strict: true,
        ),
        isNull,
      );
      expect(
        matchPluginSong([], name: 'a', artists: 'b', durationSeconds: 1),
        isNull,
      );
    });
  });

  group('PluginStore / PluginSource', () {
    test('upsertAll 按 id 覆盖，否则追加', () {
      final a = PluginSource.create(
        id: 'a',
        name: 'A',
        kind: PluginKind.http,
        template: 'https://a',
      );
      final b = PluginSource.create(
        id: 'b',
        name: 'B',
        kind: PluginKind.http,
        template: 'https://b',
      );
      final a2 = a.copyWith(name: 'A2');
      expect(PluginStore.upsertAll([a], [b]).map((s) => s.name), ['A', 'B']);
      expect(PluginStore.upsertAll([a, b], [a2]).map((s) => s.name), [
        'A2',
        'B',
      ]);
    });

    test('iOS 第三方音源 JSON 可直接解码', () {
      final sources = PluginSource.listFromJson(
        '[{"id":"x","name":"旧","kind":"keyword","template":"https://t","urlPath":"data.url","headers":{"apiKey":"k"},"quality":"320k","enabled":false}]',
      );
      expect(sources.single.kind, PluginKind.http);
      expect(sources.single.enabled, isFalse);
      expect(sources.single.urlPath, 'data.url');
      final lx = PluginSource.listFromJson(
        '[{"id":"y","name":"lx","kind":"script","script":"globalThis.lx;","headers":{"version":"1"}}]',
      ).single;
      expect(lx.kind, PluginKind.script);
      expect(lx.isScriptSource, isTrue);
      expect(PluginSource.listFromJson('garbage'), isEmpty);
    });

    test('PluginKind.fromStorage', () {
      expect(PluginKind.fromStorage('musicfree'), PluginKind.musicfree);
      expect(PluginKind.fromStorage('lx'), PluginKind.lx);
      expect(PluginKind.fromStorage('keyword'), PluginKind.http);
      expect(PluginKind.fromStorage(null, script: 'x'), PluginKind.script);
    });

    test('PluginException 文案', () {
      expect(const PluginException(PluginErrorKind.timeout).message, '脚本执行超时');
      expect(
        const PluginException(PluginErrorKind.script, 'boom').message,
        '脚本错误：boom',
      );
      expect(
        const PluginException(PluginErrorKind.unsupported, 'search').message,
        '插件不支持：search',
      );
      expect(
        pluginErrorToApiException(
          const PluginException(PluginErrorKind.timeout),
          songName: '晴天',
        ).message,
        '《晴天》脚本执行超时',
      );
    });

    test('newPluginId 为 UUID v4 格式且唯一', () {
      final ids = {for (var i = 0; i < 200; i++) newPluginId()};
      expect(ids, hasLength(200));
      expect(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(ids.first),
        isTrue,
      );
    });

    test('内置音源 id / 安装标记键与 iOS 相同', () {
      expect(PluginStore.builtInLinglanId, 'glass.builtin.linglan.lx.v9');
      expect(
        PluginStore.builtInLinglanInstalledKey,
        'glass.builtin.linglan.lx.installed',
      );
      expect(PluginStore.builtInChangqingId, 'glass.builtin.changqing.svip.v1');
      expect(
        PluginStore.builtInChangqingInstalledKey,
        'glass.builtin.changqing.svip.installed',
      );
      expect(
        PluginStore.removedBuiltInSourceIds,
        contains('glass.preset.cerumusic.free.v1'),
      );
      expect(PluginStore.builtInLinglanAsset, 'assets/js/linglan-lx.js');
      expect(PluginStore.builtInChangqingAsset, 'assets/js/changqing-svip.js');
    });
  });
}
