import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../data/models/models.dart';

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
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
          )
        : Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tokens.chipFill,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.extension_rounded,
              size: size * 0.55,
              color: tokens.inkSecondary,
            ),
          );
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: child);
  }
}

extension SongSourceBrandX on SongSource {
  Color brandColor(BuildContext context) => switch (this) {
    SongSource.netease => const Color(0xFFE23B32),
    SongSource.qq => const Color(0xFF2CBF62),
    SongSource.kugou => const Color(0xFF2F80ED),
    SongSource.plugin => Theme.of(context).colorScheme.primary,
  };
}
