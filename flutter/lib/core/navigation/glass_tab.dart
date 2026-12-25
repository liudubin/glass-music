import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_localizations.dart';

/// 与 iOS 一致的四标签顺序（标签栏排序在后续阶段实现）。
enum GlassTab { discover, search, library, profile }

extension GlassTabX on GlassTab {
  String get path => switch (this) {
    GlassTab.discover => '/discover',
    GlassTab.search => '/search',
    GlassTab.library => '/library',
    GlassTab.profile => '/profile',
  };

  IconData get icon => switch (this) {
    GlassTab.discover => Icons.home_outlined,
    GlassTab.search => Icons.search,
    GlassTab.library => Icons.library_music_outlined,
    GlassTab.profile => Icons.person_outline,
  };

  IconData get selectedIcon => switch (this) {
    GlassTab.discover => Icons.home,
    GlassTab.search => Icons.search,
    GlassTab.library => Icons.library_music,
    GlassTab.profile => Icons.person,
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
