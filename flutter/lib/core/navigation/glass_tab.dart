import 'package:material_ui/material_ui.dart';

import '../../core/widgets/glass_sticker.dart';
import '../../l10n/gen/app_localizations.dart';

/// 与 iOS 一致的四标签顺序（标签栏排序在后续阶段实现）。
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
}
