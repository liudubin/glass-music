import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/services/stats/online_stats_reporter.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 录制所有请求体，并可指定返回状态码。
class _RecordingAdapter implements HttpClientAdapter {
  final List<({String url, Map<String, dynamic> body})> requests = [];
  int status = 200;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final builder = BytesBuilder();
    await requestStream?.forEach(builder.add);
    final text = utf8.decode(builder.takeBytes());
    requests.add((
      url: options.uri.toString(),
      body: jsonDecode(text) as Map<String, dynamic>,
    ));
    return ResponseBody.fromString(
      '{"ok":true}',
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RecordingAdapter adapter;
  late SharedPreferences prefs;
  late DateTime now;
  late bool enabled;
  late OnlineStatsReporter reporter;

  OnlineStatsReporter build({Duration interval = const Duration(seconds: 60)}) {
    final dio = Dio()..httpClientAdapter = adapter;
    return OnlineStatsReporter(
      prefs: prefs,
      dio: dio,
      isEnabled: () => enabled,
      endpoint: 'https://example.test/report',
      now: () => now,
      interval: interval,
    );
  }

  setUp(() async {
    PackageInfo.setMockInitialValues(
      appName: 'Glass Music',
      packageName: 'com.liudubin.glassmusic',
      version: '0.1.11',
      buildNumber: '270',
      buildSignature: '',
    );
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    adapter = _RecordingAdapter();
    now = DateTime(2026, 12, 26, 16);
    enabled = true;
    reporter = build();
  });

  test('install id is 32 hex chars and persisted across instances', () {
    final id = reporter.installId;
    expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(build().installId, id);
    expect(prefs.getString(OnlineStatsReporter.installIdKey), id);
  });

  test('start() treats the app as foreground and sends immediately', () async {
    reporter.start();
    await reporter.tick(); // 返回 start() 已触发的在途请求
    reporter.stop();
    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.single.body['foreground'], isTrue);
    expect(adapter.requests.single.body['interval_seconds'], 0);
  });

  test(
    'first tick when foreground announces presence with interval 0',
    () async {
      reporter.setForeground(true);
      await reporter.tick();
      expect(adapter.requests, hasLength(1));
      final body = adapter.requests.single.body;
      expect(adapter.requests.single.url, 'https://example.test/report');
      expect(body['install_id'], reporter.installId);
      expect(body['platform'], 'android');
      expect(body['app_version'], '0.1.11');
      expect(body['build'], '270');
      expect(body['interval_seconds'], 0);
      expect(body['listening_seconds'], 0);
      expect(body['foreground'], isTrue);
      expect(body['playing'], isFalse);
    },
  );

  test(
    'next tick carries elapsed interval and pending listening, then clears it',
    () async {
      reporter.setForeground(true);
      await reporter.tick();
      reporter.addListening(12.5);
      now = now.add(const Duration(seconds: 61));
      await reporter.tick();
      final body = adapter.requests.last.body;
      expect(body['interval_seconds'], closeTo(61, 0.01));
      expect(body['listening_seconds'], 12.5);
      expect(reporter.pendingListening, 0);
    },
  );

  test('gap longer than 150s is not counted', () async {
    reporter.setForeground(true);
    await reporter.tick();
    now = now.add(const Duration(minutes: 10));
    await reporter.tick();
    expect(adapter.requests.last.body['interval_seconds'], 0);
  });

  test('inactive in background skips the tick and resets the origin', () async {
    reporter.setForeground(true);
    await reporter.tick();
    reporter.setForeground(false);
    now = now.add(const Duration(seconds: 30));
    await reporter.tick();
    expect(adapter.requests, hasLength(1));
    reporter.setForeground(true); // setForeground(true) 自身会立刻 tick
    final body = adapter.requests.last.body;
    expect(body['interval_seconds'], 0, reason: '后台闲置的 30 s 不应计入');
    expect(body['foreground'], isTrue);
  });

  test('background playback still counts as active', () async {
    reporter.setForeground(false);
    reporter.setPlaying(true); // setPlaying(true) 自身会立刻 tick
    await reporter.tick();
    final body = adapter.requests.last.body;
    expect(body['foreground'], isFalse);
    expect(body['playing'], isTrue);
  });

  test('disabled sends nothing and resets the origin', () async {
    reporter.setForeground(true);
    await reporter.tick();
    enabled = false;
    now = now.add(const Duration(seconds: 61));
    await reporter.tick();
    expect(adapter.requests, hasLength(1));
    enabled = true;
    await reporter.tick();
    expect(
      adapter.requests.last.body['interval_seconds'],
      0,
      reason: '关闭期间的时长不应补报',
    );
  });

  test(
    'failed request keeps listening pending for the next heartbeat',
    () async {
      reporter.setForeground(true);
      await reporter.tick();
      reporter.addListening(30);
      adapter.status = 500;
      now = now.add(const Duration(seconds: 61));
      await reporter.tick();
      expect(reporter.pendingListening, 30);
      adapter.status = 200;
      now = now.add(const Duration(seconds: 61));
      await reporter.tick();
      final body = adapter.requests.last.body;
      expect(body['listening_seconds'], 30);
      expect(
        body['interval_seconds'],
        closeTo(61, 0.01),
        reason: '失败那次覆盖的时长随本次补报',
      );
      expect(reporter.pendingListening, 0);
    },
  );
}
