import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/playback/playback_providers.dart';
import 'player_prefs.dart';
import 'player_settings_widgets.dart';

/// 播放器设置面板（iOS `PlayerSettingsSheet`）：播放 / Apple Music 样式 / 歌词显示 /
/// 歌词效果 / 布局 / 封面 六组卡片。每个开关与滑杆立即写入 SharedPreferences 并驱动播放页。
class PlayerSettingsPanel extends ConsumerWidget {
  const PlayerSettingsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final player = ref.watch(playerPrefsProvider);
    final lyric = ref.watch(lyricPrefsProvider);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.playerSettingsTitle,
                  style: GlassFont.of(context, 19, GlassFontWeight.bold),
                ),
              ),
              GlassPressable(
                scale: 0.96,
                onTap: () => Navigator.of(context).maybePop(),
                child: GlassPane(
                  borderRadius: BorderRadius.circular(999),
                  fill: context.glass.accent.withValues(alpha: 0.14),
                  stroke: Colors.transparent,
                  shadows: const [],
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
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
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              _skinCard(context, ref, l10n, player),
              const SizedBox(height: 12),
              _playbackCard(context, ref, l10n, player),
              const SizedBox(height: 12),
              _appleMusicCard(context, ref, l10n, player),
              const SizedBox(height: 12),
              _lyricDisplayCard(context, ref, l10n, lyric),
              const SizedBox(height: 12),
              _lyricEffectCard(context, ref, l10n, lyric),
              const SizedBox(height: 12),
              _layoutCard(context, ref, l10n, player),
              const SizedBox(height: 12),
              _coverCard(context, ref, l10n, player, lyric),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }

  // MARK: - 播放器风格（放在最上方，与 iOS 一致）

  Widget _skinCard(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    PlayerPrefs p,
  ) {
    final playerNotifier = ref.read(playerPrefsProvider.notifier);
    return PlayerSettingCard(
      title: l10n.playerStyle,
      children: [
        PlayerSettingOptions<PlayerSkin>(
          options: [
            (value: PlayerSkin.classic, label: l10n.playerStyleClassic),
            (value: PlayerSkin.appleMusic, label: 'Apple Music'),
            (
              value: PlayerSkin.vinyl,
              label: playerBilingual(context, '黑胶唱盘', 'Vinyl'),
            ),
          ],
          selected: p.skin,
          onSelected: playerNotifier.setSkin,
          expand: true,
        ),
        Text(
          switch (p.skin) {
            PlayerSkin.classic => playerBilingual(
              context,
              '封面、歌名和预览歌词分层显示',
              'Cover, title and preview lyrics shown in layers',
            ),
            PlayerSkin.appleMusic => playerBilingual(
              context,
              '大封面、细进度条和简洁播放控制',
              'Large cover, thin progress bar and clean playback controls',
            ),
            PlayerSkin.vinyl => l10n.vinylDesc,
          },
          style: GlassFont.of(
            context,
            11.5,
            GlassFontWeight.regular,
            color: context.glass.secondary,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  // MARK: - 播放

  Widget _playbackCard(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    PlayerPrefs p,
  ) {
    final notifier = ref.read(playerPrefsProvider.notifier);
    return PlayerSettingCard(
      title: l10n.playbackSettings,
      children: [
        PlayerSettingLabel(l10n.buttonStyle, caption: l10n.buttonStyleHint),
        PlayerSettingOptions<PlayerButtonStyle>(
          options: [
            (
              value: PlayerButtonStyle.glass,
              label: playerBilingual(context, '经典圆形', 'Classic circles'),
            ),
            (value: PlayerButtonStyle.appleMusic, label: 'Apple Music'),
          ],
          selected: p.buttonStyle,
          onSelected: notifier.setButtonStyle,
        ),
        const PlayerSettingDivider(),
        PlayerSettingToggle(
          title: l10n.controlsFollowCover,
          caption: playerBilingual(
            context,
            '关闭后使用全局主题色',
            'Use the global theme accent when off',
          ),
          value: p.controlsUseCoverColor,
          onChanged: notifier.setControlsUseCoverColor,
        ),
        PlayerSettingLabel(
          playerBilingual(context, '顶部 / 底部主图标颜色', 'Main icon colour'),
        ),
        PlayerColorSwatches(
          selectedHex: p.mainIconColorHex,
          clearLabel: l10n.followCoverColor,
          onChanged: notifier.setMainIconColorHex,
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(
          playerBilingual(context, '次级图标颜色', 'Secondary icon colour'),
        ),
        PlayerColorSwatches(
          selectedHex: p.secondaryIconColorHex,
          clearLabel: l10n.followCoverColor,
          onChanged: notifier.setSecondaryIconColorHex,
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(
          playerBilingual(context, '播放按钮强调色', 'Play accent colour'),
        ),
        PlayerColorSwatches(
          selectedHex: p.primaryButtonColorHex,
          clearLabel: l10n.followCoverColor,
          onChanged: notifier.setPrimaryButtonColorHex,
        ),
        const SizedBox(height: 6),
        PlayerSettingActionButton(
          label: l10n.resetControlColors,
          icon: Icons.restart_alt_rounded,
          expanded: true,
          onTap: notifier.resetControlColors,
        ),
        const PlayerSettingDivider(),
        PlayerSettingToggle(
          title: l10n.swipeToSwitch,
          caption: playerBilingual(
            context,
            '左滑下一首，右滑上一首',
            'Swipe left for next, right for previous',
          ),
          value: p.swipeToSwitch,
          onChanged: notifier.setSwipeToSwitch,
        ),
        PlayerSettingToggle(
          title: playerBilingual(context, '播放失败自动下一首', 'Auto-skip on failure'),
          caption: playerBilingual(
            context,
            '当前歌曲解析失败或播放地址失效时，自动跳到下一首',
            'Skip to the next song when the current one fails to resolve',
          ),
          value: p.autoSkipOnFailure,
          onChanged: notifier.setAutoSkipOnFailure,
        ),
        PlayerSettingToggle(
          title: l10n.preloadNext,
          caption: l10n.preloadNextHint,
          value: p.preloadNext,
          onChanged: notifier.setPreloadNext,
        ),
        const PlayerSettingDivider(),
        PlayerSettingLabel(
          l10n.progressColor,
          caption: p.progressAccentHex.isEmpty
              ? l10n.followCoverColor
              : playerBilingual(context, '自定义', 'Custom'),
        ),
        PlayerColorSwatches(
          selectedHex: p.progressAccentHex,
          clearLabel: l10n.followCoverColor,
          onChanged: notifier.setProgressAccentHex,
        ),
        const SizedBox(height: 6),
        PlayerSettingLabel(l10n.progressStyle),
        _ProgressStyleGrid(selected: p.progressStyle),
        const PlayerSettingDivider(),
        PlayerSettingSlider(
          title: playerBilingual(context, '背景光晕强度', 'Ambience glow strength'),
          value: p.breath,
          min: 0,
          max: 1,
          step: 0.05,
          valueText: '${(p.breath * 100).round()}%',
          onChanged: notifier.setBreath,
        ),
        PlayerSettingLabel(l10n.ambienceDust, caption: l10n.ambienceDustHint),
        PlayerSettingOptions<PlayerDustMode>(
          options: [
            (
              value: PlayerDustMode.off,
              label: playerBilingual(context, '关闭', 'Off'),
            ),
            (
              value: PlayerDustMode.snow,
              label: playerBilingual(context, '动态浮尘', 'Dynamic dust'),
            ),
          ],
          selected: p.dustMode,
          onSelected: notifier.setDustMode,
        ),
        if (p.dustMode == PlayerDustMode.snow) ...[
          PlayerSettingSlider(
            title: playerBilingual(context, '浮尘密度', 'Dust density'),
            value: p.dustDensity,
            min: 0.4,
            max: 2.6,
            step: 0.1,
            valueText: '${p.dustDensity.toStringAsFixed(1)}x',
            onChanged: notifier.setDustDensity,
          ),
          PlayerSettingSlider(
            title: playerBilingual(context, '浮尘大小', 'Dust size'),
            value: p.dustSize,
            min: 0.8,
            max: 2.8,
            step: 0.1,
            valueText: '${p.dustSize.toStringAsFixed(1)}x',
            onChanged: notifier.setDustSize,
          ),
        ],
        const PlayerSettingDivider(),
        PlayerSettingToggle(
          title: l10n.djGlow,
          caption: playerBilingual(
            context,
            '封面背后随节拍扩散光环',
            'Pulsing halo behind the cover',
          ),
          value: p.djGlow,
          onChanged: notifier.setDjGlow,
        ),
        if (p.djGlow)
          PlayerSettingSlider(
            title: playerBilingual(context, '光效强度', 'Glow intensity'),
            value: p.djGlowIntensity,
            min: 0,
            max: 1,
            step: 0.05,
            valueText: '${(p.djGlowIntensity * 100).round()}%',
            onChanged: notifier.setDjGlowIntensity,
          ),
        const PlayerSettingDivider(),
        PlayerSettingToggle(
          title: l10n.otherAudio,
          caption: playerBilingual(
            context,
            '默认关闭以显示锁屏 / 通知栏媒体控制；开启后与其他音频混音（Android 以闪避其他音频近似）',
            'Off by default for lock-screen controls; when on, other audio keeps playing (approximated by ducking on Android)',
          ),
          value: p.otherAudio,
          onChanged: (value) {
            notifier.setOtherAudio(value);
            unawaited(ref.read(audioHandlerProvider).refreshAudioSession());
          },
        ),
        PlayerSettingToggle(
          title: l10n.backgroundPlay,
          caption: playerBilingual(
            context,
            '锁屏 / 切到其他 App 时继续播放',
            'Keep playing on the lock screen and in other apps',
          ),
          value: p.backgroundPlay,
          onChanged: notifier.setBackgroundPlay,
        ),
        PlayerSettingToggle(
          title: l10n.backgroundKeepAlive,
          caption: playerBilingual(
            context,
            '切到后台后即使没在播放也保持运行（Android 端仅保存设置，暂无静音保活）',
            'Keep running in the background even when paused (saved only on Android; no silent keep-alive yet)',
          ),
          value: p.backgroundKeepAlive,
          onChanged: notifier.setBackgroundKeepAlive,
        ),
      ],
    );
  }

  // MARK: - Apple Music

  Widget _appleMusicCard(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    PlayerPrefs p,
  ) {
    final notifier = ref.read(playerPrefsProvider.notifier);
    return PlayerSettingCard(
      title: l10n.appleMusicAppearance,
      children: [
        PlayerSettingToggle(
          title: l10n.lyricPreview,
          value: p.lyricPreview,
          onChanged: notifier.setLyricPreview,
        ),
        PlayerSettingToggle(
          title: l10n.volumeBar,
          caption: playerBilingual(
            context,
            '在 Apple Music 控制区显示应用内音量条',
            'Show an in-app volume bar in the Apple Music controls',
          ),
          value: p.showVolumeBar,
          onChanged: notifier.setShowVolumeBar,
        ),
        PlayerSettingToggle(
          title: playerBilingual(context, '同步主页壁纸', 'Sync home wallpaper'),
          caption: playerBilingual(
            context,
            'Apple Music 背景使用设置页当前壁纸（未设置时回退封面模糊背景）',
            'Use the home wallpaper behind Apple Music (falls back to the blurred cover)',
          ),
          value: p.appleSyncWallpaper,
          onChanged: notifier.setAppleSyncWallpaper,
        ),
        if (p.appleSyncWallpaper)
          PlayerSettingSlider(
            title: playerBilingual(context, '壁纸模糊', 'Wallpaper blur'),
            value: p.appleWallpaperBlur,
            min: 0,
            max: 32,
            step: 1,
            valueText: '${p.appleWallpaperBlur.round()}',
            onChanged: notifier.setAppleWallpaperBlur,
          ),
        const SizedBox(height: 6),
        PlayerSettingActionButton(
          label: l10n.appleMusicFloatDebug,
          icon: Icons.tune_rounded,
          expanded: true,
          onTap: () {
            notifier
              ..setSkin(PlayerSkin.appleMusic)
              ..setButtonStyle(PlayerButtonStyle.appleMusic)
              ..setLayoutMode(true);
            Navigator.of(context).maybePop();
          },
        ),
        const SizedBox(height: 6),
        Text(
          l10n.appleMusicFloatHint,
          style: GlassFont.of(
            context,
            11.5,
            GlassFontWeight.regular,
            color: context.glass.secondary,
            height: 1.35,
          ),
        ),
        const PlayerSettingDivider(),
        PlayerSettingLabel(
          playerBilingual(context, 'Apple Music 外观', 'Apple Music appearance'),
          caption: l10n.layoutLiveHint,
        ),
        PlayerSettingLabel(
          playerBilingual(context, '主图标与当前歌词', 'Primary colour'),
        ),
        PlayerColorSwatches(
          selectedHex: p.applePrimaryHex,
          clearLabel: l10n.colorsClear,
          onChanged: notifier.setApplePrimaryHex,
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(
          playerBilingual(context, '次级文字与时间', 'Secondary colour'),
        ),
        PlayerColorSwatches(
          selectedHex: p.appleSecondaryHex,
          clearLabel: l10n.colorsClear,
          onChanged: notifier.setAppleSecondaryHex,
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(
          playerBilingual(context, '高亮颜色', 'Highlight colour'),
        ),
        PlayerColorSwatches(
          selectedHex: p.appleAccentHex,
          clearLabel: l10n.colorsClear,
          onChanged: notifier.setAppleAccentHex,
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(
          playerBilingual(context, '音量条颜色', 'Volume bar colour'),
        ),
        PlayerColorSwatches(
          selectedHex: p.appleVolumeHex,
          clearLabel: l10n.colorsClear,
          onChanged: notifier.setAppleVolumeHex,
        ),
      ],
    );
  }

  // MARK: - 歌词显示

  Widget _lyricDisplayCard(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    LyricPrefs lyric,
  ) {
    final notifier = ref.read(lyricPrefsProvider.notifier);
    return PlayerSettingCard(
      title: l10n.lyrics,
      children: [
        PlayerSettingSlider(
          title: l10n.fontSize,
          value: lyric.fontSize.toDouble(),
          min: 12,
          max: 28,
          step: 1,
          valueText: '${lyric.fontSize} pt',
          onChanged: (value) => notifier.setFontSize(value.round()),
        ),
        PlayerSettingSlider(
          title: playerBilingual(context, '歌词行距', 'Line spacing'),
          value: lyric.lineSpacing.toDouble(),
          min: 14,
          max: 40,
          step: 1,
          valueText: '${lyric.lineSpacing} pt',
          onChanged: (value) => notifier.setLineSpacing(value.round()),
        ),
        PlayerSettingSlider(
          title: playerBilingual(context, '歌词进度偏移', 'Lyric offset'),
          value: lyric.offset,
          min: -10,
          max: 10,
          step: 0.1,
          valueText: _lyricOffsetText(context, lyric.offset),
          onChanged: notifier.setOffset,
        ),
        Text(
          l10n.lyricOffset,
          style: GlassFont.of(
            context,
            11.5,
            GlassFontWeight.regular,
            color: context.glass.secondary,
            height: 1.35,
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: PlayerSettingActionButton(
            label: playerBilingual(context, '重置', 'Reset'),
            onTap: () => notifier.setOffset(0),
          ),
        ),
        const PlayerSettingDivider(),
        PlayerSettingOptions<LyricAlignMode>(
          title: l10n.lyricAlignment,
          options: [
            (value: LyricAlignMode.center, label: l10n.lyricAlignCenter),
            (value: LyricAlignMode.left, label: l10n.lyricAlignLeft),
          ],
          selected: lyric.alignment,
          onSelected: notifier.setAlignment,
          expand: true,
        ),
        const PlayerSettingDivider(),
        PlayerSettingToggle(
          title: l10n.lyricTranslation,
          caption: playerBilingual(
            context,
            '当前播放歌词下方显示译文（网易云 tlyric）',
            'Show the translated line under the original (NetEase tlyric)',
          ),
          value: lyric.translation,
          onChanged: notifier.setTranslation,
        ),
      ],
    );
  }

  // MARK: - 歌词效果

  Widget _lyricEffectCard(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    LyricPrefs lyric,
  ) {
    final notifier = ref.read(lyricPrefsProvider.notifier);
    final tokens = context.glass;
    return PlayerSettingCard(
      title: l10n.lyricStyle,
      children: [
        PlayerSettingLabel(l10n.lyricBackground),
        PlayerSettingOptions<LyricBackgroundMode>(
          options: [
            (value: LyricBackgroundMode.cover, label: l10n.followCoverColor),
            (
              value: LyricBackgroundMode.defaultColors,
              label: playerBilingual(context, '默认配色', 'Default palette'),
            ),
            (
              value: LyricBackgroundMode.gradient,
              label: playerBilingual(context, '默认渐变', 'Default gradient'),
            ),
            (
              value: LyricBackgroundMode.solid,
              label: playerBilingual(context, '纯色', 'Solid colour'),
            ),
            (
              value: LyricBackgroundMode.image,
              label: playerBilingual(context, '自定义图片', 'Custom image'),
            ),
          ],
          selected: lyric.backgroundMode,
          onSelected: notifier.setBackgroundMode,
        ),
        if (lyric.backgroundMode == LyricBackgroundMode.solid) ...[
          const SizedBox(height: 4),
          PlayerColorSwatches(
            selectedHex: lyric.backgroundColorHex,
            onChanged: (hex) => notifier.setBackgroundColorHex(hex),
          ),
        ],
        if (lyric.backgroundMode == LyricBackgroundMode.image) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: PlayerSettingActionButton(
                  label: playerBilingual(context, '选择图片', 'Choose image'),
                  icon: Icons.image_outlined,
                  expanded: true,
                  onTap: () => _pickLyricBackground(context, ref),
                ),
              ),
              if (lyric.backgroundImagePath.isNotEmpty) ...[
                const SizedBox(width: 8),
                PlayerSettingActionButton(
                  label: l10n.colorsClear,
                  icon: Icons.delete_outline_rounded,
                  destructive: true,
                  onTap: () => _clearLyricBackground(ref),
                ),
              ],
            ],
          ),
          if (lyric.backgroundImagePath.isNotEmpty)
            PlayerSettingSlider(
              title: playerBilingual(context, '背景模糊', 'Background blur'),
              value: lyric.backgroundBlur,
              min: 0,
              max: 30,
              step: 1,
              valueText: '${lyric.backgroundBlur.round()}',
              onChanged: notifier.setBackgroundBlur,
            ),
        ],
        const SizedBox(height: 2),
        PlayerSettingToggle(
          title: l10n.syncToCoverBackground,
          caption: playerBilingual(
            context,
            '开启后播放器封面界面也使用歌词背景',
            'Also use the lyric background on the player cover page',
          ),
          value: lyric.syncCoverBackground,
          onChanged: notifier.setSyncCoverBackground,
        ),
        const PlayerSettingDivider(),
        PlayerSettingToggle(
          title: l10n.keepCustomColors,
          caption: playerBilingual(
            context,
            '关闭时自动跟随歌曲封面取色调整',
            'When off, lyric colours follow the cover palette',
          ),
          value: lyric.keepCustomColors,
          onChanged: notifier.setKeepCustomColors,
        ),
        PlayerSettingLabel(
          playerBilingual(context, '当前行颜色', 'Current line colour'),
        ),
        PlayerColorSwatches(
          selectedHex: lyric.currentColorRaw,
          clearLabel: l10n.followCoverColor,
          onChanged: (hex) {
            if (hex.isEmpty) {
              notifier.setKeepCustomColors(false);
            } else {
              notifier.setCurrentColorHex(hex);
            }
          },
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(
          playerBilingual(context, '未播放行颜色', 'Unplayed line colour'),
        ),
        PlayerColorSwatches(
          selectedHex: lyric.dimColorRaw,
          clearLabel: l10n.followCoverColor,
          onChanged: notifier.setDimColorHex,
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(
          playerBilingual(context, '歌词发光颜色', 'Lyric glow colour'),
        ),
        PlayerColorSwatches(
          selectedHex: lyric.glowColorRaw,
          clearLabel: l10n.followCoverColor,
          onChanged: notifier.setGlowColorHex,
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(playerBilingual(context, '渐变起始色', 'Gradient start')),
        PlayerColorSwatches(
          selectedHex: lyric.gradStartRaw,
          clearLabel: l10n.followCoverColor,
          onChanged: notifier.setGradStartHex,
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(playerBilingual(context, '渐变结束色', 'Gradient end')),
        PlayerColorSwatches(
          selectedHex: lyric.gradEndRaw,
          clearLabel: l10n.followCoverColor,
          onChanged: notifier.setGradEndHex,
        ),
        const SizedBox(height: 4),
        PlayerSettingSlider(
          title: playerBilingual(context, '歌词发光', 'Lyric glow'),
          value: lyric.glowLevel.toDouble(),
          min: 0,
          max: 5,
          step: 1,
          valueText: _glowName(context, lyric.glowLevel),
          onChanged: (value) => notifier.setGlowLevel(value.round()),
        ),
        const PlayerSettingDivider(),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PlayerSettingActionButton(
              label: l10n.lyricDefaultColors,
              onTap: notifier.resetLyricColors,
            ),
            PlayerSettingActionButton(
              label: l10n.lyricDefaultGradient,
              onTap: notifier.resetLyricGradient,
            ),
          ],
        ),
        const SizedBox(height: 4),
        PlayerSettingActionButton(
          label: l10n.lyricDefaults,
          icon: Icons.restart_alt_rounded,
          expanded: true,
          onTap: notifier.resetAllLyrics,
        ),
        const SizedBox(height: 6),
        Text(
          playerBilingual(
            context,
            '歌词背景与颜色会实时显示在播放页的歌词弹层中（封面页预览歌词按封面文字颜色显示）。',
            'Lyric background and colours update the lyrics sheet immediately; the cover-page preview uses the cover text colours.',
          ),
          style: GlassFont.of(
            context,
            11.5,
            GlassFontWeight.regular,
            color: tokens.secondary,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  // MARK: - 布局

  Widget _layoutCard(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    PlayerPrefs p,
  ) {
    final playerNotifier = ref.read(playerPrefsProvider.notifier);
    final lyricNotifier = ref.read(lyricPrefsProvider.notifier);
    return PlayerSettingCard(
      title: l10n.customLayout,
      children: [
        if (p.skin == PlayerSkin.vinyl)
          Text(
            playerBilingual(
              context,
              '黑胶皮肤没有经典布局编辑器；切换到「经典封面」或 Apple Music 后即可拖动编辑。',
              'The vinyl skin has no layout editor; switch to Classic cover or Apple Music to drag-edit components.',
            ),
            style: GlassFont.of(
              context,
              11.5,
              GlassFontWeight.regular,
              color: context.glass.secondary,
              height: 1.35,
            ),
          )
        else
          PlayerSettingToggle(
            title: l10n.playerCustomLayout,
            caption: l10n.customLayoutHint,
            value: p.layoutMode,
            onChanged: (value) {
              playerNotifier.setLayoutMode(value);
              if (value) Navigator.of(context).maybePop();
            },
          ),
        if (p.skin == PlayerSkin.classic)
          PlayerSettingToggle(
            title: l10n.showBottomIndicator,
            caption: playerBilingual(
              context,
              '关闭后隐藏指示线，仍可上滑呼出评论区',
              'Hide the bottom indicator; swipe up still opens comments',
            ),
            value: p.showBottomIndicator,
            onChanged: playerNotifier.setShowBottomIndicator,
          ),
        const PlayerSettingDivider(),
        PlayerSettingActionButton(
          label: l10n.lyricDefaults,
          icon: Icons.restart_alt_rounded,
          expanded: true,
          onTap: lyricNotifier.resetLyricLayout,
        ),
      ],
    );
  }

  // MARK: - 封面

  Widget _coverCard(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    PlayerPrefs p,
    LyricPrefs lyric,
  ) {
    final playerNotifier = ref.read(playerPrefsProvider.notifier);
    final lyricNotifier = ref.read(lyricPrefsProvider.notifier);
    return PlayerSettingCard(
      title: playerBilingual(context, '封面', 'Cover'),
      children: [
        PlayerSettingToggle(
          title: l10n.circularCover,
          caption: playerBilingual(
            context,
            '播放器封面与歌词页左上角封面显示为圆形',
            'Show the player cover and lyrics-page cover as circles',
          ),
          value: p.circularCover,
          onChanged: playerNotifier.setCircularCover,
        ),
        PlayerSettingToggle(
          title: l10n.circularCoverSpin,
          caption: playerBilingual(
            context,
            '开启后播放时封面自动匀速旋转',
            'Spin the cover while playing',
          ),
          value: p.circularCoverSpin,
          onChanged: playerNotifier.setCircularCoverSpin,
        ),
        const PlayerSettingDivider(),
        PlayerSettingLabel(l10n.coverTextColor),
        PlayerSettingLabel(
          playerBilingual(context, '歌名颜色', 'Song title colour'),
        ),
        PlayerColorSwatches(
          selectedHex: lyric.coverTitleColorHex,
          clearLabel: l10n.followCoverColor,
          onChanged: lyricNotifier.setCoverTitleColorHex,
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(playerBilingual(context, '歌手颜色', 'Artist colour')),
        PlayerColorSwatches(
          selectedHex: lyric.coverArtistColorHex,
          clearLabel: l10n.followCoverColor,
          onChanged: lyricNotifier.setCoverArtistColorHex,
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(
          playerBilingual(context, '预览歌词颜色', 'Preview lyric colour'),
        ),
        PlayerColorSwatches(
          selectedHex: lyric.coverPreviewLyricColorHex,
          clearLabel: l10n.followCoverColor,
          onChanged: lyricNotifier.setCoverPreviewLyricColorHex,
        ),
        const SizedBox(height: 8),
        PlayerSettingLabel(
          playerBilingual(context, '预览未播放颜色', 'Preview unplayed colour'),
        ),
        PlayerColorSwatches(
          selectedHex: lyric.coverPreviewDimColorHex,
          clearLabel: l10n.followCoverColor,
          onChanged: lyricNotifier.setCoverPreviewDimColorHex,
        ),
        const PlayerSettingDivider(),
        PlayerSettingToggle(
          title: l10n.textGradient,
          value: lyric.coverTextGradient,
          onChanged: lyricNotifier.setCoverTextGradient,
        ),
        PlayerSettingToggle(
          title: l10n.textHighlight,
          value: lyric.coverTextHighlight,
          onChanged: lyricNotifier.setCoverTextHighlight,
        ),
        if (lyric.coverTextHighlight)
          PlayerSettingSlider(
            title: playerBilingual(context, '高光强度', 'Highlight strength'),
            value: lyric.coverTextHighlightIntensity,
            min: 0.2,
            max: 2.0,
            step: 0.05,
            valueText: '${(lyric.coverTextHighlightIntensity * 100).round()}%',
            onChanged: lyricNotifier.setCoverTextHighlightIntensity,
          ),
        const SizedBox(height: 4),
        PlayerSettingActionButton(
          label: l10n.coverTextDefaults,
          icon: Icons.restart_alt_rounded,
          expanded: true,
          onTap: lyricNotifier.resetCoverTextDefaults,
        ),
      ],
    );
  }

  Future<void> _pickLyricBackground(BuildContext context, WidgetRef ref) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 86,
      );
      if (picked == null) return;
      final directory = await getApplicationDocumentsDirectory();
      final target = File(
        '${directory.path}${Platform.pathSeparator}lyric-background.jpg',
      );
      await target.writeAsBytes(await picked.readAsBytes(), flush: true);
      if (!context.mounted) return;
      ref.read(lyricPrefsProvider.notifier).setBackgroundImage(target.path);
    } catch (_) {
      if (!context.mounted) return;
      showGlassToast(
        context,
        playerBilingual(context, '无法选择图片', 'Could not pick an image'),
      );
    }
  }

  void _clearLyricBackground(WidgetRef ref) {
    ref.read(lyricPrefsProvider.notifier).setBackgroundImage('');
  }

  String _lyricOffsetText(BuildContext context, double offset) {
    if (offset.abs() < 0.001) {
      return playerBilingual(context, '同步', 'Synced');
    }
    final magnitude = offset.abs().toStringAsFixed(1);
    return offset > 0
        ? '${playerBilingual(context, '提前', 'Earlier')} ${magnitude}s'
        : '${playerBilingual(context, '延后', 'Later')} ${magnitude}s';
  }

  String _glowName(BuildContext context, int level) {
    switch (level) {
      case 0:
        return playerBilingual(context, '关闭', 'Off');
      case 1:
        return playerBilingual(context, '柔和', 'Soft');
      case 2:
        return playerBilingual(context, '标准', 'Standard');
      case 3:
        return playerBilingual(context, '强烈', 'Strong');
      case 4:
        return playerBilingual(context, '明亮', 'Bright');
      default:
        return playerBilingual(context, '极亮', 'Brightest');
    }
  }
}

class _ProgressStyleGrid extends ConsumerWidget {
  const _ProgressStyleGrid({required this.selected});

  final PlayerProgressStyle selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.glass;
    final items = [
      (
        style: PlayerProgressStyle.flow,
        icon: Icons.flare_rounded,
        label: playerBilingual(context, '流光', 'Flow'),
      ),
      (
        style: PlayerProgressStyle.glow,
        icon: Icons.wb_sunny_outlined,
        label: playerBilingual(context, '辉光', 'Glow'),
      ),
      (
        style: PlayerProgressStyle.aurora,
        icon: Icons.auto_awesome_rounded,
        label: playerBilingual(context, '极光', 'Aurora'),
      ),
      (
        style: PlayerProgressStyle.wave,
        icon: Icons.waves_rounded,
        label: playerBilingual(context, '波浪', 'Wave'),
      ),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: GlassPressable(
              scale: 0.95,
              onTap: () => ref
                  .read(playerPrefsProvider.notifier)
                  .setProgressStyle(items[i].style),
              child: GlassPane(
                borderRadius: BorderRadius.circular(12),
                fill: items[i].style == selected
                    ? tokens.accent.withValues(alpha: 0.16)
                    : tokens.label.withValues(alpha: 0.05),
                stroke: items[i].style == selected
                    ? tokens.accent.withValues(alpha: 0.5)
                    : Colors.transparent,
                strokeWidth: 1,
                shadows: const [],
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      items[i].icon,
                      size: 18,
                      color: items[i].style == selected
                          ? tokens.accent
                          : tokens.label,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      items[i].label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(
                        context,
                        11,
                        GlassFontWeight.medium,
                        color: items[i].style == selected
                            ? tokens.accent
                            : tokens.label,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
