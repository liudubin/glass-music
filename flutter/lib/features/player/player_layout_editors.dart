import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import 'player_layout.dart';
import 'player_prefs.dart';
import 'player_settings_widgets.dart';

String _partLabel(BuildContext context, PlayerLayoutPart part) {
  switch (part) {
    case PlayerLayoutPart.topBack:
      return playerBilingual(context, '返回', 'Back');
    case PlayerLayoutPart.topTitle:
      return playerBilingual(context, '顶部标题', 'Top title');
    case PlayerLayoutPart.topFavorite:
      return playerBilingual(context, '收藏', 'Favorite');
    case PlayerLayoutPart.cover:
      return playerBilingual(context, '封面', 'Cover');
    case PlayerLayoutPart.title:
      return playerBilingual(context, '歌名', 'Title');
    case PlayerLayoutPart.previewLyric:
      return playerBilingual(context, '预览歌词', 'Preview lyrics');
    case PlayerLayoutPart.progress:
      return playerBilingual(context, '进度条', 'Progress');
    case PlayerLayoutPart.controls:
      return playerBilingual(context, '控制行', 'Controls');
    case PlayerLayoutPart.loop:
      return playerBilingual(context, '循环按钮', 'Loop button');
    case PlayerLayoutPart.previous:
      return playerBilingual(context, '上一首', 'Previous');
    case PlayerLayoutPart.playPause:
      return playerBilingual(context, '播放暂停', 'Play / pause');
    case PlayerLayoutPart.next:
      return playerBilingual(context, '下一首', 'Next');
    case PlayerLayoutPart.queue:
      return playerBilingual(context, '播放列表', 'Queue');
    case PlayerLayoutPart.lyric:
      return playerBilingual(context, '歌词', 'Lyrics');
    case PlayerLayoutPart.grabber:
      return playerBilingual(context, '指示线', 'Indicator');
    case PlayerLayoutPart.vinylAlbum:
      return playerBilingual(context, '黑胶播放器', 'Vinyl player');
    case PlayerLayoutPart.vinylLyric:
      return playerBilingual(context, '黑胶歌词', 'Vinyl lyrics');
    case PlayerLayoutPart.vinylLyricsHeader:
      return playerBilingual(context, '黑胶歌词顶部', 'Vinyl lyrics header');
    case PlayerLayoutPart.vinylLyricsText:
      return playerBilingual(context, '黑胶歌词文字', 'Vinyl lyrics text');
  }
}

/// 编辑模式下的 32pt 对齐网格（置于播放器内容之上、编辑面板之下）。
class PlayerLayoutGrid extends StatelessWidget {
  const PlayerLayoutGrid({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: const _LayoutGridPainter(),
      ),
    );
  }
}

class _LayoutGridPainter extends CustomPainter {
  const _LayoutGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const step = 32.0;
    final thin = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..strokeWidth = 0.6;
    final strong = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..strokeWidth = 0.8;
    for (var x = 0.0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), thin);
    }
    for (var y = 0.0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), thin);
    }
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      strong,
    );
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      strong,
    );
  }

  @override
  bool shouldRepaint(covariant _LayoutGridPainter oldDelegate) => false;
}

