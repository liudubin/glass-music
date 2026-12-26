import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/settings_controller.dart';
import '../theme/glass_theme_colors.dart';

/// 图标位（与 iOS `GlassIconSlot` / `SettingsIconSlot` 对应）。
enum GlassStickerSlot {
  home('home'),
  search('search'),
  library('library'),
  profile('profile'),
  fav('fav'),
  history('history'),
  font('font'),
  settings('settings'),
  download('download'),
  playlist('playlist'),
  account('account'),
  platform('platform'),
  theme('theme'),
  wallpaper('wallpaper'),
  refresh('refresh'),
  tabOrder('tab_order'),
  audio('audio'),
  play('play'),
  equalizer('equalizer'),
  backup('backup'),
  changelog('changelog'),
  update('update'),
  feedback('feedback'),
  donate('donate'),
  diagnostics('diagnostics'),
  cache('cache'),
  disclaimer('disclaimer'),
  runtime('runtime');

  const GlassStickerSlot(this.assetName);

  final String assetName;
}

/// 底栏贴纸图标（iOS `TabIcon_ktClay_*`，28 / 30pt）。
enum GlassTabSticker {
  home('tab_kt_clay_home'),
  search('tab_kt_clay_search'),
  library('tab_kt_clay_library'),
  profile('tab_kt_clay_profile');

  const GlassTabSticker(this.asset);

  final String asset;
}

/// 「我的」页主题按钮图标（iOS `ThemeModeIcon`：ktClay 用月亮贴纸，系统符号用 SF Symbol）。
const String kGlassThemeStickerAsset = 'assets/icons/theme_kt_clay.png';

/// 圣诞图标风格（iOS `GlassIconSlot.christmasSymbol`）在 Android 上的 Material 对应图标。
///
/// iOS 的 `AppIconStyle.christmas` 直接用 SF Symbols 的节日符号，Assets.xcassets 里
/// **没有** Christmas 的贴纸 PNG；因此这里按 iOS 的图标位语义做同名映射，颜色沿用强调色。
const Map<String, IconData> _kChristmasIcons = {
  // 底部 Tab + 「我的」页 / 设置里的功能图标（GlassIconSlot）
  'home': Icons.home_rounded,
  'search': Icons.search_rounded,
  'library': Icons.library_books_rounded,
  'profile': Icons.account_circle_rounded,
  'fav': Icons.favorite_rounded,
  'history': Icons.history_rounded,
  'font': Icons.text_format_rounded,
  'settings': Icons.settings_rounded,
  'download': Icons.arrow_circle_down_rounded,
  'playlist': Icons.queue_music_rounded,
  // 设置页 18 个图标位（SettingsIconSlot）
  'account': Icons.account_circle_rounded,
  'platform': Icons.checklist_rounded,
  'theme': Icons.palette_rounded,
  'wallpaper': Icons.auto_awesome_rounded,
  'refresh': Icons.speed_rounded,
  'tab_order': Icons.swap_vert_rounded,
  'audio': Icons.graphic_eq_rounded,
  'play': Icons.play_circle_fill_rounded,
  'equalizer': Icons.tune_rounded,
  'backup': Icons.storage_rounded,
  'changelog': Icons.history_rounded,
  'update': Icons.check_circle_rounded,
  'feedback': Icons.chat_bubble_rounded,
  'donate': Icons.volunteer_activism_rounded,
  'diagnostics': Icons.monitor_heart_rounded,
  'cache': Icons.archive_rounded,
  'disclaimer': Icons.warning_amber_rounded,
  'runtime': Icons.phone_android_rounded,
};

/// 圣诞风格下某个图标位的 Material 图标；没有对应位返回 null（调用方用 fallback）。
IconData? glassChristmasIconFor(String assetName) {
  // 底栏贴纸资源名形如 `tab_kt_clay_home`。
  final key = assetName.startsWith('tab_')
      ? assetName.substring(assetName.lastIndexOf('_') + 1)
      : assetName;
  return _kChristmasIcons[key];
}

/// 按当前图标风格（`glass.iconStyle`，默认 KT猫·黏土）显示贴纸图标；
/// 「系统符号」风格或资源缺失时回退到 Material 图标。
class GlassSticker extends ConsumerWidget {
  const GlassSticker({
    super.key,
    required this.slot,
    this.size = 28,
    required this.fallback,
    this.fallbackColor,
    this.fallbackSize,
  });

  final GlassStickerSlot slot;
  final double size;
  final IconData fallback;
  final Color? fallbackColor;
  final double? fallbackSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(
      settingsProvider.select((state) => state.iconStyle),
    );
    return _StickerImage(
      asset: style.assetFor(slot.assetName),
      size: size,
      fallback: style == GlassIconStyle.christmas
          ? (glassChristmasIconFor(slot.assetName) ?? fallback)
          : fallback,
      fallbackColor: fallbackColor,
      fallbackSize: fallbackSize,
    );
  }
}

class GlassTabIcon extends ConsumerWidget {
  const GlassTabIcon({
    super.key,
    required this.sticker,
    required this.size,
    required this.fallback,
  });

  final GlassTabSticker sticker;
  final double size;
  final IconData fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(
      settingsProvider.select((state) => state.iconStyle),
    );
    return _StickerImage(
      asset: style.assetFor(sticker.asset),
      size: size,
      fallback: style == GlassIconStyle.christmas
          ? (glassChristmasIconFor(sticker.asset) ?? fallback)
          : fallback,
      fallbackColor: context.glass.accent,
      fallbackSize: size * 0.7,
    );
  }
}

class _StickerImage extends StatelessWidget {
  const _StickerImage({
    required this.asset,
    required this.size,
    required this.fallback,
    this.fallbackColor,
    this.fallbackSize,
  });

  final String? asset;
  final double size;
  final IconData fallback;
  final Color? fallbackColor;
  final double? fallbackSize;

  @override
  Widget build(BuildContext context) {
    final color = fallbackColor ?? context.glass.accent;
    final symbol = Icon(
      fallback,
      size: fallbackSize ?? size * 0.64,
      color: color,
      weight: 600,
    );
    final path = asset;
    if (path == null) return SizedBox(width: size, height: size, child: symbol);
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        path,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => symbol,
      ),
    );
  }
}
