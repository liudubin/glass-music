import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/services/plugin/plugin_models.dart';
import 'package:glass_music/services/plugin/source_import_parser.dart';
import 'package:glass_music/services/plugin/unblock_service.dart';

const _musicFreePlugin = r'''
/*!
 * @name 测试音源
 * @description 一个用于单元测试的 MusicFree 插件
 * @version 1.2.3
 * @author tester
 * @srcUrl https://example.test/plugin.js
 */
const { Axios } = require('crypto-js');
let srcUrl = 'https://example.test/plugin.js';
let version = '1.2.3';
let platform = '测试平台';
async function search(query, page, type) {
  return { isEnd: true, data: [] };
}
async function getMediaSource(musicItem, quality) {
  return { url: 'https://cdn.example.test/a.mp3' };
}
module.exports = { platform, version, srcUrl, search, getMediaSource, getLyric };
''';

const _lxScript = r'''
/*!
 * @name 聆澜音源(测试)
 * @description 测试
 * @version 9.1.2
 * @author 时迁酱
 */
const { EVENT_NAMES, request, on, send } = globalThis.lx;
on(EVENT_NAMES.request, ({ source, action, info }) => {
  return Promise.resolve('https://cdn.example.test/' + source + '.mp3');
});
send(EVENT_NAMES.inited, { openDevTools: false, sources: { wy: {}, tx: {} } });
''';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.responses);

  final Map<String, ({int status, String body, String contentType})> responses;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final response = responses[options.uri.toString()];
    if (response == null) {
      return ResponseBody.fromString('', 404);
    }
    return ResponseBody.fromString(
      response.body,
      response.status,
      headers: {
        Headers.contentTypeHeader: [response.contentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(
  Map<String, ({int status, String body, String contentType})> responses,
) {
  final dio = Dio();
  dio.httpClientAdapter = _FakeAdapter(responses);
  return dio;
}

void main() {
  group('MusicFree 插件', () {
    test('识别 module.exports 插件并提取头信息 / srcUrl / version / platform', () {
      final sources = SourceImportParser.parse(
        _musicFreePlugin,
        fallbackName: '粘贴导入',
      );
      expect(sources, hasLength(1));
      final source = sources.single;
      expect(source.kind, PluginKind.musicfree);
      expect(source.rawKind, 'musicfree');
      expect(source.name, '测试平台');
      expect(source.headers['srcUrl'], 'https://example.test/plugin.js');
      expect(source.headers['version'], '1.2.3');
      expect(source.headers['description'], '一个用于单元测试的 MusicFree 插件');
      // 与 iOS 一致：保存的脚本去掉首尾空白
      expect(source.script, _musicFreePlugin.trim());
      expect(source.enabled, isTrue);
      expect(source.updateUrl, 'https://example.test/plugin.js');
    });

    test('JSON 往返保留类型与元数据', () {
      final source = SourceImportParser.parse(_musicFreePlugin).single;
      final restored = PluginSource.fromJson(source.toJson());
      expect(restored.kind, PluginKind.musicfree);
      expect(restored.rawKind, 'musicfree');
      expect(restored.platform, '测试平台');
      expect(restored.version, '1.2.3');
      expect(restored.script, _musicFreePlugin.trim());
    });
  });

  group('LX 脚本', () {
    test('识别 globalThis.lx + EVENT_NAMES.request 脚本并保留脚本本身', () {
      final sources = SourceImportParser.parse(_lxScript, fallbackName: '聆澜音源');
      expect(sources, hasLength(1));
      final source = sources.single;
      expect(source.kind, PluginKind.lx);
      expect(source.isScriptSource, isTrue);
      expect(source.name, '聆澜音源(测试)');
      expect(source.headers['version'], '9.1.2');
      expect(source.headers['author'], '时迁酱');
      expect(source.template, isEmpty);
      // 与 iOS 一致：保存的脚本去掉了首尾空白
      expect(source.script, _lxScript.trim());
    });

    test('内置脚本内含 SERVER_SCRIPT_CONFIG 时仍保留可执行脚本', () {
      const script = '''
const { EVENT_NAMES, request, on } = globalThis.lx;
const SERVER_SCRIPT_CONFIG = {"name":"cfg","apiUrl":"https://api.example.test"};
module.exports = { musicUrl: async () => 'https://cdn.example.test/x.mp3' };
on(EVENT_NAMES.request, () => Promise.resolve('https://cdn.example.test/x.mp3'));
''';
      final sources = SourceImportParser.parse(script);
      expect(sources.single.kind, PluginKind.lx);
      expect(sources.single.script, script.trim());
    });

    test('JSON 往返：lx 类型优先于 rawKind=script', () {
      final source = SourceImportParser.parse(_lxScript).single;
      final restored = PluginSource.fromJson(source.toJson());
      expect(restored.kind, PluginKind.lx);
      expect(restored.isScriptSource, isTrue);
    });
  });

  group('JSON / 配置块', () {
    test('数组 JSON 解析为 http 模板音源', () {
      const json =
          '[{"name":"接口A","apiUrl":"https://api.example.test","apiKey":"k0","apiKeys":"k1,k2","source":"netease","qualities":["128k","320k"],"enabled":false}]';
      final sources = SourceImportParser.parse(json);
      expect(sources, hasLength(1));
      final source = sources.single;
      expect(source.kind, PluginKind.http);
      expect(source.name, '接口A');
      expect(
        source.template,
        'https://api.example.test/url?source={source}&songId={id}&quality={quality}',
      );
      expect(source.headers['apiKey'], 'k0');
      expect(source.headers['apiKeys'], 'k1,k2');
      // iOS：apiKeys 按逗号拆分且排在 apiKey 之前
      expect(UnblockService.sourceAPIKeys(source), ['k1', 'k2', 'k0']);
      expect(source.headers['source'], 'wy');
      expect(source.headers['qualities'], '128k,320k');
      expect(source.enabled, isFalse);
    });

    test('{sources:[...]} 包装与点分 urlPath', () {
      const json =
          '{"sources":[{"name":"S","template":"https://x.example.test/url?id={id}","urlPath":"data.url|url","kind":"http"}]}';
      final source = SourceImportParser.parse(json).single;
      expect(source.name, 'S');
      expect(source.urlPath, 'data.url|url');
      expect(source.kind, PluginKind.http);
    });

    test('module.exports 配置块：合法 JSON（嵌套对象）也能完整提取', () {
      const text = '''
// some wrapper
module.exports = {
  "name": "cfg-source",
  "apiUrl": "https://api.example.test",
  "headers": { "X-Token": "abc", "Referer": "https://r.example.test/" },
  "quality": "flac"
};
''';
      final source = SourceImportParser.parse(text).single;
      expect(source.name, 'cfg-source');
      expect(source.headers['X-Token'], 'abc');
      expect(source.headers['Referer'], 'https://r.example.test/');
      expect(source.quality, 'flac');
      // iOS：module.exports 里的配置对象按“接口模板音源”（kind=keyword）导入，不带脚本
      expect(source.kind, PluginKind.http);
      expect(source.isScriptSource, isFalse);
      expect(source.script, isNull);
    });

    test('module.exports 配置块是 JS 字面量（未加引号的 key）时不是 JSON，退回脚本音源', () {
      const text = '''
module.exports = {
  name: "cfg-source",
  apiUrl: "https://api.example.test"
};
''';
      final source = SourceImportParser.parse(text).single;
      expect(source.isScriptSource, isTrue);
      expect(source.script, text.trim());
    });

    test('注释头配置（@name/@template/@headers）', () {
      const text = '''
/*
 * @name 头部音源
 * @kind http
 * @template https://api.example.test/url?source={source}&songId={id}&quality={quality}
 * @headers {"X-Token":"abc"}
 * @source qq
 * @enabled false
 */
''';
      final source = SourceImportParser.parse(text).single;
      expect(source.name, '头部音源');
      expect(source.kind, PluginKind.http);
      expect(source.headers['X-Token'], 'abc');
      expect(source.headers['source'], 'tx');
      expect(source.enabled, isFalse);
    });
  });

  group('HTTP 订阅', () {
    test('识别 MusicFree 订阅清单 {"plugins":[{name,url,version}]}', () {
      const manifest =
          '{"plugins":[{"name":"元力音源","url":"https://example.test/a.js","version":"2.0"},{"title":"B","script":"b.js"}]}';
      final entries = SourceImportParser.parsePluginSubscription(manifest);
      expect(entries, isNotNull);
      expect(entries!.map((e) => e.name).toList(), ['元力音源', 'B']);
      expect(entries[1].url, 'b.js');
    });

    test('订阅 URL 返回清单时逐条下载插件并按条目命名', () async {
      final dio = _dio({
        'https://example.test/sub.json': (
          status: 200,
          body:
              '{"plugins":[{"name":"元力音源","url":"https://example.test/a.js","version":"2.0"},'
              '{"name":"相对","url":"b.js"}]}',
          contentType: 'application/json',
        ),
        'https://example.test/a.js': (
          status: 200,
          body: _musicFreePlugin,
          contentType: 'text/javascript',
        ),
        'https://example.test/b.js': (
          status: 200,
          body: _musicFreePlugin,
          contentType: 'text/javascript',
        ),
      });
      final sources = await SourceImportParser.fetch(
        'https://example.test/sub.json',
        dio: dio,
      );
      expect(sources, hasLength(2));
      expect(sources[0].kind, PluginKind.musicfree);
      expect(sources[0].name, '元力音源');
      expect(sources[0].headers['version'], '2.0');
      expect(sources[0].headers['pluginUrl'], 'https://example.test/a.js');
      expect(sources[1].headers['pluginUrl'], 'https://example.test/b.js');
    });

    test('订阅 URL 直接返回 LX 脚本：按文件名作为回退名称', () async {
      final dio = _dio({
        'https://example.test/scripts/my-lx-source.js': (
          status: 200,
          body: _lxScript,
          contentType: 'text/javascript',
        ),
      });
      final sources = await SourceImportParser.fetch(
        'https://example.test/scripts/my-lx-source.js',
        dio: dio,
      );
      expect(sources.single.kind, PluginKind.lx);
      expect(sources.single.name, '聆澜音源(测试)');
    });

    test('HTTP 非 2xx 抛出 network 错误', () async {
      final dio = _dio({
        'https://example.test/bad.js': (
          status: 500,
          body: 'err',
          contentType: 'text/plain',
        ),
      });
      expect(
        () => SourceImportParser.fetch('https://example.test/bad.js', dio: dio),
        throwsA(
          isA<SourceImportException>().having(
            (e) => e.kind,
            'kind',
            SourceImportErrorKind.network,
          ),
        ),
      );
    });

    test('非 http(s) 链接抛出 invalidURL', () async {
      expect(
        () =>
            SourceImportParser.fetch('ftp://example.test/a.js', dio: _dio({})),
        throwsA(
          isA<SourceImportException>().having(
            (e) => e.kind,
            'kind',
            SourceImportErrorKind.invalidURL,
          ),
        ),
      );
    });
  });

  group('无效输入', () {
    test('空内容抛出 empty', () {
      expect(
        () => SourceImportParser.parse('   \n\t '),
        throwsA(
          isA<SourceImportException>().having(
            (e) => e.kind,
            'kind',
            SourceImportErrorKind.empty,
          ),
        ),
      );
    });

    test('无法识别的纯文本抛出 unsupported', () {
      expect(
        () => SourceImportParser.parse('hello world, 这不是音源'),
        throwsA(
          isA<SourceImportException>().having(
            (e) => e.kind,
            'kind',
            SourceImportErrorKind.unsupported,
          ),
        ),
      );
    });

    test('没有 script / template 的 JSON 对象不被接受', () {
      expect(
        () => SourceImportParser.parse('{"foo":"bar"}'),
        throwsA(isA<SourceImportException>()),
      );
    });

    test('订阅清单全部下载失败抛出 noValidSource', () async {
      final dio = _dio({});
      final entries = SourceImportParser.parsePluginSubscription(
        '{"plugins":[{"name":"x","url":"https://example.test/missing.js"}]}',
      );
      expect(
        () => SourceImportParser.fetchPluginSubscription(entries!, dio: dio),
        throwsA(
          isA<SourceImportException>().having(
            (e) => e.kind,
            'kind',
            SourceImportErrorKind.noValidSource,
          ),
        ),
      );
    });
  });

  test('唯一去重：相同配置只保留一个', () {
    final json = jsonEncode([
      {'name': 'dup', 'template': 'https://api.example.test/url?id={id}'},
      {'name': 'dup', 'template': 'https://api.example.test/url?id={id}'},
    ]);
    expect(SourceImportParser.parse(json), hasLength(1));
  });
}