class _LayoutChip extends StatelessWidget {
  const _LayoutChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.96,
      onTap: onTap,
      child: GlassPane(
        borderRadius: BorderRadius.circular(999),
        fill: selected ? tokens.accent : tokens.label.withValues(alpha: 0.08),
        stroke: Colors.transparent,
        shadows: const [],
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        child: Text(
          label,
          maxLines: 1,
          style: GlassFont.of(
            context,
            12,
            GlassFontWeight.semibold,
            color: selected
                ? Theme.of(context).colorScheme.onPrimary
                : tokens.label,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}

class _EditorDoneButton extends StatelessWidget {
  const _EditorDoneButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GlassPressable(
      scale: 0.96,
      onTap: onTap,
      child: GlassPane(
        borderRadius: BorderRadius.circular(999),
        fill: context.glass.accent.withValues(alpha: 0.14),
        stroke: Colors.transparent,
        shadows: const [],
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Text(
          l10n.done,
          style: GlassFont.of(
            context,
            13,
            GlassFontWeight.semibold,
            color: context.glass.accent,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}

/// 经典布局编辑器（iOS `layoutToolbar`）：组件胶囊 + X / Y / 大小滑杆 + 恢复默认 + 完成。
/// 组件本体也支持直接拖动（[PlayerLayoutable]，2pt 网格吸附）。
class ClassicLayoutEditor extends ConsumerWidget {
  const ClassicLayoutEditor({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final prefs = ref.watch(playerPrefsProvider);
    final lyric = ref.watch(lyricPrefsProvider);
    final part =
        PlayerLayoutPart.fromRaw(prefs.layoutPartId) ??
        PlayerLayoutPart.progress;
    final entry = part == PlayerLayoutPart.lyric
        ? PlayerLayoutEntry(
            x: lyric.offsetX,
            y: lyric.anchorY,
            scale: lyric.scale,
          )
        : ref.watch(
            playerLayoutProvider.select(
              (entries) =>
                  entries[part.rawValue] ?? PlayerLayoutDefaults.forPart(part),
            ),
          );

    void setEntry(PlayerLayoutEntry next) {
      if (part == PlayerLayoutPart.lyric) {
        final notifier = ref.read(lyricPrefsProvider.notifier);
        notifier
          ..setOffsetX(next.x)
          ..setAnchorY(next.y)
          ..setScale(next.scale);
      } else {
        ref.read(playerLayoutProvider.notifier).setEntry(part, next);
      }
    }

    void resetCurrent() {
      if (part == PlayerLayoutPart.lyric) {
        final notifier = ref.read(lyricPrefsProvider.notifier);
        notifier
          ..setOffsetX(0)
          ..setAnchorY(0)
          ..setScale(1);
      } else {
        ref.read(playerLayoutProvider.notifier).reset(part);
      }
    }

    final (xMin, xMax) = switch (part) {
      PlayerLayoutPart.lyric => (-80.0, 80.0),
      PlayerLayoutPart.topBack ||
      PlayerLayoutPart.topTitle ||
      PlayerLayoutPart.topFavorite ||
      PlayerLayoutPart.cover ||
      PlayerLayoutPart.title ||
      PlayerLayoutPart.previewLyric => (-180.0, 180.0),
      _ => (-140.0, 140.0),
    };
    final (yMin, yMax) = switch (part) {
      PlayerLayoutPart.lyric => (-80.0, 80.0),
      PlayerLayoutPart.topBack ||
      PlayerLayoutPart.topTitle ||
      PlayerLayoutPart.topFavorite => (-80.0, 160.0),
      PlayerLayoutPart.cover ||
      PlayerLayoutPart.title ||
      PlayerLayoutPart.previewLyric => (-220.0, 220.0),
      PlayerLayoutPart.grabber => (-120.0, 120.0),
      _ => (-300.0, 300.0),
    };

    return GlassPane(
      borderRadius: BorderRadius.circular(20),
      blurSigma: 20,
      shadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.22),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ],
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.customLayout,
                  style: GlassFont.of(context, 15, GlassFontWeight.bold),
                ),
              ),
              _EditorDoneButton(
                onTap: () =>
                    ref.read(playerPrefsProvider.notifier).setLayoutMode(false),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in PlayerLayoutPart.editableCases) ...[
                  _LayoutChip(
                    label: _partLabel(context, option),
                    selected: option == part,
                    onTap: () => ref
                        .read(playerPrefsProvider.notifier)
                        .setLayoutPart(option.rawValue),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 4),
          PlayerSettingSlider(
            title: 'X',
            value: entry.x,
            min: xMin,
            max: xMax,
            step: 1,
            valueText: entry.x.toStringAsFixed(0),
            onChanged: (value) =>
                setEntry(entry.copyWith(x: value.roundToDouble())),
          ),
          PlayerSettingSlider(
            title: 'Y',
            value: entry.y,
            min: yMin,
            max: yMax,
            step: 1,
            valueText: entry.y.toStringAsFixed(0),
            onChanged: (value) =>
                setEntry(entry.copyWith(y: value.roundToDouble())),
          ),
          PlayerSettingSlider(
            title: playerBilingual(context, '大小', 'Size'),
            value: entry.scale,
            min: 0.3,
            max: 1.5,
            step: 0.05,
            valueText: entry.scale.toStringAsFixed(2),
            onChanged: (value) => setEntry(entry.copyWith(scale: value)),
          ),
          Row(
            children: [
              PlayerSettingActionButton(
                label: l10n.restoreDefault,
                icon: Icons.restart_alt_rounded,
                onTap: resetCurrent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  playerBilingual(
                    context,
                    '拖动组件或使用滑杆，松开后自动保存（2pt 网格吸附）',
                    'Drag a component or use the sliders; changes save automatically (2pt grid snap)',
                  ),
                  style: GlassFont.of(
                    context,
                    11,
                    GlassFontWeight.regular,
                    color: context.glass.secondary,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Apple Music 悬浮实时布局编辑器（iOS `appleMusicLayoutToolbar`）：组件可见性由各皮肤
/// 自身处理（歌词预览 / 音量条 / 底部按钮等），这里提供组件 X / Y / 大小、颜色与背景外观、
/// 恢复当前 / 恢复全部。修改立即生效。
class AppleMusicLayoutEditor extends ConsumerStatefulWidget {
  const AppleMusicLayoutEditor({super.key});

  @override
  ConsumerState<AppleMusicLayoutEditor> createState() =>
      _AppleMusicLayoutEditorState();
}

class _AppleMusicLayoutEditorState
    extends ConsumerState<AppleMusicLayoutEditor> {
  AppleMusicLayoutPart _part = AppleMusicLayoutPart.cover;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final prefs = ref.watch(playerPrefsProvider);
    final lyricPrefs = ref.watch(lyricPrefsProvider);
    final entry = ref.watch(
      appleMusicLayoutProvider.select(
        (entries) =>
            entries[_part.storageKey] ?? PlayerLayoutDefaults.forApple(_part),
      ),
    );
    void setEntry(PlayerLayoutEntry next) =>
        ref.read(appleMusicLayoutProvider.notifier).setEntry(_part, next);

    return GlassPane(
      borderRadius: BorderRadius.circular(20),
      blurSigma: 20,
      shadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.24),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ],
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.appleMusicLiveLayout,
                  style: GlassFont.of(context, 15, GlassFontWeight.bold),
                ),
              ),
              _EditorDoneButton(
                onTap: () =>
                    ref.read(playerPrefsProvider.notifier).setLayoutMode(false),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in AppleMusicLayoutPart.editableCases) ...[
                  _LayoutChip(
                    label: option.rawValue(l10n),
                    selected: option == _part,
                    onTap: () => setState(() => _part = option),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 400),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PlayerSettingSlider(
                    title: 'X',
                    value: entry.x,
                    min: -180,
                    max: 180,
                    step: 1,
                    valueText: entry.x.toStringAsFixed(0),
                    onChanged: (value) =>
                        setEntry(entry.copyWith(x: value.roundToDouble())),
                  ),
                  PlayerSettingSlider(
                    title: 'Y',
                    value: entry.y,
                    min: -240,
                    max: 240,
                    step: 1,
                    valueText: entry.y.toStringAsFixed(0),
                    onChanged: (value) =>
                        setEntry(entry.copyWith(y: value.roundToDouble())),
                  ),
                  PlayerSettingSlider(
                    title: playerBilingual(context, '大小', 'Size'),
                    value: entry.scale,
                    min: 0.3,
                    max: 1.5,
                    step: 0.05,
                    valueText: entry.scale.toStringAsFixed(2),
                    onChanged: (value) =>
                        setEntry(entry.copyWith(scale: value)),
                  ),
                  PlayerSettingToggle(
                    title: playerBilingual(
                      context,
                      '显示此组件',
                      'Show this component',
                    ),
                    value: !prefs.appleHiddenParts.contains(_part.storageKey),
                    onChanged: (visible) => ref
                        .read(playerPrefsProvider.notifier)
                        .setApplePartVisible(_part.storageKey, visible),
                  ),
                  const PlayerSettingDivider(),
                  PlayerSettingLabel(l10n.appleMusicAppearance),
                  PlayerSettingToggle(
                    title: l10n.lyricPreview,
                    value: prefs.lyricPreview,
                    onChanged: ref
                        .read(playerPrefsProvider.notifier)
                        .setLyricPreview,
                  ),
                  PlayerSettingToggle(
                    title: l10n.volumeBar,
                    value: prefs.showVolumeBar,
                    onChanged: ref
                        .read(playerPrefsProvider.notifier)
                        .setShowVolumeBar,
                  ),
                  PlayerSettingToggle(
                    title: playerBilingual(
                      context,
                      '同步主页壁纸',
                      'Sync home wallpaper',
                    ),
                    value: prefs.appleSyncWallpaper,
                    onChanged: ref
                        .read(playerPrefsProvider.notifier)
                        .setAppleSyncWallpaper,
                  ),
                  if (prefs.appleSyncWallpaper)
                    PlayerSettingSlider(
                      title: playerBilingual(context, '壁纸模糊', 'Wallpaper blur'),
                      value: prefs.appleWallpaperBlur,
                      min: 0,
                      max: 32,
                      step: 1,
                      valueText: '${prefs.appleWallpaperBlur.round()}',
                      onChanged: ref
                          .read(playerPrefsProvider.notifier)
                          .setAppleWallpaperBlur,
                    ),
                  PlayerSettingLabel(
                    playerBilingual(context, '背景', 'Background'),
                  ),
                  PlayerSettingOptions<LyricBackgroundMode>(
                    options: [
                      (
                        value: LyricBackgroundMode.cover,
                        label: l10n.followCoverColor,
                      ),
                      (
                        value: LyricBackgroundMode.defaultColors,
                        label: playerBilingual(
                          context,
                          '默认配色',
                          'Default palette',
                        ),
                      ),
                      (
                        value: LyricBackgroundMode.gradient,
                        label: playerBilingual(
                          context,
                          '默认渐变',
                          'Default gradient',
                        ),
                      ),
                      (
                        value: LyricBackgroundMode.solid,
                        label: playerBilingual(context, '纯色', 'Solid colour'),
                      ),
                      (
                        value: LyricBackgroundMode.image,
                        label: playerBilingual(
                          context,
                          '自定义图片',
                          'Custom image',
                        ),
                      ),
                    ],
                    selected: lyricPrefs.backgroundMode,
                    onSelected: ref
                        .read(lyricPrefsProvider.notifier)
                        .setBackgroundMode,
                  ),
                  PlayerSettingToggle(
                    title: l10n.syncToCoverBackground,
                    value: lyricPrefs.syncCoverBackground,
                    onChanged: ref
                        .read(lyricPrefsProvider.notifier)
                        .setSyncCoverBackground,
                  ),
                  PlayerSettingLabel(
                    playerBilingual(context, '主图标与当前歌词', 'Primary colour'),
                  ),
                  PlayerColorSwatches(
                    selectedHex: prefs.applePrimaryHex,
                    clearLabel: l10n.colorsClear,
                    onChanged: ref
                        .read(playerPrefsProvider.notifier)
                        .setApplePrimaryHex,
                  ),
                  const SizedBox(height: 8),
                  PlayerSettingLabel(
                    playerBilingual(context, '次级文字与时间', 'Secondary colour'),
                  ),
                  PlayerColorSwatches(
                    selectedHex: prefs.appleSecondaryHex,
                    clearLabel: l10n.colorsClear,
                    onChanged: ref
                        .read(playerPrefsProvider.notifier)
                        .setAppleSecondaryHex,
                  ),
                  const SizedBox(height: 8),
                  PlayerSettingLabel(
                    playerBilingual(context, '高亮颜色', 'Highlight colour'),
                  ),
                  PlayerColorSwatches(
                    selectedHex: prefs.appleAccentHex,
                    clearLabel: l10n.colorsClear,
                    onChanged: ref
                        .read(playerPrefsProvider.notifier)
                        .setAppleAccentHex,
                  ),
                  const SizedBox(height: 8),
                  PlayerSettingLabel(
                    playerBilingual(context, '音量条颜色', 'Volume bar colour'),
                  ),
                  PlayerColorSwatches(
                    selectedHex: prefs.appleVolumeHex,
                    clearLabel: l10n.colorsClear,
                    onChanged: ref
                        .read(playerPrefsProvider.notifier)
                        .setAppleVolumeHex,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      PlayerSettingActionButton(
                        label: l10n.restoreCurrent,
                        icon: Icons.restart_alt_rounded,
                        onTap: () => ref
                            .read(appleMusicLayoutProvider.notifier)
                            .reset(_part),
                      ),
                      PlayerSettingActionButton(
                        label: l10n.restoreAll,
                        icon: Icons.settings_backup_restore_rounded,
                        onTap: () {
                          ref
                              .read(appleMusicLayoutProvider.notifier)
                              .resetAll();
                          ref
                              .read(playerPrefsProvider.notifier)
                              .resetAppleMusicSettings();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      l10n.layoutLiveHint,
                      style: GlassFont.of(
                        context,
                        11,
                        GlassFontWeight.regular,
                        color: context.glass.secondary,
                        height: 1.3,
                      ),
                    ),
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
