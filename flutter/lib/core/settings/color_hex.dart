/// iOS `UIColor(hex:)` / `hexString` 的等价实现。
///
/// 自定义强调色（`glass.accent.custom`）与自定义背景色（`glass.background.custom`）
/// 在 iOS 上以 `RRGGBB` 字符串持久化；8 位值按 iOS 习惯是 `AARRGGBB`，这里只保留 RGB。
/// 解析失败返回 null，调用方回退到默认值。
int? parseGlassHexColor(String? raw) {
  if (raw == null) return null;
  var value = raw.trim();
  if (value.startsWith('#')) value = value.substring(1);
  if (value.length != 6 && value.length != 8) return null;
  final parsed = int.tryParse(value, radix: 16);
  if (parsed == null) return null;
  return parsed & 0xFFFFFF;
}

/// 解析 prefs 中可能存在的字符串或整数（兼容旧数据），返回 `0xRRGGBB`。
int? parseGlassHexPref(Object? raw) {
  if (raw is String) return parseGlassHexColor(raw);
  if (raw is int) return raw & 0xFFFFFF;
  return null;
}

/// 输出 iOS 同款 `RRGGBB` 大写字符串（不带 `#`）。
String formatGlassHexColor(int rgb) =>
    (rgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

/// 把 `0xRRGGBB` 转成不透明 [Color] 值（0xFFRRGGBB）。
int opaqueColorValue(int rgb) => 0xFF000000 | (rgb & 0xFFFFFF);
