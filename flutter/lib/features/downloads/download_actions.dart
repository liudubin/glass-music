import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/download/download_manager.dart';
import 'downloads_page.dart';

/// 选择音质并开始下载（iOS `PlayerView.downloadCurrent` 的 Android 版）：
/// 玻璃弹层列出全部音质（默认音质带「默认」标签并预选），点击「下载」后
/// 所选音质同时保存为默认下载音质，再交给 [DownloadManager.download]；
/// 同曲已在下载 / 已完成时提示 [AppLocalizations.alreadyDownloading]。
Future<void> showDownloadQualityPicker(
  BuildContext context,
  WidgetRef ref,
  Song song,
) async {
  final l10n = AppLocalizations.of(context);
  final defaultQuality = ref.read(downloadManagerProvider).downloadQuality;
  var selected = defaultQuality;
  final quality = await showGlassSheet<AudioQuality>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setState) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 2),
                child: Text(
                  l10n.downloadSong,
                  style: GlassFont.of(sheetContext, 19, GlassFontWeight.bold),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: Text(
                  [
                    song.name,
                    if (song.artists.isNotEmpty) song.artists,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GlassFont.of(
                    sheetContext,
                    13,
                    GlassFontWeight.regular,
                    color: sheetContext.glass.secondary,
                    letterSpacing: 0,
                  ),
                ),
              ),
              for (final option in kDownloadQualities)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DownloadQualityOption(
                    quality: option,
                    selected: option == selected,
                    isDefault: option == defaultQuality,
                    onTap: () => setState(() => selected = option),
                  ),
                ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: GlassButton(
                  title: l10n.download,
                  icon: Icons.download_rounded,
                  prominent: true,
                  onPressed: () => Navigator.of(sheetContext).pop(selected),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (quality == null || !context.mounted) return;

  final state = ref.read(downloadManagerProvider);
  final existing = state.bySong(song);
  final alreadyQueued =
      existing != null &&
      (existing.isActive || existing.status == DownloadStatus.done);
  final manager = ref.read(downloadManagerProvider.notifier);
  // 与 iOS 一致：本次选择的音质同时作为之后的默认下载音质
  if (quality != defaultQuality) await manager.setDownloadQuality(quality);
  if (!alreadyQueued) await manager.download(song, quality: quality);
  if (!context.mounted) return;
  showGlassToast(
    context,
    alreadyQueued ? l10n.alreadyDownloading : l10n.downloadStarted,
  );
}
