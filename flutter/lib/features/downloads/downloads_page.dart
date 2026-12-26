import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/download/download_manager.dart';
import '../../services/playback/playback_providers.dart';
import '../common/song_tile.dart';

/// 文件大小格式化（近似 iOS `ByteCountFormatter` `.file` 样式：十进制 KB / MB / GB）。
String formatDownloadBytes(int bytes) {
  if (bytes <= 0) return '0 KB';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  if (unit == 0) return '$bytes B';
  final text = value < 10 ? value.toStringAsFixed(1) : value.round().toString();
  return '$text ${units[unit]}';
}

/// 音质选项顺序（iOS `DownloadQuality.allCases`）。
const List<AudioQuality> kDownloadQualities = AudioQuality.values;

/// 下载管理页（iOS 没有独立列表页，按 Android 习惯设计）：
/// 头部卡（已下载数量 / 总大小 / 下载音质）+「下载中」「已下载」两组列表。
///
/// 进行中：暂停 / 取消；暂停或失败：继续 / 重试 / 取消；已完成：点击播放（播放器自动优先本地文件）、删除需确认。
class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final l10n = AppLocalizations.of(context);
        final state = ref.watch(downloadManagerProvider);
        final pending = state.items
            .where((item) => item.status != DownloadStatus.done)
            .toList(growable: false);
        final done = state.completed;
        var totalBytes = 0;
        for (final item in done) {
          totalBytes += item.size;
        }
        return GlassPageScaffold(
          title: l10n.downloadManager,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              _HeaderCard(
                doneCount: done.length,
                totalBytes: totalBytes,
                quality: state.downloadQuality,
                onPickQuality: () async {
                  final quality = await _pickQuality(
                    context,
                    current: state.downloadQuality,
                    defaultQuality: state.downloadQuality,
                  );
                  if (quality == null || quality == state.downloadQuality) {
                    return;
                  }
                  await ref
                      .read(downloadManagerProvider.notifier)
                      .setDownloadQuality(quality);
                },
              ),
              const SizedBox(height: 22),
              if (pending.isEmpty && done.isEmpty)
                GlassEmptyState(
                  icon: Icons.download_done_rounded,
                  text: l10n.downloadsEmpty,
                ),
              if (pending.isNotEmpty) ...[
                _SectionTitle(title: l10n.downloading),
                const SizedBox(height: 10),
                _GroupCard(items: pending),
                if (done.isNotEmpty) const SizedBox(height: 22),
              ],
              if (done.isNotEmpty) ...[
                _SectionTitle(title: l10n.localFile),
                const SizedBox(height: 10),
                _GroupCard(items: done),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// 下载音质选择弹层（返回所选音质；取消返回 null）。
Future<AudioQuality?> _pickQuality(
  BuildContext context, {
  required AudioQuality current,
  required AudioQuality defaultQuality,
}) {
  final l10n = AppLocalizations.of(context);
  return showGlassSheet<AudioQuality>(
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
                l10n.downloadQuality,
                style: GlassFont.of(sheetContext, 19, GlassFontWeight.bold),
              ),
            ),
            for (final quality in kDownloadQualities)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DownloadQualityOption(
                  quality: quality,
                  selected: quality == current,
                  isDefault: quality == defaultQuality,
                  onTap: () => Navigator.of(sheetContext).pop(quality),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// 音质选项行（下载弹层 / 下载管理页共用）：音质名 15pt + 「默认」小标签 + 选中对勾。
class DownloadQualityOption extends StatelessWidget {
  const DownloadQualityOption({
    super.key,
    required this.quality,
    required this.selected,
    required this.onTap,
    this.isDefault = false,
  });

  final AudioQuality quality;
  final bool selected;
  final bool isDefault;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.985,
      onTap: onTap,
      child: GlassPane(
        borderRadius: BorderRadius.circular(16),
        blurSigma: 14,
        shadows: const [],
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Text(
              l10n.qualityName(quality),
              style: GlassFont.of(
                context,
                15,
                selected ? GlassFontWeight.semibold : GlassFontWeight.medium,
                color: selected ? tokens.accent : tokens.label,
                letterSpacing: -0.2,
              ),
            ),
            if (isDefault) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: tokens.chipFill,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  l10n.flatPreset,
                  style: GlassFont.of(
                    context,
                    9,
                    GlassFontWeight.semibold,
                    color: tokens.secondary,
                    letterSpacing: 0,
                    height: 1.2,
                  ),
                ),
              ),
            ],
            const Spacer(),
            if (selected)
              Icon(
                Icons.check_rounded,
                size: 18,
                weight: 700,
                color: tokens.accent,
              ),
          ],
        ),
      ),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.doneCount,
    required this.totalBytes,
    required this.quality,
    required this.onPickQuality,
  });

  final int doneCount;
  final int totalBytes;
  final AudioQuality quality;
  final VoidCallback onPickQuality;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.downloadedCount(doneCount),
                  style: GlassFont.of(context, 15, GlassFontWeight.semibold),
                ),
                const SizedBox(height: 3),
                Text(
                  formatDownloadBytes(totalBytes),
                  style: GlassFont.of(
                    context,
                    12,
                    GlassFontWeight.regular,
                    color: tokens.secondary,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
          GlassPressable(
            scale: 0.97,
            onTap: onPickQuality,
            child: GlassPane(
              borderRadius: BorderRadius.circular(999),
              fill: tokens.chipFill,
              stroke: Colors.transparent,
              shadows: const [],
              padding: const EdgeInsets.fromLTRB(11, 7, 9, 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.downloadQuality,
                    style: GlassFont.of(
                      context,
                      11,
                      GlassFontWeight.regular,
                      color: tokens.secondary,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    l10n.qualityName(quality),
                    style: GlassFont.of(
                      context,
                      13,
                      GlassFontWeight.semibold,
                      color: tokens.accent,
                      letterSpacing: 0,
                    ),
                  ),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 14,
                    weight: 700,
                    color: tokens.accent,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(title, style: GlassFont.of(context, 21, GlassFontWeight.bold));
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.items});

  final List<DownloadItem> items;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(22),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(left: 14),
                child: Container(
                  height: 0.7,
                  color: tokens.secondary.withValues(alpha: 0.12),
                ),
              ),
            DownloadRow(item: items[i]),
          ],
        ],
      ),
    );
  }
}

