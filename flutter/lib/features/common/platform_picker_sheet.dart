import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import 'brand_icon.dart';

const kGlassPlatforms = [SongSource.netease, SongSource.qq, SongSource.kugou];

/// 与 iOS 端一致：从顶部平台按钮 / 音乐库标题旁的 chevron 弹出平台选择。
Future<SongSource?> showPlatformPickerSheet(
  BuildContext context, {
  required SongSource current,
}) {
  final l10n = AppLocalizations.of(context);
  return showModalBottomSheet<SongSource>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
              child: Text(
                l10n.choosePlatform,
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (final platform in kGlassPlatforms)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.of(sheetContext).pop(platform),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          BrandIcon(platform: platform, size: 28),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              l10n.platformName(platform),
                              style: Theme.of(sheetContext).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (platform == current)
                            Icon(
                              Icons.check_rounded,
                              size: 19,
                              color: Theme.of(sheetContext).colorScheme.primary,
                            ),
                        ],
                      ),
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
