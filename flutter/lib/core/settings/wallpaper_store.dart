import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// 壁纸文件存储：复制到 app support `wallpapers/`（对应 iOS Documents/GlassWallpapers）。
///
/// Android 端直接保存原图字节（不做 iOS 的 1600px JPEG 归一化），
/// 显示时由 `BoxFit.cover` + 模糊 / 压暗遮罩适配任意比例。
class WallpaperStore {
  const WallpaperStore._();

  static const Set<String> _supportedExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'bmp',
    'heic',
    'heif',
  };

  static Future<Directory> _directory() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}${Platform.pathSeparator}wallpapers');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static String _extensionFor(String? name) {
    final base = (name ?? '').replaceAll('\\', '/').split('/').last;
    final dot = base.lastIndexOf('.');
    if (dot < 0) return '';
    return base.substring(dot + 1).toLowerCase();
  }

  /// 保存一张新壁纸，返回文件绝对路径；失败返回 null。
  static Future<String?> save(
    Uint8List bytes, {
    String? sourceName,
    String? extension,
  }) async {
    if (bytes.isEmpty) return null;
    var ext = (extension ?? _extensionFor(sourceName)).toLowerCase();
    if (!_supportedExtensions.contains(ext)) ext = 'jpg';
    try {
      final dir = await _directory();
      final target = File(
        '${dir.path}${Platform.pathSeparator}'
        'wallpaper-${DateTime.now().microsecondsSinceEpoch}.$ext',
      );
      await target.writeAsBytes(bytes, flush: true);
      return target.path;
    } catch (_) {
      return null;
    }
  }

  static Future<void> delete(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 忽略删除失败。
    }
  }
}
