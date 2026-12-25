import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/services/update/update_service.dart';
import 'package:package_info_plus/package_info_plus.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.responses);

  final Map<String, ({int status, String body})> responses;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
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
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

UpdateService _service(Map<String, ({int status, String body})> responses) {
  final dio = Dio();
  dio.httpClientAdapter = _FakeAdapter(responses);
  return UpdateService(
    dio: dio,
    manifestUrlOverride: 'https://example.test/android.json',
    githubReleasesUrlOverride: 'https://example.test/releases',
  );
}

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'Glass Music',
      packageName: 'com.liudubin.glassmusic',
      version: '0.1.10',
      buildNumber: '10',
      buildSignature: '',
    );
  });

  test('custom server newer version is an update', () async {
    final service = _service({
      'https://example.test/android.json': (
        status: 200,
        body: jsonEncode({
          'version': '0.1.11',
          'build': 11,
          'apk_url': 'http://example.test/GlassMusicAndroid-v0.1.11-11.apk',
          'apk_name': 'GlassMusicAndroid-v0.1.11-11.apk',
          'sha256': 'abc',
          'size': 123,
          'notes': 'notes',
        }),
      ),
    });
    final result = await service.check();
    expect(result.update, isNotNull);
    expect(result.update!.version, '0.1.11');
    expect(result.update!.build, 11);
    expect(result.update!.sha256, 'abc');
    expect(result.update!.apkName, endsWith('.apk'));
  });

  test('same version with higher build is an update', () async {
    final service = _service({
      'https://example.test/android.json': (
        status: 200,
        body: jsonEncode({
          'version': '0.1.10',
          'build': 12,
          'apk_url': 'http://example.test/GlassMusicAndroid-v0.1.10-12.apk',
        }),
      ),
    });
    final result = await service.check();
    expect(result.update, isNotNull);
    expect(result.update!.build, 12);
  });

  test('same version and build is up to date', () async {
    final service = _service({
      'https://example.test/android.json': (
        status: 200,
        body: jsonEncode({
          'version': '0.1.10',
          'build': 10,
          'apk_url': 'http://example.test/GlassMusicAndroid-v0.1.10-10.apk',
        }),
      ),
    });
    final result = await service.check();
    expect(result.upToDate, isTrue);
  });

  test('server failure falls back to GitHub releases', () async {
    final service = _service({
      'https://example.test/android.json': (status: 500, body: 'error'),
      'https://example.test/releases': (
        status: 200,
        body: jsonEncode([
          {
            'tag_name': 'v0.1.11',
            'draft': false,
            'prerelease': false,
            'body': 'GitHub notes',
            'assets': [
              {
                'name': 'GlassMusicAndroid-v0.1.11-20-debug.apk',
                'browser_download_url': 'https://example.test/debug.apk',
                'size': 1,
              },
              {
                'name': 'GlassMusicAndroid-v0.1.11-20.apk',
                'browser_download_url': 'https://example.test/release.apk',
                'size': 99,
              },
            ],
          },
        ]),
      ),
    });
    final result = await service.check();
    expect(result.update, isNotNull);
    expect(result.update!.version, '0.1.11');
    expect(result.update!.build, 20);
    expect(result.update!.apkUrl, 'https://example.test/release.apk');
    expect(result.update!.notes, 'GitHub notes');
  });

  test('both sources failing reports an error', () async {
    final service = _service({
      'https://example.test/android.json': (status: 500, body: 'error'),
      'https://example.test/releases': (status: 500, body: 'error'),
    });
    final result = await service.check();
    expect(result.update, isNull);
    expect(result.error, isNotNull);
  });
}
