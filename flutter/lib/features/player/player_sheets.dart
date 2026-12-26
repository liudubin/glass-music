import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import '../../services/playback/playback_service.dart';
import '../comments/comments_sheet.dart';
import '../common/song_tile.dart';
import '../downloads/download_actions.dart';
import '../equalizer/equalizer_page.dart';
import 'player_lyrics.dart';
import 'player_prefs.dart';
import 'player_settings_panel.dart';

/// 倍速显示文案（1.0 → `1x`）。
String formatPlayerRate(double value) {
  var text = value.toStringAsFixed(2);
  while (text.endsWith('0')) {
    text = text.substring(0, text.length - 1);
  }
  if (text.endsWith('.')) text = text.substring(0, text.length - 1);
  return '${text}x';
}

const List<double> playerRateOptions = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

/// 打开「播放器设置」半屏面板（iOS `PlayerSettingsSheet`）。
Future<void> openPlayerSettingsSheet(BuildContext context) {
  return showGlassSheet<void>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.92,
      child: const PlayerSettingsPanel(),
    ),
  );
}

/// 「更多操作」底部面板（iOS `playerMoreActionsPanel`）：倍速 + 评论 / 下载 / 歌词 / 队列 /
/// 定时关闭 / 加入歌单 / 均衡器 / 播放器设置。关闭后由本函数分发对应弹层。
Future<void> showPlayerMoreActions(
  BuildContext context,
  WidgetRef ref, {
  required PlaybackSnapshot playback,
  required CoverPalette palette,
}) async {
  final song = playback.currentSong;
  if (song == null) return;
  final action = await showGlassSheet<String>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => SingleChildScrollView(
      child: PlayerMoreActionsPanel(playback: playback, palette: palette),
    ),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'rate':
      await showPlayerSpeedSheet(context, playback.speed);
    case 'sleep':
      await showPlayerSleepSheet(context, playback);
    case 'playlist':
      await showAddToPlaylistSheet(context, ref, song);
    case 'comments':
      await showCommentsSheet(context, song);
    case 'download':
      await showDownloadQualityPicker(context, ref, song);
    case 'lyrics':
      await showPlayerLyricsSheet(context, song: song, palette: palette);
    case 'queue':
      await showPlayerQueueSheet(context);
    case 'equalizer':
      await showEqualizerPage(context, ref);
    case 'settings':
      await openPlayerSettingsSheet(context);
  }
}

/// 完整歌词弹层（半屏）：歌词背景 / 标题 / 样式化歌词。所有播放器皮肤共用。
Future<void> showPlayerLyricsSheet(
  BuildContext context, {
  required Song song,
  required CoverPalette palette,
}) {
  return showGlassSheet<void>(
    context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.88,
      child: PlayerLyricsSheet(song: song, palette: palette),
    ),
  );
}

/// 歌词页内容（标题栏带封面 / 歌名 / 歌手，正文为 [PlayerLyricsView]）。
class PlayerLyricsSheet extends ConsumerWidget {
  const PlayerLyricsSheet({
    super.key,
    required this.song,
    required this.palette,
  });

