import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import 'brand_icon.dart';

const kGlassPlatforms = [SongSource.netease, SongSource.qq, SongSource.kugou];

/// 平台切换面板（iOS `platformSwitcherPanel`：26pt 圆形 Logo + 14pt 半粗名称 + 强调色对勾）。
/// Android 上以底部弹层呈现。
Future<SongSource?> showPlatformPickerSheet(
  BuildContext context, {
  required SongSource current,
  String? title,
}) {
  final l10n = AppLocalizations.of(context);
  return showGlassSheet<SongSource>(
    context,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Text(
                title ?? l10n.choosePlatform,
                style: GlassFont.of(sheetContext, 19, GlassFontWeight.bold),
              ),
            ),
            for (final platform in kGlassPlatforms)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassPressable(
                  scale: 0.985,
                  onTap: () => Navigator.of(sheetContext).pop(platform),
                  child: GlassPane(
                    borderRadius: BorderRadius.circular(16),
                    blurSigma: 14,
                    shadows: const [],
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        BrandIcon(platform: platform, size: 26),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            platform.shortName(l10n),
                            style: GlassFont.of(
                              sheetContext,
                              14,
                              GlassFontWeight.semibold,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                        if (platform == current)
                          Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: sheetContext.glass.accent,
                            weight: 700,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
