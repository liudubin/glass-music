import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader;
import 'package:path_provider/path_provider.dart';

/// 一个已导入的自定义字体文件（对应 iOS `FontManager.CustomFontRecord`）。
class CustomFontEntry {
  const CustomFontEntry({
    required this.fileName,
    required this.path,
    required this.displayName,
  });

  factory CustomFontEntry.fromPath(String path, {String? displayName}) {
    final fileName = CustomFontStore.baseName(path);
    return CustomFontEntry(
      fileName: fileName,
      path: path,
      displayName: displayName ?? CustomFontStore.displayNameForFile(fileName),
    );
  }

  final String fileName;
  final String path;
  final String displayName;

  /// FontLoader 注册时使用的家族名（由文件名稳定派生）。
  String get family => CustomFontStore.familyForFileName(fileName);
}

/// 自定义字体文件管理：复制到 app support `fonts/`，运行时通过 [FontLoader] 注册。
///
/// iOS 端把字体复制到 Documents/Fonts 并用 CoreText 动态注册；Android 没有系统级
/// 字体注册，这里用 Flutter 的运行时 [FontLoader] 按需注册，家族名由文件名派生，
/// 因此不需要解析字体内部的 PostScript 名。文件丢失 / 解析失败时回退系统字体。
class CustomFontStore {
  const CustomFontStore._();

  static const Set<String> supportedExtensions = {'ttf', 'otf', 'ttc'};

  /// 已成功注册到引擎的字体家族。
  static final Set<String> _loadedFamilies = {};

  static String baseName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final last = normalized.split('/').last;
    return last;
  }

  static String displayNameForFile(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot > 0 ? fileName.substring(0, dot) : fileName;
  }

  static String displayNameForPath(String path) =>
      displayNameForFile(baseName(path));

  static String extensionFor(String path) {
    final name = baseName(path);
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  /// 由完整文件名（含扩展名）稳定派生家族名（FNV-1a 32 位，跨运行一致）。
  ///
  /// 带上扩展名，避免 `Font.ttf` 与 `Font.otf` 两个不同文件撞到同一个家族名。
  static String familyForFileName(String fileName) {
    final trimmed = fileName.trim();
    // FontLoader 不接受空家族名；空文件名时给一个固定名字。
    if (trimmed.isEmpty) return 'GlassCustom_fallback';
    return 'GlassCustom_${_fnv1a(trimmed)}';
  }

  static String familyForPath(String path) => familyForFileName(baseName(path));

  static bool isLoadedFamily(String family) => _loadedFamilies.contains(family);

  static Future<Directory> _directory() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}${Platform.pathSeparator}fonts');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 扫描字体目录（等价于 iOS `FontManager.reinstallIfNeeded` 的目录扫描）。
  static Future<List<CustomFontEntry>> listFonts() async {
    try {
      final dir = await _directory();
      final entries = <CustomFontEntry>[];
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = baseName(entity.path);
        if (!supportedExtensions.contains(extensionFor(entity.path))) continue;
        entries.add(
          CustomFontEntry(
            fileName: name,
            path: entity.path,
            displayName: displayNameForFile(name),
          ),
        );
      }
      entries.sort(
        (a, b) =>
            a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      );
      return entries;
    } catch (_) {
      // 插件不可用 / 目录不可读：视为没有已导入字体，回退系统字体。
      return const [];
    }
  }

  /// 复制字体文件进 app support `fonts/`；返回新条目，失败返回 null。
  static Future<CustomFontEntry?> importFont({
    required String originalName,
    required Uint8List bytes,
  }) async {
    final ext = extensionFor(originalName);
    if (!supportedExtensions.contains(ext)) return null;
    try {
      final dir = await _directory();
      final base = _sanitizeDisplayName(
        displayNameForFile(baseName(originalName)),
      );
      var fileName = '$base.$ext';
      var index = 2;
      while (await File('${dir.path}${Platform.pathSeparator}$fileName')
          .exists()) {
        fileName = '$base ($index).$ext';
        index++;
      }
      final file = File('${dir.path}${Platform.pathSeparator}$fileName');
      await file.writeAsBytes(bytes, flush: true);
      return CustomFontEntry(
        fileName: fileName,
        path: file.path,
        displayName: displayNameForFile(fileName),
      );
    } catch (_) {
      return null;
    }
  }

  /// 通过 [FontLoader] 注册字体文件；已注册过直接返回 true。
  static Future<bool> load(CustomFontEntry entry) async {
    final family = entry.family;
    if (_loadedFamilies.contains(family)) return true;
    try {
      final file = File(entry.path);
      if (!await file.exists()) return false;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return false;
      final loader = FontLoader(family)
        ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
      _loadedFamilies.add(family);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> delete(CustomFontEntry entry) async {
    _loadedFamilies.remove(entry.family);
    try {
      final file = File(entry.path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 忽略删除失败（文件已不存在 / 无权限）。
    }
  }

  /// 删除全部导入字体（对应 iOS `FontManager.clear`）。
  static Future<void> clear() async {
    for (final entry in await listFonts()) {
      await delete(entry);
    }
    _loadedFamilies.clear();
  }

  /// 供测试 / 重新构建时重置已加载缓存。
  static void resetLoadedFontsForTesting() => _loadedFamilies.clear();

  static String _sanitizeDisplayName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    if (cleaned.isEmpty) return 'font';
    // 避免隐藏文件 / 路径穿越。
    return cleaned.replaceAll(RegExp(r'^\.+'), '_');
  }

  static String _fnv1a(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
