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
      fallback: fallback,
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
      fallback: fallback,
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
