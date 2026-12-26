import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';

/// iOS `SearchProvider.tint`：平台选择胶囊选中态的渐变色（网易云红 / QQ 绿 / 酷狗蓝）。
extension SongSourceBrandX on SongSource {
  List<Color> get brandTint => switch (this) {
    SongSource.netease => const [Color(0xFFED3829), Color(0xFFCC261F)],
    SongSource.qq => const [Color(0xFF26C78C), Color(0xFF0D946B)],
    SongSource.kugou => const [Color(0xFF1F94F2), Color(0xFF0552B8)],
    SongSource.plugin => const [Color(0xFFB87008), Color(0xFF8C5406)],
  };

  Color get brandColor => brandTint.first;

  String shortName(AppLocalizations l10n) => switch (this) {
    SongSource.netease => l10n.platformNetease,
    SongSource.qq => l10n.platformQQ,
    SongSource.kugou => l10n.platformKugou,
    SongSource.plugin => l10n.platformQQ,
  };

  /// iOS `SearchProvider.icon` 的 Material 近似图标（无品牌图时兜底）。
  IconData get symbol => switch (this) {
    SongSource.netease => Icons.cloud_rounded,
    SongSource.qq => Icons.play_arrow_rounded,
    SongSource.kugou => Icons.music_note_rounded,
    SongSource.plugin => Icons.extension_rounded,
  };
}

/// 平台品牌标识：网易云 / QQ 音乐 / 酷狗使用官方图标，插件与未知平台用图标兜底。
class BrandIcon extends StatelessWidget {
  const BrandIcon({
    super.key,
    required this.platform,
    this.size = 28,
    this.radius = 999,
  });

  final SongSource platform;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final String? asset = switch (platform) {
      SongSource.netease => 'assets/icons/brand_netease.png',
      SongSource.qq => 'assets/icons/brand_qq.png',
      SongSource.kugou => 'assets/icons/brand_kugou.png',
      SongSource.plugin => null,
    };
    final child = asset != null
        ? Image.asset(
            asset,
            width: size,
            height: size,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
          )
        : Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tokens.paneFillStrong,
              shape: BoxShape.circle,
            ),
            child: Icon(
              platform.symbol,
              size: size * 0.6,
              color: tokens.label,
              weight: 600,
            ),
          );
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: child);
  }
}

/// iOS `providerPicker`：等宽平台分段胶囊（4pt 内边距），选中项用平台主题色渐变 + 白字。
class GlassProviderPicker extends StatelessWidget {
  const GlassProviderPicker({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
  });

  final List<SongSource> items;
  final SongSource selected;
  final ValueChanged<SongSource> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(999),
      blurSigma: 16,
      shadows: [
        BoxShadow(
          color: tokens.shadow,
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: GlassPressable(
                scale: 0.97,
                onTap: () => onChanged(item),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: item == selected
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: item.brandTint,
                          )
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      BrandIcon(platform: item, size: 14),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          item.shortName(l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GlassFont.of(
                            context,
                            13,
                            GlassFontWeight.semibold,
                            color: item == selected
                                ? Colors.white
                                : tokens.secondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