/// 下载行：封面 46 + 标题 / 歌手 / 状态（进行中带进度条）+ 右侧操作按钮。
class DownloadRow extends ConsumerWidget {
  const DownloadRow({super.key, required this.item});

  final DownloadItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final playback = ref.watch(playerStateProvider).asData?.value;
    final isCurrent =
        playback?.currentSong?.identityKey == item.song.identityKey;
    final manager = ref.read(downloadManagerProvider.notifier);
    final done = item.status == DownloadStatus.done;
    final showProgress =
        item.status == DownloadStatus.downloading ||
        item.status == DownloadStatus.queued;

    final Widget actions;
    switch (item.status) {
      case DownloadStatus.queued:
      case DownloadStatus.downloading:
        actions = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlassIconButton(
              tooltip: l10n.pauseDownload,
              icon: Icons.pause_rounded,
              size: 34,
              iconSize: 20,
              onPressed: () => manager.pause(item.id),
            ),
            GlassIconButton(
              tooltip: l10n.cancel,
              icon: Icons.close_rounded,
              size: 34,
              iconSize: 18,
              foreground: tokens.secondary,
              onPressed: () => manager.cancel(item.id),
            ),
          ],
        );
      case DownloadStatus.paused:
        actions = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlassIconButton(
              tooltip: l10n.resumeDownload,
              icon: Icons.play_arrow_rounded,
              size: 34,
              iconSize: 22,
              onPressed: () => manager.resume(item.id),
            ),
            GlassIconButton(
              tooltip: l10n.cancel,
              icon: Icons.close_rounded,
              size: 34,
              iconSize: 18,
              foreground: tokens.secondary,
              onPressed: () => manager.cancel(item.id),
            ),
          ],
        );
      case DownloadStatus.failed:
        actions = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlassIconButton(
              tooltip: l10n.retry,
              icon: Icons.refresh_rounded,
              size: 34,
              iconSize: 19,
              onPressed: () => manager.retry(item.id),
            ),
            GlassIconButton(
              tooltip: l10n.cancel,
              icon: Icons.close_rounded,
              size: 34,
              iconSize: 18,
              foreground: tokens.secondary,
              onPressed: () => manager.cancel(item.id),
            ),
          ],
        );
      case DownloadStatus.done:
        actions = GlassIconButton(
          tooltip: l10n.deleteDownload,
          icon: Icons.delete_outline_rounded,
          size: 34,
          iconSize: 19,
          foreground: tokens.secondary,
          onPressed: () => _confirmDelete(context, ref),
        );
    }

    return GlassPressable(
      scale: 0.985,
      onTap: done ? () => _play(ref) : null,
      onLongPress: done ? () => _confirmDelete(context, ref) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            GlassCover(url: item.song.coverUrl, size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.song.name.isEmpty ? '—' : item.song.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GlassFont.of(
                            context,
                            15,
                            isCurrent
                                ? GlassFontWeight.semibold
                                : GlassFontWeight.regular,
                            color: isCurrent ? tokens.accent : tokens.label,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      if (done) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.offline_pin_outlined,
                          size: 14,
                          weight: 600,
                          color: tokens.accent,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _statusText(l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      12,
                      GlassFontWeight.regular,
                      color: item.status == DownloadStatus.failed
                          ? tokens.danger
                          : tokens.secondary,
                      letterSpacing: 0,
                    ),
                  ),
                  if (showProgress) ...[
                    const SizedBox(height: 6),
                    _ProgressBar(fraction: item.fraction),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 4),
            actions,
          ],
        ),
      ),
    );
  }

  String _statusText(AppLocalizations l10n) {
    switch (item.status) {
      case DownloadStatus.queued:
        return l10n.downloadQueued;
      case DownloadStatus.downloading:
        final fraction = item.fraction;
        final buffer = StringBuffer(l10n.downloading);
        if (item.total > 0) {
          buffer.write(
            ' · ${formatDownloadBytes(item.received)} / ${formatDownloadBytes(item.total)}',
          );
        } else if (item.received > 0) {
          buffer.write(' · ${formatDownloadBytes(item.received)}');
        }
        if (fraction != null) buffer.write(' · ${(fraction * 100).round()}%');
        return buffer.toString();
      case DownloadStatus.paused:
        return item.received > 0
            ? '${l10n.downloadPaused} · ${formatDownloadBytes(item.received)}'
            : l10n.downloadPaused;
      case DownloadStatus.failed:
        final error = item.error;
        return error == null || error.isEmpty
            ? l10n.downloadFailed
            : '${l10n.downloadFailed} · $error';
      case DownloadStatus.done:
        final shown = item.actualQuality?.glassQuality ?? item.quality;
        return '${formatDownloadBytes(item.size)} · ${l10n.qualityName(shown)}';
    }
  }

  Future<void> _play(WidgetRef ref) async {
    await ref.read(audioHandlerProvider).playQueue([item.song]);
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showGlassConfirm(
      context,
      title: l10n.deleteDownload,
      message: item.song.name,
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    await ref.read(downloadManagerProvider.notifier).delete(item.id);
  }
}

/// 3pt 胶囊进度条；服务器未给总长时显示半透明定宽条。
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.fraction});

  final double? fraction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final value = fraction;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 3,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: tokens.label.withValues(alpha: 0.08)),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value ?? 0.35,
              child: ColoredBox(
                color: tokens.accent.withValues(
                  alpha: value == null ? 0.55 : 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
