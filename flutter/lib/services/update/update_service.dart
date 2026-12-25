import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.build,
    required this.apkUrl,
    required this.apkName,
    this.sha256,
    this.size,
    this.notes = '',
  });

  final String version;
  final int build;
  final String apkUrl;
  final String apkName;
  final String? sha256;
  final int? size;
  final String notes;
}

class UpdateCheckResult {
  const UpdateCheckResult({this.update, this.error});

  final UpdateInfo? update;
  final String? error;

  bool get upToDate => update == null && error == null;
}

class UpdateException implements Exception {
  UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Android 更新检查 / 下载 / 安装。
///
/// 默认读取自建更新服务器的 android.json（与 iOS update.json 分开）；
/// 失败时回退 GitHub Releases。可用 `--dart-define=GLASS_ANDROID_UPDATE_URL=...`
/// 覆盖清单地址，仅用于开发测试。
class UpdateService {
  UpdateService({
    Dio? dio,
    String? manifestUrlOverride,
    String? githubReleasesUrlOverride,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               sendTimeout: const Duration(seconds: 20),
               receiveTimeout: const Duration(seconds: 40),
             ),
           ),
       manifestUrl = manifestUrlOverride ?? defaultManifestUrl,
       githubReleasesUrl =
           githubReleasesUrlOverride ?? defaultGithubReleasesUrl;

  static const String defaultManifestUrl = String.fromEnvironment(
    'GLASS_ANDROID_UPDATE_URL',
    defaultValue: 'http://8.163.69.242/glassmusic/android.json',
  );

  static const String defaultGithubReleasesUrl =
      'https://api.github.com/repos/liudubin/glass-music/releases?per_page=20';

  final Dio _dio;
  final String manifestUrl;
  final String githubReleasesUrl;

  Future<UpdateCheckResult> check() async {
    final packageInfo = await PackageInfo.fromPlatform();
    String? serverError;
    try {
      final text = await _fetchText(manifestUrl, headers: const {});
      final decoded = jsonDecode(text);
      final info = _bestFromPayload(
        decoded,
        currentVersion: packageInfo.version,
      );
      if (info != null) {
        if (_isNewer(info, packageInfo)) return UpdateCheckResult(update: info);
        return const UpdateCheckResult();
      }
    } catch (error) {
      serverError = error.toString();
    }

    try {
      final text = await _fetchText(
        githubReleasesUrl,
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'glass-music-android',
        },
      );
      final decoded = jsonDecode(text);
      final info = _bestFromGitHubPayload(decoded);
      if (info != null && _isNewer(info, packageInfo)) {
        return UpdateCheckResult(update: info);
      }
      if (info == null && serverError != null) {
        return UpdateCheckResult(
          error: '更新服务器不可用，GitHub 也没有找到可用的 APK：$serverError',
        );
      }
      return const UpdateCheckResult();
    } catch (error) {
      return UpdateCheckResult(
        error: [
          if (serverError != null) '更新服务器：$serverError',
          'GitHub：$error',
        ].join('；'),
      );
    }
  }

  Future<String> _fetchText(
    String url, {
    required Map<String, String> headers,
  }) async {
    final response = await _dio.get<dynamic>(
      url,
      options: Options(
        headers: headers,
        responseType: ResponseType.plain,
        validateStatus: (_) => true,
      ),
    );
    final status = response.statusCode ?? -1;
    final text = response.data?.toString() ?? '';
    if (status != 200) {
      throw UpdateException('服务器响应异常（$status）');
    }
    return text;
  }

  UpdateInfo? _bestFromPayload(
    dynamic decoded, {
    required String currentVersion,
  }) {
    if (decoded is List) {
      return _bestFromGitHubPayload(decoded);
    }
    final map = asJsonMapLike(decoded);
    if (map.isEmpty) return null;
    if (map.containsKey('apk_url') || map.containsKey('apkUrl')) {
      return _simpleInfo(map);
    }
    return _bestFromGitHubPayload(decoded);
  }

  Map<String, dynamic> asJsonMapLike(dynamic value) {
    if (value is Map) {
      return value.map((key, item) => MapEntry(key.toString(), item));
    }
    return const {};
  }

  UpdateInfo? _simpleInfo(Map<String, dynamic> json) {
    final version = _text(json['version']);
    final apkUrl = _text(json['apk_url'] ?? json['apkUrl']);
    if (version.isEmpty || apkUrl.isEmpty) return null;
    final apkName = _text(json['apk_name'] ?? json['apkName']);
    return UpdateInfo(
      version: version,
      build: _int(json['build']),
      apkUrl: apkUrl,
      apkName: apkName.isEmpty
          ? Uri.tryParse(apkUrl)?.pathSegments.last ?? 'GlassMusic.apk'
          : apkName,
      sha256: _textOrNull(json['sha256']),
      size: json['size'] == null ? null : _int(json['size']),
      notes: _text(json['notes']),
    );
  }

