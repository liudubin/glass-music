import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// 用户自定义头像文件存储：app support 根目录 `avatar.<ext>`。
///
/// 对应 iOS `ProfileAvatarStore`（Documents/ProfileAvatar/avatar.png）；
/// Android 端按需求保存为 `avatar.<ext>`，展示优先级：自定义头像 > 账号头像 > 占位。
/// 路径本身沿用设置状态里的 `glass.avatarPath`。
class ProfileAvatarStore {
  const ProfileAvatarStore._();

  static const String _prefix = 'avatar.';

  static Future<Directory> _directory() => getApplicationSupportDirectory();

  static String _extensionFor(String? name) {
    final base = (name ?? '').replaceAll('\\', '/').split('/').last;
    final dot = base.lastIndexOf('.');
    if (dot < 0 || dot == base.length - 1) return '';
    final ext = base.substring(dot + 1).toLowerCase();
    return RegExp(r'^[a-z0-9]{1,5}$').hasMatch(ext) ? ext : '';
  }

  /// 保存头像，返回文件绝对路径；失败返回 null。
  static Future<String?> save(
    Uint8List bytes, {
    String? extension,
    String? sourceName,
  }) async {
    if (bytes.isEmpty) return null;
    var ext = (extension ?? _extensionFor(sourceName)).toLowerCase();
    if (ext.isEmpty) ext = 'png';
    try {
      final dir = await _directory();
      await _removeExisting(dir);
      final file = File('${dir.path}${Platform.pathSeparator}$_prefix$ext');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// 删除所有 `avatar.<ext>` 文件。
  static Future<void> clear() async {
    try {
      final dir = await _directory();
      await _removeExisting(dir);
    } catch (_) {
      // 插件不可用 / 目录不可读：忽略。
    }
  }

  /// 当前已保存的头像路径（优先 prefs 中的路径，否则扫描 `avatar.*`）。
  static Future<String?> existingPath({String? preferredPath}) async {
    if (preferredPath != null && preferredPath.isNotEmpty) {
      if (await File(preferredPath).exists()) return preferredPath;
    }
    try {
      final dir = await _directory();
      await for (final entity in dir.list()) {
        if (entity is File) {
          final name = entity.path.replaceAll('\\', '/').split('/').last;
          if (name.startsWith(_prefix)) return entity.path;
        }
      }
    } catch (_) {
      // ignore
    }
    return null;
  }

  static Future<void> _removeExisting(Directory dir) async {
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final name = entity.path.replaceAll('\\', '/').split('/').last;
      if (!name.startsWith(_prefix)) continue;
      try {
        await entity.delete();
      } catch (_) {
        // 忽略单个文件删除失败。
      }
    }
  }
}
