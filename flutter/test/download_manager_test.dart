import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/services/download/download_manager.dart';
import 'package:glass_music/services/plugin/plugin_models.dart';
import 'package:glass_music/services/plugin/plugin_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 伪造 CDN：按 URL 返回不同内容。
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _audio(
  int bytes, {
  String contentType = 'audio/mpeg',
  int status = 200,
}) {
  // MP3 帧同步头 + 填充，确保通过「非文本 / 大于 1KB」校验
  final data = Uint8List(bytes);
  data[0] = 0xFF;
  data[1] = 0xFB;
  for (var i = 2; i < bytes; i++) {
    data[i] = i % 251;
  }
  return ResponseBody.fromBytes(
    data,
    status,
    headers: {
      Headers.contentTypeHeader: [contentType],
      Headers.contentLengthHeader: ['$bytes'],
    },
  );
}

const _song = Song(
  id: 123,
  name: '晴天',
  artists: '周杰伦',
  album: '叶惠美',
  duration: 269,
  source: SongSource.netease,
);

Song _qqSong(String mid) => Song(
  id: 456,
  name: 'Track/A:B',
  artists: 'Someone',
  album: '',
  duration: 100,
  source: SongSource.qq,
  qqMid: mid,
);

Future<ProviderContainer> _container(
  Directory docs,
  ResponseBody Function(RequestOptions) handler, {
  AudioQuality quality = AudioQuality.exhigh,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final dio = Dio()..httpClientAdapter = _FakeAdapter(handler);
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDocumentsDirectoryProvider.overrideWithValue(Future.value(docs)),
      pluginDioProvider.overrideWithValue(dio),
      downloadUrlResolverProvider.overrideWithValue(
        (Song song, ThirdPartyAudioQuality q) async => ResolvedDownloadUrl(
          url: Uri.parse(
            'https://cdn.example.test/${song.source.name}-${song.id}.mp3',
          ),
          actualQuality: q,
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  final notifier = container.read(downloadManagerProvider.notifier);
  await notifier.setDownloadQuality(quality);
  return container;
}

Future<T> _eventually<T>(
  T Function() read,
  bool Function(T) done, {
  String? reason,
}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (DateTime.now().isBefore(deadline)) {
    final value = read();
    if (done(value)) return value;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  fail('timed out waiting${reason == null ? '' : ' for $reason'}: ${read()}');
}

/// 等待某个下载项满足条件（非空）。
Future<DownloadItem> _item(
  ProviderContainer container,
  String id,
  bool Function(DownloadItem) done, {
  String? reason,
}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (DateTime.now().isBefore(deadline)) {
    final item = container.read(downloadManagerProvider).byId(id);
    if (item != null && done(item)) return item;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  fail(
    'timed out waiting for download item $id${reason == null ? '' : ' ($reason)'}',
  );
}

void main() {
  late Directory docs;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('glass_download_test');
  });

  tearDown(() async {
    // 索引落盘是异步的：Windows 下目录仍被占用时重试删除
    for (var attempt = 0; attempt < 20 && await docs.exists(); attempt++) {
      try {
        await docs.delete(recursive: true);
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  });

  group('文件命名', () {
    test('safeFileId 由 identityKey 安全化而来', () {
      expect(DownloadManager.safeFileId(_song), 'netease-123');
      expect(DownloadManager.safeFileId(_qqSong('003aAYrm3GE0Ac')), 'qq-456');
    });

    test('特殊字符替换为下划线', () {
      expect(DownloadItem.safeName('a/b:c*d'), 'a_b_c_d');
      expect(DownloadItem.safeName('酷狗-歌名 (Live)'), '酷狗-歌名__Live_');
    });

    test('平台子目录与平台前缀一致', () {
      expect(DownloadManager.platformFolder(_song), 'netease');
      expect(DownloadManager.platformFolder(_qqSong('x')), 'qq');
    });
  });

  group('扩展名推断（iOS fileExtension 语义）', () {
    test('优先响应 MIME', () {
      expect(
        DownloadManager.fileExtensionFor(contentType: 'audio/mpeg'),
        'mp3',
      );
      expect(
        DownloadManager.fileExtensionFor(contentType: 'audio/MP4; codecs=mp4a'),
        'm4a',
      );
      expect(
        DownloadManager.fileExtensionFor(contentType: 'audio/flac'),
        'flac',
      );
      expect(
        DownloadManager.fileExtensionFor(
          contentType: 'application/octet-stream; x=flac',
        ),
        'flac',
      );
    });

    test('其次 URL 路径，再退回音质默认值', () {
      expect(
        DownloadManager.fileExtensionFor(
          contentType: '',
          url: Uri.parse('https://x.test/a/b.M4A?x=1'),
        ),
        'm4a',
      );
      expect(
        DownloadManager.fileExtensionFor(
          contentType: '',
          url: Uri.parse('https://x.test/a.exe'),
        ),
        'mp3',
      );
      expect(
        DownloadManager.fileExtensionFor(
          contentType: '',
          quality: ThirdPartyAudioQuality.flac,
        ),
        'flac',
      );
    });
  });

  group('下载 + 索引持久化', () {
    test('下载到 Downloads/<platform>/<safe id>.<ext> 并写入 index.json', () async {
      final container = await _container(docs, (_) => _audio(4096));
      final notifier = container.read(downloadManagerProvider.notifier);
      final item = await notifier.download(_song);
      expect(item.status, DownloadStatus.queued);
      expect(item.quality, AudioQuality.exhigh);

      final done = await _item(
        container,
        DownloadManager.safeFileId(_song),
        (item) => item.status == DownloadStatus.done,
        reason: 'download done',
      );
      expect(done.size, 4096);
      expect(done.received, 4096);
      expect(done.actualQuality, ThirdPartyAudioQuality.kb320);
      expect(done.downgraded, isFalse);

      final expected =
          '${docs.path}${Platform.pathSeparator}Downloads'
          '${Platform.pathSeparator}netease${Platform.pathSeparator}netease-123.mp3';
      expect(done.path, expected);
      expect(await File(expected).exists(), isTrue);
      expect(await File(expected).length(), 4096);
      // 临时文件已被改名
      expect(
        await File('${expected.substring(0, expected.length - 4)}.part')
            .exists(),
        isFalse,
      );

      final index = jsonDecode(
        await File(
          '${docs.path}${Platform.pathSeparator}Downloads'
          '${Platform.pathSeparator}${DownloadManager.indexFileName}',
        ).readAsString(),
      );
      final items = asJsonList(asJsonMap(index)['items']);
      expect(items, hasLength(1));
      expect(asJsonMap(items.single)['status'], 'done');
      expect(asJsonMap(items.single)['path'], expected);
      expect(asJsonMap(asJsonMap(items.single)['song'])['name'], '晴天');
      expect(asJsonMap(items.single)['actualQuality'], '320k');

      // 本地文件查询
      expect(await notifier.localFilePathFor(_song), expected);
      expect(await notifier.localFileFor(_song), isNotNull);
      expect(await notifier.localFileFor(_qqSong('none')), isNull);

      // 重复下载同一首：直接返回已完成记录，不再排队
      final again = await notifier.download(_song);
      expect(again.status, DownloadStatus.done);
      expect(container.read(downloadManagerProvider).active, isEmpty);
      expect(container.read(downloadBannerProvider), isNull);
    });

    test('删除：移除文件与索引', () async {
      final container = await _container(docs, (_) => _audio(2048));
      final notifier = container.read(downloadManagerProvider.notifier);
      await notifier.download(_song);
      final done = await _item(
        container,
        DownloadManager.safeFileId(_song),
        (item) => item.status == DownloadStatus.done,
      );
      await notifier.delete(done.id);
      expect(await File(done.path!).exists(), isFalse);
      expect(container.read(downloadManagerProvider).bySong(_song), isNull);
      await _eventually(
        () => jsonDecode(
          File(
            '${docs.path}${Platform.pathSeparator}Downloads${Platform.pathSeparator}index.json',
          ).readAsStringSync(),
        ),
        (index) => asJsonList(asJsonMap(index)['items']).isEmpty,
        reason: 'index rewritten',
      );
    });

    test('重启后从 index.json 恢复已完成记录', () async {
      final container = await _container(docs, (_) => _audio(3000));
      final notifier = container.read(downloadManagerProvider.notifier);
      await notifier.download(_qqSong('003aAYrm3GE0Ac'));
      final done = await _item(
        container,
        'qq-456',
        (item) => item.status == DownloadStatus.done,
      );

      // 模拟重启：新容器只凭磁盘索引恢复
      final restored = await _container(docs, (_) => _audio(1));
      final item = await _item(
        restored,
        'qq-456',
        (item) => true,
        reason: 'index restored',
      );
      expect(item.status, DownloadStatus.done);
      expect(item.path, done.path);
      expect(item.song.qqMid, '003aAYrm3GE0Ac');
      expect(await File(done.path!).exists(), isTrue);
    });

    test('重启后进行中的任务：无临时文件则标记失败', () async {
      final index = File(
        '${docs.path}${Platform.pathSeparator}Downloads'
        '${Platform.pathSeparator}${DownloadManager.indexFileName}',
      );
      await index.create(recursive: true);
      await index.writeAsString(
        jsonEncode({
          'version': 1,
          'items': [
            {
              'id': 'netease-123',
              'song': _song.toJson(),
              'quality': 'exhigh',
              'createdAt': DateTime.now().millisecondsSinceEpoch,
              'status': 'downloading',
              'size': 0,
              'received': 100,
              'total': 0,
            },
          ],
        }),
      );
      final container = await _container(docs, (_) => _audio(1));
      final item = await _item(
        container,
        'netease-123',
        (_) => true,
        reason: 'index restored',
      );
      expect(item.status, DownloadStatus.failed);
    });
  });

  group('校验与失败', () {
    test('HTTP 200 的 JSON 错误页不会被保存为歌曲，音质链全部失败后标记 failed', () async {
      final container = await _container(
        docs,
        (_) => ResponseBody.fromString(
          '{"code":500,"msg":"vip only"}',
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
      final notifier = container.read(downloadManagerProvider.notifier);
      await notifier.download(_song, quality: AudioQuality.exhigh);
      final failed = await _item(
        container,
        DownloadManager.safeFileId(_song),
        (item) => item.status == DownloadStatus.failed,
        reason: 'download failed',
      );
      expect(failed.error, '返回内容不是有效音频');
      expect(failed.path, isNull);
      final folder = Directory(
        '${docs.path}${Platform.pathSeparator}Downloads${Platform.pathSeparator}netease',
      );
      if (await folder.exists()) {
        await for (final entity in folder.list()) {
          fail('不应留下文件：${entity.path}');
        }
      }
      expect(container.read(downloadBannerProvider), isNull);
    });

    test('文本 / HTML 响应同样被拒绝', () async {
      final container = await _container(
        docs,
        (_) => ResponseBody.fromString(
          '<html>blocked</html>',
          200,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          },
        ),
      );
      final notifier = container.read(downloadManagerProvider.notifier);
      await notifier.download(_song, quality: AudioQuality.standard);
      final failed = await _item(
        container,
        DownloadManager.safeFileId(_song),
        (item) => item.status == DownloadStatus.failed,
      );
      expect(failed.error, '返回内容不是有效音频');
    });

    test('解析不到播放地址：全部音质失败后 failed', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDocumentsDirectoryProvider.overrideWithValue(Future.value(docs)),
          pluginDioProvider.overrideWithValue(Dio()),
          downloadUrlResolverProvider.overrideWithValue(
            (Song _, ThirdPartyAudioQuality _) async => null,
          ),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(downloadManagerProvider.notifier);
      await notifier.download(_song, quality: AudioQuality.lossless);
      final failed = await _item(
        container,
        DownloadManager.safeFileId(_song),
        (item) => item.status == DownloadStatus.failed,
      );
      expect(failed.error, contains('无法解析播放地址'));
    });
  });

  group('设置', () {
    test('下载音质独立于播放音质，键与 iOS 一致（默认 320k）', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDocumentsDirectoryProvider.overrideWithValue(Future.value(docs)),
        ],
      );
      addTearDown(container.dispose);
      expect(
        container.read(downloadManagerProvider).downloadQuality,
        AudioQuality.exhigh,
      );
      await container
          .read(downloadManagerProvider.notifier)
          .setDownloadQuality(AudioQuality.lossless);
      expect(prefs.getString('glass.downloadAudioQuality'), 'flac');
      expect(
        container.read(downloadManagerProvider).downloadQuality,
        AudioQuality.lossless,
      );
    });

    test('读取 iOS 写入的旧值', () async {
      SharedPreferences.setMockInitialValues({
        'glass.downloadAudioQuality': '128k',
      });
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDocumentsDirectoryProvider.overrideWithValue(Future.value(docs)),
        ],
      );
      addTearDown(container.dispose);
      expect(
        container.read(downloadManagerProvider).downloadQuality,
        AudioQuality.standard,
      );
    });
  });

  group('横幅', () {
    test('批量下载显示 总数 / 已完成，完成后清零', () async {
      final songs = [
        _song,
        _qqSong('mid-a'),
        const Song(
          id: 9,
          name: 'x',
          artists: 'y',
          album: '',
          duration: 1,
          source: SongSource.kugou,
        ),
      ];
      final container = await _container(docs, (_) => _audio(1500));
      final notifier = container.read(downloadManagerProvider.notifier);
      await notifier.downloadAll(songs, quality: AudioQuality.standard);
      final banner = container.read(downloadBannerProvider);
      expect(banner, isNotNull);
      expect(banner!.batchTotal, 3);
      await _eventually(
        () => container.read(downloadManagerProvider).items,
        (items) =>
            items.length == 3 &&
            items.every((item) => item.status == DownloadStatus.done),
        reason: 'batch done',
      );
      final finished = container.read(downloadManagerProvider);
      expect(finished.batchDone, 3);
      expect(finished.batchTotal, 3);
      // 收尾后 2.5s 清零
      await _eventually(
        () => container.read(downloadBannerProvider),
        (banner) => banner == null,
        reason: 'banner cleared',
      );
      expect(container.read(downloadManagerProvider).completed, hasLength(3));
      final kugouDir = Directory(
        '${docs.path}${Platform.pathSeparator}Downloads${Platform.pathSeparator}kugou',
      );
      expect(await kugouDir.exists(), isTrue);
      expect(kugouDir.listSync().single.path, endsWith('kugou-9.mp3'));
    });
  });
}