  UpdateInfo? _bestFromGitHubPayload(dynamic decoded) {
    final releases = <Map<String, dynamic>>[];
    if (decoded is List) {
      for (final item in decoded) {
        final map = asJsonMapLike(item);
        if (map.isNotEmpty) releases.add(map);
      }
    } else {
      final single = asJsonMapLike(decoded);
      if (single.isNotEmpty) releases.add(single);
    }
    UpdateInfo? best;
    for (final release in releases) {
      if (_bool(release['draft']) || _bool(release['prerelease'])) continue;
      final tag = _text(release['tag_name'] ?? release['tagName']);
      final version = tag.replaceFirst(RegExp(r'^v'), '');
      if (version.isEmpty) continue;
      final assets = release['assets'];
      if (assets is! List) continue;
      for (final asset in assets) {
        final map = asJsonMapLike(asset);
        final name = _text(map['name']);
        if (!name.toLowerCase().endsWith('.apk')) continue;
        if (name.toLowerCase().contains('debug')) continue;
        final url = _text(map['browser_download_url'] ?? map['url']);
        if (url.isEmpty) continue;
        final info = UpdateInfo(
          version: version,
          build: _buildFromAssetName(name) ?? 0,
          apkUrl: url,
          apkName: name,
          size: map['size'] == null ? null : _int(map['size']),
          notes: _text(release['body']),
        );
        if (best == null ||
            _compareVersions(info.version, best.version) > 0 ||
            (_compareVersions(info.version, best.version) == 0 &&
                info.build > best.build)) {
          best = info;
        }
      }
    }
    return best;
  }

  int? _buildFromAssetName(String name) {
    final match = RegExp(
      r'-(\d+)(?:-debug)?\.apk$',
      caseSensitive: false,
    ).firstMatch(name);
    if (match != null) return int.tryParse(match.group(1) ?? '');
    final any = RegExp(r'(\d+)\.apk$', caseSensitive: false).firstMatch(name);
    return any == null ? null : int.tryParse(any.group(1) ?? '');
  }

  bool _isNewer(UpdateInfo info, PackageInfo current) {
    final comparison = _compareVersions(info.version, current.version);
    if (comparison > 0) return true;
    if (comparison < 0) return false;
    return info.build > (int.tryParse(current.buildNumber) ?? 0);
  }

  int _compareVersions(String a, String b) {
    final left = a.split('.').map((part) => int.tryParse(part) ?? 0).toList();
    final right = b.split('.').map((part) => int.tryParse(part) ?? 0).toList();
    final length = left.length > right.length ? left.length : right.length;
    for (var i = 0; i < length; i++) {
      final l = i < left.length ? left[i] : 0;
      final r = i < right.length ? right[i] : 0;
      if (l != r) return l > r ? 1 : -1;
    }
    return 0;
  }

  Future<File> download(
    UpdateInfo info, {
    void Function(int received, int total)? onProgress,
  }) async {
    final baseDir =
        await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    final directory = Directory('${baseDir.path}/Updates');
    await directory.create(recursive: true);
    // 清理旧安装包，避免长期占用空间。
    try {
      await for (final entity in directory.list()) {
        if (entity is File) await entity.delete();
      }
    } catch (_) {
      // ignore cleanup failures
    }
    final target = File('${directory.path}/${info.apkName}');
    final part = File('${target.path}.part');
    try {
      await _dio.download(
        info.apkUrl,
        part.path,
        deleteOnError: true,
        onReceiveProgress: onProgress,
        options: Options(
          followRedirects: true,
          headers: const {'User-Agent': 'glass-music-android'},
          receiveTimeout: const Duration(minutes: 10),
        ),
      );
      final length = await part.length();
      if (length <= 0) throw UpdateException('下载的安装包为空');
      if (info.size != null && info.size! > 0 && length != info.size) {
        throw UpdateException('安装包大小校验失败（期望 ${info.size}，实际 $length）');
      }
      final expected = info.sha256;
      if (expected != null && expected.isNotEmpty) {
        final actual = (await sha256.bind(part.openRead()).first).toString();
        if (actual.toLowerCase() != expected.toLowerCase()) {
          throw UpdateException('安装包 SHA-256 校验失败');
        }
      }
      if (await target.exists()) await target.delete();
      return await part.rename(target.path);
    } catch (_) {
      if (await part.exists()) {
        try {
          await part.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> install(File apk) async {
    final status = await Permission.requestInstallPackages.request();
    if (!status.isGranted) {
      await openAppSettings();
      throw UpdateException('请先允许 Glass Music 安装未知应用，然后重试');
    }
    final result = await OpenFilex.open(apk.path);
    if (result.type != ResultType.done) {
      throw UpdateException('无法打开系统安装器：${result.message}');
    }
  }

  Future<void> cleanupDownloaded() async {
    try {
      final baseDir =
          await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
      final directory = Directory('${baseDir.path}/Updates');
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // ignore
    }
  }

  String _text(dynamic value) => value == null ? '' : value.toString().trim();
  String? _textOrNull(dynamic value) {
    final text = _text(value);
    return text.isEmpty ? null : text;
  }

  int _int(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }

  bool _bool(dynamic value) => value == true || value == 1 || value == 'true';
}
