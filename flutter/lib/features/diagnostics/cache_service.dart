import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../services/plugin/plugin_providers.dart';

/// 缓存分类（枚举顺序即页面展示顺序）。
enum CacheCategory {
  images('images'),
  temp('temp'),
  network('network'),
  downloads('downloads'),
  localMusic('localMusic'),
  logs('logs');

  const CacheCategory(this.storageKey);

  /// 稳定标识（测试 Key / 日志用）。
  final String storageKey;
}

/// 各分类的字节数；缺失的类别按 0 处理。
@immutable
class CacheSizes {
  const CacheSizes(this.bytes);

  const CacheSizes.empty() : bytes = const {};

  final Map<CacheCategory, int> bytes;

  int bytesFor(CacheCategory category) => bytes[category] ?? 0;

  int get total => bytes.values.fold(0, (sum, value) => sum + value);

  /// 某类清零后的副本（测试 / 假实现用）。
  CacheSizes without(CacheCategory category) {
    return CacheSizes({...bytes, category: 0});
  }
}

/// 临时目录（`getTemporaryDirectory()`）；测试可 override。
final temporaryDirectoryProvider = Provider<Future<Directory>>(
  (ref) => getTemporaryDirectory(),
);

/// 缓存统计与清理服务。
///
/// Android（`path_provider`）路径约定：
/// - 图片缓存：临时目录与支持目录下名字以 `libCachedImage` 开头的文件 / 目录
///   （`cached_network_image` 默认的 flutter_cache_manager 会把网络响应与图片写进
///   `<临时目录>/libCachedImageData/`；iOS 风格的 `libCachedImageData.db` 若出现在支持目录也一并统计）；
/// - 临时文件：临时目录中除图片缓存外的内容；
/// - 网络缓存：Android 上无独立可区分的网络缓存（已并入图片缓存），统计恒为 0；
/// - 下载文件：`<文档目录>/Downloads`（由 `DownloadManager` 管理，清理由页面走管理器删除）；
/// - 本地音乐：`<文档目录>/LocalMusic`（不存在时为 0）；
/// - 日志：`<支持目录>/logs`。
///
/// [clearAll] 只清图片缓存 + 临时文件 + 日志，绝不动下载文件与本地音乐。
class CacheInspector {
  CacheInspector({
    required this.supportDirectory,
    required this.documentsDirectory,
    required this.temporaryDirectory,
  });

  final Future<Directory> supportDirectory;
  final Future<Directory> documentsDirectory;
  final Future<Directory> temporaryDirectory;

  static const String imageCachePrefix = 'libCachedImage';
  static const String downloadsFolder = 'Downloads';
  static const String localMusicFolder = 'LocalMusic';
  static const String logsFolder = 'logs';

  /// 统计各类缓存大小；任何目录不存在 / 读取失败都按 0 处理，不抛异常。
  Future<CacheSizes> measure() async {
    final dirs = await _resolveDirectories();
    final imageInTemp = await _imageCacheBytes(dirs.temp);
    final imageInSupport = await _imageCacheBytes(dirs.support);
    final tempTotal = await _directorySize(dirs.temp);
    final tempBytes = math.max(0, tempTotal - imageInTemp);
    final bytes = <CacheCategory, int>{
      CacheCategory.images: imageInTemp + imageInSupport,
      CacheCategory.temp: tempBytes,
      // 见类注释：Android 上网络响应与图片都在 libCachedImage* 里，已计入图片缓存。
      CacheCategory.network: 0,
      CacheCategory.downloads: await _directorySize(
        _child(dirs.documents, downloadsFolder),
      ),
      CacheCategory.localMusic: await _directorySize(
        _child(dirs.documents, localMusicFolder),
      ),
      CacheCategory.logs: await _directorySize(
        _child(dirs.support, logsFolder),
      ),
    };
    return CacheSizes(bytes);
  }

  /// 只清理某一类。
  Future<void> clear(CacheCategory category) async {
    final dirs = await _resolveDirectories();
    switch (category) {
      case CacheCategory.images:
        for (final base in [dirs.temp, dirs.support]) {
          if (base == null) continue;
          for (final entity in await _imageCacheEntries(base)) {
            await _deleteEntity(entity);
          }
        }
      case CacheCategory.temp:
        await _clearContents(
          dirs.temp,
          keep: (name) => name.startsWith(imageCachePrefix),
        );
      case CacheCategory.network:
        // 没有独立于图片缓存的网络缓存可清（统计恒为 0）。
        break;
      case CacheCategory.downloads:
        await _clearContents(_child(dirs.documents, downloadsFolder));
      case CacheCategory.localMusic:
        await _clearContents(_child(dirs.documents, localMusicFolder));
      case CacheCategory.logs:
        await _clearContents(_child(dirs.support, logsFolder));
    }
  }

