import 'package:material_ui/material_ui.dart';

import '../../core/widgets/glass_sticker.dart';
import '../../l10n/gen/app_localizations.dart';

/// 与 iOS `RootTab` 一致的四标签；顺序由设置 `tabOrder` 决定，但分支索引始终是
/// 枚举的声明顺序（discover=0, search=1, library=2, profile=3），与路由分支一一对应。
enum GlassTab {
  discover(
    GlassTabSticker.home,
    GlassStickerSlot.home,
    Icons.home_rounded,
    Icons.home_outlined,
  ),
  search(
    GlassTabSticker.search,
    GlassStickerSlot.search,
    Icons.search_rounded,
    Icons.search_rounded,
  ),
  library(
    GlassTabSticker.library,
    GlassStickerSlot.library,
    Icons.queue_music_rounded,
    Icons.library_music_outlined,
  ),
  profile(
    GlassTabSticker.profile,
    GlassStickerSlot.profile,
    Icons.person_rounded,
    Icons.person_outline_rounded,
  );

  const GlassTab(this.sticker, this.slot, this.icon, this.outlinedIcon);

  /// iOS `TabIcon_ktClay_*` 贴纸资源。
  final GlassTabSticker sticker;

  /// 「我的」页 / 设置里复用的图标位。
  final GlassStickerSlot slot;

  /// 「系统符号」风格下的 Material 兜底图标。
  final IconData icon;
  final IconData outlinedIcon;

  String get path => switch (this) {
    GlassTab.discover => '/discover',
    GlassTab.search => '/search',
    GlassTab.library => '/library',
    GlassTab.profile => '/profile',
  };

  /// iOS `RootTab.title`。
  String get title => switch (this) {
    GlassTab.discover => '主页',
    GlassTab.search => '搜索',
    GlassTab.library => '音乐库',
    GlassTab.profile => '我的',
  };

  String label(AppLocalizations l10n) => switch (this) {
    GlassTab.discover => l10n.tabDiscover,
    GlassTab.search => l10n.tabSearch,
    GlassTab.library => l10n.tabLibrary,
    GlassTab.profile => l10n.tabProfile,
  };

  String placeholder(AppLocalizations l10n) => switch (this) {
    GlassTab.discover => l10n.tabDiscoverPlaceholder,
    GlassTab.search => l10n.searchPlaceholder,
    GlassTab.library => l10n.libraryPlaceholder,
    GlassTab.profile => l10n.profilePlaceholder,
  };

  // ---- 标签排序映射（iOS `TabOrderStore`）------------------------------------

  /// 默认顺序（规范枚举名）。
  static const List<String> defaultOrderNames = [
    'discover',
    'search',
    'library',
    'profile',
  ];

  static const List<GlassTab> defaultOrder = [
    GlassTab.discover,
    GlassTab.search,
    GlassTab.library,
    GlassTab.profile,
  ];

  /// 解析单个名字：接受规范枚举名（`discover`）或 iOS 存储的中文标题（`主页`）。
  static GlassTab? fromToken(String? token) {
    final raw = token?.trim();
    if (raw == null || raw.isEmpty) return null;
    for (final tab in GlassTab.values) {
      if (tab.name == raw) return tab;
      if (tab.title == raw) return tab;
    }
    return null;
  }

  /// 解析 iOS `glass.tabOrder.raw` 的逗号分隔串；剔除未知 / 重复项并按默认顺序补全。
  static List<GlassTab> parseOrder(String? raw) {
    final result = <GlassTab>[];
    if (raw != null) {
      for (final part in raw.split(',')) {
        final tab = fromToken(part);
        if (tab != null && !result.contains(tab)) result.add(tab);
      }
    }
    for (final tab in GlassTab.values) {
      if (!result.contains(tab)) result.add(tab);
    }
    return result;
  }

  /// 任意名称列表 → 规范化枚举名列表（未知 / 缺失自动回退默认）。
  static List<String> normalizeOrder(Iterable<String> raw) =>
      parseOrder(raw.join(',')).map((tab) => tab.name).toList(growable: false);

  /// 任意名称列表 → 标签顺序（用于标签栏渲染）。
  static List<GlassTab> orderedFrom(Iterable<String> names) =>
      parseOrder(names.join(','));

  /// 编码为 iOS 同款存储值（`主页,搜索,音乐库,我的`）。
  static String encodeOrder(Iterable<GlassTab> order) =>
      order.map((tab) => tab.title).join(',');
}