  final Song song;
  final CoverPalette palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lyricPrefs = ref.watch(lyricPrefsProvider);
    final playerPrefs = ref.watch(playerPrefsProvider);
    final effectivePalette = paletteForLyricBackground(
      palette,
      lyricPrefs.backgroundMode,
    );
    final style = LyricVisualStyle.standard(
      prefs: lyricPrefs,
      palette: effectivePalette,
    );
    final meta = [
      song.artists,
      song.album,
    ].where((text) => text.isNotEmpty).join(' · ');
    final coverRadius = playerPrefs.circularCover ? 24.0 : 10.0;
    return Stack(
      fit: StackFit.expand,
      children: [
        LyricBackgroundView(
          prefs: lyricPrefs,
          palette: palette,
          coverUrl: song.coverUrl,
        ),
        SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
                child: Row(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(coverRadius),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.28),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: GlassCover(
                        url: song.coverUrl,
                        size: 48,
                        radius: coverRadius,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.name.isEmpty ? '—' : song.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GlassFont.of(
                              context,
                              15,
                              GlassFontWeight.semibold,
                              color: effectivePalette.text,
                              letterSpacing: 0,
                            ),
                          ),
                          if (meta.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GlassFont.of(
                                context,
                                12,
                                GlassFontWeight.medium,
                                color: effectivePalette.secondary,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    GlassIconButton(
                      tooltip: l10n.close,
                      icon: Icons.keyboard_arrow_down_rounded,
                      iconSize: 20,
                      size: 38,
                      liquid: true,
                      foreground: effectivePalette.text,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Transform.translate(
                  offset: Offset(lyricPrefs.offsetX, -lyricPrefs.anchorY),
                  child: Transform.scale(
                    scale: lyricPrefs.scale,
                    child: PlayerLyricsView(
                      lyricKey: lyricKeyForSong(song),
                      style: style,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 播放队列弹层。
Future<void> showPlayerQueueSheet(BuildContext context) {
  return showGlassSheet<void>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.68,
      child: Consumer(
        builder: (context, innerRef, _) {
          final l10n = AppLocalizations.of(context);
          final state = innerRef.watch(playerStateProvider).asData?.value;
          if (state == null || state.queue.isEmpty) {
            return Center(
              child: GlassEmptyState(
                icon: Icons.queue_music_rounded,
                text: l10n.queue,
              ),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  l10n.queue,
                  style: GlassFont.of(context, 19, GlassFontWeight.bold),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                  itemCount: state.queue.length,
                  itemBuilder: (context, index) => SongTile(
                    song: state.queue[index],
                    showSource: true,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      innerRef
                          .read(audioHandlerProvider)
                          .playQueue(state.queue, startIndex: index);
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// 倍速选择弹层（更多操作面板里也有倍速网格）。
Future<void> showPlayerSpeedSheet(BuildContext context, double currentSpeed) {
  return showGlassSheet<void>(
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
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Text(
                AppLocalizations.of(sheetContext).speed,
                style: GlassFont.of(sheetContext, 19, GlassFontWeight.bold),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final rate in playerRateOptions)
                  GlassPressable(
                    scale: 0.96,
                    onTap: () {
                      unawaited(
                        ProviderScope.containerOf(sheetContext)
                            .read(audioHandlerProvider)
                            .setSpeed(rate),
                      );
                      Navigator.of(sheetContext).pop();
                    },
                    child: GlassPane(
                      borderRadius: BorderRadius.circular(999),
                      fill: (currentSpeed - rate).abs() < 0.001
                          ? sheetContext.glass.accent
                          : sheetContext.glass.label.withValues(alpha: 0.06),
                      stroke: Colors.transparent,
                      shadows: const [],
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Text(
                        formatPlayerRate(rate),
                        style: GlassFont.of(
                          sheetContext,
                          13,
                          GlassFontWeight.semibold,
                          color: (currentSpeed - rate).abs() < 0.001
                              ? Theme.of(sheetContext).colorScheme.onPrimary
                              : sheetContext.glass.label,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// 定时关闭弹层。
Future<void> showPlayerSleepSheet(
  BuildContext context,
  PlaybackSnapshot playback,
) {
  final l10n = AppLocalizations.of(context);
  return showGlassSheet<void>(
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
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Text(
                l10n.sleepTimer,
                style: GlassFont.of(sheetContext, 19, GlassFontWeight.bold),
              ),
            ),
            for (final option in [
              (l10n.sleepOff, null),
              (l10n.sleep15, const Duration(minutes: 15)),
              (l10n.sleep30, const Duration(minutes: 30)),
              (l10n.sleep60, const Duration(minutes: 60)),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassPressable(
                  scale: 0.985,
                  onTap: () {
                    ProviderScope.containerOf(sheetContext)
                        .read(audioHandlerProvider)
                        .setSleepTimer(option.$2);
                    Navigator.of(sheetContext).pop();
                  },
                  child: GlassPane(
                    borderRadius: BorderRadius.circular(16),
                    shadows: const [],
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Text(
                          option.$1,
                          style: GlassFont.of(
                            sheetContext,
                            15,
                            GlassFontWeight.medium,
                          ),
                        ),
                        const Spacer(),
                        if (option.$2 == null &&
                            playback.sleepRemaining == null)
                          Icon(
                            Icons.check_rounded,
                            size: 18,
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

/// iOS `playerMoreActionsPanel`：26pt 圆角玻璃卡，倍速胶囊网格 + 操作行。
class PlayerMoreActionsPanel extends ConsumerWidget {
  const PlayerMoreActionsPanel({
    super.key,
    required this.playback,
    required this.palette,
  });

  final PlaybackSnapshot playback;
  final CoverPalette palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    Widget row(String title, IconData icon, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassPressable(
        scale: 0.98,
        onTap: () => Navigator.of(context).pop(value),
        child: GlassPane(
          borderRadius: BorderRadius.circular(999),
          fill: tokens.label.withValues(alpha: 0.05),
          stroke: Colors.transparent,
          shadows: const [],
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: SizedBox(
            height: 36,
            child: Row(
              children: [
                Icon(icon, size: 13, color: tokens.label, weight: 600),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: GlassFont.of(
                    context,
                    13,
                    GlassFontWeight.semibold,
                    letterSpacing: 0,
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: GlassPane(
          borderRadius: BorderRadius.circular(26),
          blurSigma: 20,
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.speed_rounded,
                    size: 13,
                    color: tokens.label,
                    weight: 600,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    l10n.speed,
                    style: GlassFont.of(
                      context,
                      13,
                      GlassFontWeight.semibold,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final rate in playerRateOptions)
                    GlassPressable(
                      scale: 0.96,
                      onTap: () {
                        ref.read(audioHandlerProvider).setSpeed(rate);
                        Navigator.of(context).pop();
                      },
                      child: GlassPane(
                        borderRadius: BorderRadius.circular(999),
                        fill: (playback.speed - rate).abs() < 0.01
                            ? tokens.accent
                            : Colors.white.withValues(alpha: 0.08),
                        stroke: Colors.transparent,
                        shadows: const [],
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: SizedBox(
                          height: 32,
                          child: Center(
                            child: Text(
                              formatPlayerRate(rate),
                              style: GlassFont.of(
                                context,
                                11,
                                GlassFontWeight.semibold,
                                color: (playback.speed - rate).abs() < 0.01
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : tokens.label,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                height: 0.7,
                color: Colors.white.withValues(alpha: 0.12),
              ),
              const SizedBox(height: 12),
              if (playback.currentSong case final song?
                  when canViewComments(song))
                row(
                  l10n.comments,
                  Icons.chat_bubble_outline_rounded,
                  'comments',
                ),
              row(l10n.downloadSong, Icons.download_rounded, 'download'),
              row(l10n.lyrics, Icons.lyrics_outlined, 'lyrics'),
              row(l10n.queue, Icons.queue_music_rounded, 'queue'),
              row(l10n.sleepTimer, Icons.bedtime_outlined, 'sleep'),
              row(l10n.addToPlaylist, Icons.playlist_add_rounded, 'playlist'),
              row(l10n.playerSettingsTitle, Icons.tune_rounded, 'settings'),
              row(l10n.equalizer, Icons.equalizer_rounded, 'equalizer'),
            ],
          ),
        ),
      ),
    );
  }
}