  /// 「清理全部」：图片缓存 + 临时文件 + 日志；保留下载文件与本地音乐。
  Future<void> clearAll() async {
    await clear(CacheCategory.images);
    await clear(CacheCategory.temp);
    await clear(CacheCategory.logs);
  }

  // MARK: - 内部工具

  Future<_CacheDirectories> _resolveDirectories() async {
    return _CacheDirectories(
      support: await _existingDirectory(supportDirectory),
      documents: await _existingDirectory(documentsDirectory),
      temp: await _existingDirectory(temporaryDirectory),
    );
  }

  Future<Directory?> _existingDirectory(Future<Directory> future) async {
    try {
      final directory = await future;
      return await directory.exists() ? directory : null;
    } catch (_) {
      return null;
    }
  }

  static Directory? _child(Directory? base, String name) {
    if (base == null) return null;
    return Directory('${base.path}${Platform.pathSeparator}$name');
  }

  Future<int> _directorySize(Directory? directory) async {
    if (directory == null) return 0;
    var total = 0;
    try {
      if (!await directory.exists()) return 0;
      await for (final entity in directory.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File) {
          try {
            total += await entity.length();
          } catch (_) {
            // 文件在统计过程中消失：忽略
          }
        }
      }
    } catch (_) {
      // 目录不可读：按 0 处理
    }
    return total;
  }

  Future<List<FileSystemEntity>> _imageCacheEntries(Directory? base) async {
    if (base == null) return const <FileSystemEntity>[];
    final result = <FileSystemEntity>[];
    try {
      if (!await base.exists()) return result;
      await for (final entity in base.list(followLinks: false)) {
        if (_basename(entity.path).startsWith(imageCachePrefix)) {
          result.add(entity);
        }
      }
    } catch (_) {
      // 忽略读取失败
    }
    return result;
  }

  Future<int> _imageCacheBytes(Directory? base) async {
    var total = 0;
    for (final entity in await _imageCacheEntries(base)) {
      total += await _entitySize(entity);
    }
    return total;
  }

  Future<int> _entitySize(FileSystemEntity entity) async {
    if (entity is File) {
      try {
        return await entity.length();
      } catch (_) {
        return 0;
      }
    }
    if (entity is Directory) return _directorySize(entity);
    return 0;
  }

  /// 删除 [directory] 下的直接子项（递归）；[keep] 返回 true 的项保留。
  Future<void> _clearContents(
    Directory? directory, {
    bool Function(String name)? keep,
  }) async {
    if (directory == null) return;
    try {
      if (!await directory.exists()) return;
      final entities = await directory.list(followLinks: false).toList();
      for (final entity in entities) {
        if (keep != null && keep(_basename(entity.path))) continue;
        await _deleteEntity(entity);
      }
    } catch (_) {
      // 忽略读取 / 删除失败
    }
  }

  Future<void> _deleteEntity(FileSystemEntity entity) async {
    try {
      await entity.delete(recursive: true);
    } catch (_) {
      // 忽略删除失败
    }
  }

  static String _basename(String path) {
    var normalized = path.replaceAll('\\', '/');
    if (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    final index = normalized.lastIndexOf('/');
    return index < 0 ? normalized : normalized.substring(index + 1);
  }
}

class _CacheDirectories {
  const _CacheDirectories({this.support, this.documents, this.temp});

  final Directory? support;
  final Directory? documents;
  final Directory? temp;
}

/// 页面使用的缓存服务（测试可 override 为假实现）。
final cacheInspectorProvider = Provider<CacheInspector>((ref) {
  return CacheInspector(
    supportDirectory: ref.watch(appSupportDirectoryProvider),
    documentsDirectory: ref.watch(appDocumentsDirectoryProvider),
    temporaryDirectory: ref.watch(temporaryDirectoryProvider),
  );
});

/// 缓存大小格式化（与下载页 `formatDownloadBytes` 同规则：1024 进制，0 显示 `0 KB`）。
String formatCacheBytes(int bytes) {
  if (bytes <= 0) return '0 KB';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  if (unit == 0) return '$bytes B';
  final text = value < 10 ? value.toStringAsFixed(1) : value.round().toString();
  return '$text ${units[unit]}';
}
