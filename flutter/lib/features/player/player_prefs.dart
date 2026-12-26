import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';

/// 播放器风格（iOS `GlassCoverPlayerStyle` rawValue）。
enum PlayerSkin {
  classic('classic'),
  appleMusic('appleMusic'),
  vinyl('vinyl');

  const PlayerSkin(this.storageValue);

  final String storageValue;

  static PlayerSkin fromStorage(String? raw) {
    for (final style in PlayerSkin.values) {
      if (style.storageValue == raw) return style;
    }
    return PlayerSkin.classic;
  }
}

/// 播放器按钮样式（iOS `GlassPlayerButtonStyle`）。
enum PlayerButtonStyle {
  glass('glass'),
  appleMusic('appleMusic');

  const PlayerButtonStyle(this.storageValue);

  final String storageValue;

  static PlayerButtonStyle fromStorage(String? raw) {
    for (final style in PlayerButtonStyle.values) {
      if (style.storageValue == raw) return style;
    }
    return PlayerButtonStyle.glass;
  }
}

/// 进度条样式（iOS `glass.progressBarStyle`：0 流光 / 1 辉光 / 2 极光 / 3 波浪）。
enum PlayerProgressStyle {
  flow(0),
  glow(1),
  aurora(2),
  wave(3);

  const PlayerProgressStyle(this.id);

  final int id;

  static PlayerProgressStyle fromId(int? raw) {
    for (final style in PlayerProgressStyle.values) {
      if (style.id == raw) return style;
    }
    return PlayerProgressStyle.wave;
  }
}

/// 背景浮尘（iOS `GlassPlayerDustMode`）。
enum PlayerDustMode {
  off('off'),
  snow('snow');

  const PlayerDustMode(this.storageValue);

  final String storageValue;

  static PlayerDustMode fromStorage(String? raw) {
    for (final mode in PlayerDustMode.values) {
      if (mode.storageValue == raw) return mode;
    }
    return PlayerDustMode.off;
  }
}

/// 歌词对齐样式（iOS `glass.lyricAlignRaw`）。
enum LyricAlignMode {
  center('center'),
  left('left');

  const LyricAlignMode(this.storageValue);

  final String storageValue;

  static LyricAlignMode fromStorage(String? raw) {
    for (final mode in LyricAlignMode.values) {
      if (mode.storageValue == raw) return mode;
    }
    return LyricAlignMode.center;
  }
}

/// 歌词界面背景（默认跟随封面；Android 额外提供纯色 / 图片）。
enum LyricBackgroundMode {
  cover('cover'),
  defaultColors('defaultColors'),
  gradient('gradient'),
  solid('solid'),
  image('image');

  const LyricBackgroundMode(this.storageValue);

  final String storageValue;

  static LyricBackgroundMode fromStorage(String? raw) {
    for (final mode in LyricBackgroundMode.values) {
      if (mode.storageValue == raw) return mode;
    }
    return LyricBackgroundMode.cover;
  }
}

/// 播放器偏好持久化键。除注明外均沿用 iOS `Theme.swift` / `PlayerView.swift` 的同名键。
abstract final class PlayerPrefKeys {
  static const playerStyle = 'glass.coverPlayerStyle';
  static const buttonStyle = 'glass.playerButtonStyle';
  static const circularCover = 'glass.circularCover';
  static const circularCoverSpin = 'glass.circularCoverSpin';
  static const lyricPreview = 'glass.appleMusic.showLyricPreview';
  static const controlsUseCoverColor = 'glass.playerControlsUseCoverColor';
  static const mainIconColorHex = 'glass.playerMainIconColorHex';
  static const secondaryIconColorHex = 'glass.playerSecondaryIconColorHex';
  static const primaryButtonColorHex = 'glass.playerPrimaryButtonColorHex';
  static const progressStyle = 'glass.progressBarStyle';
  static const progressAccentHex = 'glass.progressAccentHex';
  static const dustMode = 'glass.playerDustMode';
  static const dustDensity = 'glass.playerDustDensity';
  static const dustSize = 'glass.playerDustSize';
  static const breath = 'glass.playerBreath';
  static const djGlow = 'glass.djVisual';
  static const djGlowIntensity = 'glass.djVisualIntensity';
  static const swipeToSwitch = 'glass.swipeSwitchSong';
  static const preloadNext = 'glass.playback.preloadNext';
  static const autoSkipOnFailure = 'glass.playback.autoSkipOnFailure';
  static const showVolumeBar = 'glass.appleMusic.showVolume';
  static const applePrimaryHex = 'glass.appleMusic.primaryHex';
  static const appleSecondaryHex = 'glass.appleMusic.secondaryHex';
  static const appleAccentHex = 'glass.appleMusic.accentHex';
  static const appleVolumeHex = 'glass.appleMusic.volumeHex';
  static const appleHiddenParts = 'glass.appleMusic.hiddenParts';
  static const appleSyncWallpaper = 'glass.appleMusic.syncWallpaper';
  static const appleWallpaperBlur = 'glass.appleMusic.wallpaperBlur';
  static const layoutMode = 'glass.playerLayoutMode';
  static const layoutPart = 'glass.playerLayoutSelectedPart';
  static const showBottomIndicator = 'glass.deckGrabberEnabled';
  static const otherAudio = 'glass.audio.mixothers.v1';
  static const backgroundPlay = 'glass.player.backgroundPlayback';
  static const backgroundKeepAlive = 'glass.keepAlive';
  static const showVipBadge = 'glass.showSongVIPBadge';
}

/// 歌词 / 封面文字偏好持久化键。
abstract final class LyricPrefKeys {
  static const fontSize = 'glass.lyricFontSize';
  static const lineSpacing = 'glass.lyricSpacing';
  static const offset = 'glass.lyricOffset';
  static const alignment = 'glass.lyricAlignRaw';
  static const translation = 'glass.lyricTranslation';
  static const keepCustomColors = 'glass.lyricGradMode';
  static const currentColor = 'glass.lyricColor';
  static const dimColor = 'glass.lyricDimColor';
  static const glowColor = 'glass.lyricGlowColorRaw';
  static const gradStart = 'glass.lyricGradStart';
  static const gradEnd = 'glass.lyricGradEnd';
  static const glowLevel = 'glass.lyricGlow';
  static const blurStart = 'glass.lyricBlurStart';
  static const blurAmount = 'glass.lyricBlurAmount';
  static const tilt = 'glass.lyricTilt';
  static const tiltY = 'glass.lyricTiltY';
  static const backgroundMode = 'glass.lyricBackground.mode';
  static const backgroundImage = 'glass.lyricBackground.image';
  static const backgroundBlur = 'glass.lyricBackground.blur';
  static const syncCover = 'glass.lyricBackground.syncCover';
  static const backgroundColor = 'glass.lyricBackground.color';
  static const offsetX = 'glass.lyricOffsetX';
  static const anchorY = 'glass.lyricAnchorY';
  static const scale = 'glass.lyricScale';
  static const coverTitleColor = 'glass.albumTitleColorHex';
  static const coverArtistColor = 'glass.albumArtistColorHex';
  static const coverPreviewLyricColor = 'glass.albumPreviewLyricColorHex';
  static const coverPreviewDimColor = 'glass.albumPreviewDimColorHex';
  static const coverTextGradient = 'glass.albumTextGradient';
  static const coverTextHighlight = 'glass.albumTextGlow';
  static const coverTextHighlightIntensity = 'glass.albumTextGlowIntensity';
}

/// 解析 `#RRGGBB`（iOS `Color(hex:)` 等价实现）。非 hex 返回 null。
Color? playerColorFromHex(String? raw) {
  if (raw == null) return null;
  final text = raw.trim();
  if (text.length != 7 || !text.startsWith('#')) return null;
  final value = int.tryParse(text.substring(1), radix: 16);
  if (value == null) return null;
  return Color(0xFF000000 | value);
}

/// 颜色 → `#RRGGBB`。
String playerColorToHex(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// 设置面板 / 编辑器使用的颜色预设（不依赖系统取色器，iOS 同为色盘预设）。
class PlayerColorChoice {
  const PlayerColorChoice(this.hex, this.name);

  final String hex;
  final String name;

  Color get color => playerColorFromHex(hex) ?? Colors.white;
}

const List<PlayerColorChoice> playerColorPresets = [
  PlayerColorChoice('#FFFFFF', 'white'),
  PlayerColorChoice('#F2F2F7', 'light'),
  PlayerColorChoice('#8E8E93', 'grey'),
  PlayerColorChoice('#1C1C1E', 'black'),
  PlayerColorChoice('#FF475C', 'red'),
  PlayerColorChoice('#FF9F0A', 'orange'),
  PlayerColorChoice('#FFD60A', 'yellow'),
  PlayerColorChoice('#30D158', 'green'),
  PlayerColorChoice('#64D2FF', 'cyan'),
  PlayerColorChoice('#0A84FF', 'blue'),
  PlayerColorChoice('#5E5CE6', 'indigo'),
  PlayerColorChoice('#BF5AF2', 'purple'),
  PlayerColorChoice('#FF6B9D', 'pink'),
  PlayerColorChoice('#F5A623', 'amber'),
];

/// 播放器控制色：在封面取色 / 自定义颜色 / 全局主题色之间解析（对齐 iOS `PlayerView`）。
class PlayerControlColors {
  const PlayerControlColors({
    required this.text,
    required this.secondary,
    required this.accent,
  });

  final Color text;
  final Color secondary;
  final Color accent;

  factory PlayerControlColors.resolve({
    required CoverPalette palette,
    required GlassThemeColors tokens,
    required PlayerPrefs prefs,
  }) {
    final accent =
        playerColorFromHex(prefs.primaryButtonColorHex) ??
        (prefs.controlsUseCoverColor ? palette.accent : tokens.highlight);
    return PlayerControlColors(
      text: playerColorFromHex(prefs.mainIconColorHex) ?? palette.text,
      secondary:
          playerColorFromHex(prefs.secondaryIconColorHex) ?? palette.secondary,
      accent: accent,
    );
  }

  /// 进度条颜色：自定义优先，其次跟随控件强调色。
  Color progressColor(PlayerPrefs prefs) {
    return playerColorFromHex(prefs.progressAccentHex) ?? accent;
  }
}

/// Apple Music 皮肤颜色（iOS `glass.appleMusic.*Hex`）。
class AppleMusicColors {
  const AppleMusicColors({
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.volume,
  });

  final Color primary;
  final Color secondary;
  final Color accent;
  final Color volume;

  factory AppleMusicColors.resolve(PlayerPrefs prefs) {
    final primary = playerColorFromHex(prefs.applePrimaryHex) ?? Colors.white;
    final secondary =
        playerColorFromHex(prefs.appleSecondaryHex) ??
        Colors.white.withValues(alpha: 0.58);
    final accent =
        playerColorFromHex(prefs.appleAccentHex) ?? const Color(0xFFFF475C);
    final volume = playerColorFromHex(prefs.appleVolumeHex) ?? primary;
    return AppleMusicColors(
      primary: primary,
      secondary: secondary,
      accent: accent,
      volume: volume,
    );
  }
}

double _readDouble(SharedPreferences prefs, String key, double fallback) {
  final value = prefs.get(key);
  if (value is num) return value.toDouble();
  return fallback;
}

int _readInt(SharedPreferences prefs, String key, int fallback) {
  final value = prefs.get(key);
  if (value is int) return value;
  if (value is double) return value.round();
  return fallback;
}

String _readString(SharedPreferences prefs, String key, String fallback) {
  final value = prefs.get(key);
  return value is String ? value : fallback;
}

bool _readBool(SharedPreferences prefs, String key, bool fallback) {
  final value = prefs.get(key);
  return value is bool ? value : fallback;
}

/// 播放器外观 / 行为偏好（不可变；通过 [PlayerPrefsNotifier] 修改并持久化）。
class PlayerPrefs {
  const PlayerPrefs({
    this.skin = PlayerSkin.classic,
    this.buttonStyle = PlayerButtonStyle.glass,
    this.circularCover = true,
    this.circularCoverSpin = true,
    this.lyricPreview = true,
    this.controlsUseCoverColor = true,
    this.mainIconColorHex = '',
    this.secondaryIconColorHex = '',
    this.primaryButtonColorHex = '',
    this.progressStyle = PlayerProgressStyle.wave,
    this.progressAccentHex = '',
    this.dustMode = PlayerDustMode.off,
    this.dustDensity = 1.0,
    this.dustSize = 1.0,
    this.breath = 0.6,
    this.djGlow = false,
    this.djGlowIntensity = 0.8,
    this.swipeToSwitch = true,
    this.preloadNext = true,
    this.autoSkipOnFailure = true,
    this.showVolumeBar = false,
    this.applePrimaryHex = '',
    this.appleSecondaryHex = '',
    this.appleAccentHex = '',
    this.appleVolumeHex = '',
    this.appleHiddenParts = const {},
    this.appleSyncWallpaper = false,
    this.appleWallpaperBlur = 14.0,
    this.layoutMode = false,
    this.layoutPartId = '进度条',
    this.showBottomIndicator = true,
    this.otherAudio = false,
    this.backgroundPlay = true,
    this.backgroundKeepAlive = false,
    this.showVipBadge = true,
  });

  final PlayerSkin skin;
  final PlayerButtonStyle buttonStyle;
  final bool circularCover;
  final bool circularCoverSpin;
  final bool lyricPreview;
  final bool controlsUseCoverColor;
  final String mainIconColorHex;
  final String secondaryIconColorHex;
  final String primaryButtonColorHex;
  final PlayerProgressStyle progressStyle;
  final String progressAccentHex;
  final PlayerDustMode dustMode;
  final double dustDensity;
  final double dustSize;
  final double breath;
  final bool djGlow;
  final double djGlowIntensity;
  final bool swipeToSwitch;
  final bool preloadNext;
  final bool autoSkipOnFailure;
  final bool showVolumeBar;
  final String applePrimaryHex;
  final String appleSecondaryHex;
  final String appleAccentHex;
  final String appleVolumeHex;

  /// Apple Music 实时布局中隐藏的组件（`AppleMusicLayoutPart.name` 集合）。
  final Set<String> appleHiddenParts;
  final bool appleSyncWallpaper;
  final double appleWallpaperBlur;
  final bool layoutMode;
  final String layoutPartId;
  final bool showBottomIndicator;
  final bool otherAudio;
  final bool backgroundPlay;
  final bool backgroundKeepAlive;
  final bool showVipBadge;

  PlayerPrefs copyWith({
    PlayerSkin? skin,
    PlayerButtonStyle? buttonStyle,
    bool? circularCover,
    bool? circularCoverSpin,
    bool? lyricPreview,
    bool? controlsUseCoverColor,
    String? mainIconColorHex,
    String? secondaryIconColorHex,
    String? primaryButtonColorHex,
    PlayerProgressStyle? progressStyle,
    String? progressAccentHex,
    PlayerDustMode? dustMode,
    double? dustDensity,
    double? dustSize,
    double? breath,
    bool? djGlow,
    double? djGlowIntensity,
    bool? swipeToSwitch,
    bool? preloadNext,
    bool? autoSkipOnFailure,
    bool? showVolumeBar,
    String? applePrimaryHex,
    String? appleSecondaryHex,
    String? appleAccentHex,
    String? appleVolumeHex,
    Set<String>? appleHiddenParts,
    bool? appleSyncWallpaper,
    double? appleWallpaperBlur,
    bool? layoutMode,
    String? layoutPartId,
    bool? showBottomIndicator,
    bool? otherAudio,
    bool? backgroundPlay,
    bool? backgroundKeepAlive,
    bool? showVipBadge,
  }) {
    return PlayerPrefs(
      skin: skin ?? this.skin,
      buttonStyle: buttonStyle ?? this.buttonStyle,
      circularCover: circularCover ?? this.circularCover,
      circularCoverSpin: circularCoverSpin ?? this.circularCoverSpin,
      lyricPreview: lyricPreview ?? this.lyricPreview,
      controlsUseCoverColor:
          controlsUseCoverColor ?? this.controlsUseCoverColor,
      mainIconColorHex: mainIconColorHex ?? this.mainIconColorHex,
      secondaryIconColorHex:
          secondaryIconColorHex ?? this.secondaryIconColorHex,
      primaryButtonColorHex:
          primaryButtonColorHex ?? this.primaryButtonColorHex,
      progressStyle: progressStyle ?? this.progressStyle,
      progressAccentHex: progressAccentHex ?? this.progressAccentHex,
      dustMode: dustMode ?? this.dustMode,
      dustDensity: dustDensity ?? this.dustDensity,
      dustSize: dustSize ?? this.dustSize,
      breath: breath ?? this.breath,
      djGlow: djGlow ?? this.djGlow,
      djGlowIntensity: djGlowIntensity ?? this.djGlowIntensity,
      swipeToSwitch: swipeToSwitch ?? this.swipeToSwitch,
      preloadNext: preloadNext ?? this.preloadNext,
      autoSkipOnFailure: autoSkipOnFailure ?? this.autoSkipOnFailure,
      showVolumeBar: showVolumeBar ?? this.showVolumeBar,
      applePrimaryHex: applePrimaryHex ?? this.applePrimaryHex,
      appleSecondaryHex: appleSecondaryHex ?? this.appleSecondaryHex,
      appleAccentHex: appleAccentHex ?? this.appleAccentHex,
      appleVolumeHex: appleVolumeHex ?? this.appleVolumeHex,
      appleHiddenParts: appleHiddenParts ?? this.appleHiddenParts,
      appleSyncWallpaper: appleSyncWallpaper ?? this.appleSyncWallpaper,
      appleWallpaperBlur: appleWallpaperBlur ?? this.appleWallpaperBlur,
      layoutMode: layoutMode ?? this.layoutMode,
      layoutPartId: layoutPartId ?? this.layoutPartId,
      showBottomIndicator: showBottomIndicator ?? this.showBottomIndicator,
      otherAudio: otherAudio ?? this.otherAudio,
      backgroundPlay: backgroundPlay ?? this.backgroundPlay,
      backgroundKeepAlive: backgroundKeepAlive ?? this.backgroundKeepAlive,
      showVipBadge: showVipBadge ?? this.showVipBadge,
    );
  }
}

final playerPrefsProvider = NotifierProvider<PlayerPrefsNotifier, PlayerPrefs>(
  PlayerPrefsNotifier.new,
);

class PlayerPrefsNotifier extends Notifier<PlayerPrefs> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  PlayerPrefs build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return PlayerPrefs(
      skin: PlayerSkin.fromStorage(
        _readString(prefs, PlayerPrefKeys.playerStyle, ''),
      ),
      buttonStyle: PlayerButtonStyle.fromStorage(
        _readString(prefs, PlayerPrefKeys.buttonStyle, ''),
      ),
      circularCover: _readBool(prefs, PlayerPrefKeys.circularCover, true),
      circularCoverSpin: _readBool(
        prefs,
        PlayerPrefKeys.circularCoverSpin,
        true,
      ),
      lyricPreview: _readBool(prefs, PlayerPrefKeys.lyricPreview, true),
      controlsUseCoverColor: _readBool(
        prefs,
        PlayerPrefKeys.controlsUseCoverColor,
        true,
      ),
      mainIconColorHex: _readString(prefs, PlayerPrefKeys.mainIconColorHex, ''),
      secondaryIconColorHex: _readString(
        prefs,
        PlayerPrefKeys.secondaryIconColorHex,
        '',
      ),
      primaryButtonColorHex: _readString(
        prefs,
        PlayerPrefKeys.primaryButtonColorHex,
        '',
      ),
      progressStyle: PlayerProgressStyle.fromId(
        _readInt(prefs, PlayerPrefKeys.progressStyle, 3),
      ),
      progressAccentHex: _readString(
        prefs,
        PlayerPrefKeys.progressAccentHex,
        '',
      ),
      dustMode: PlayerDustMode.fromStorage(
        _readString(prefs, PlayerPrefKeys.dustMode, ''),
      ),
      dustDensity: _readDouble(prefs, PlayerPrefKeys.dustDensity, 1.0),
      dustSize: _readDouble(prefs, PlayerPrefKeys.dustSize, 1.0),
      breath: _readDouble(prefs, PlayerPrefKeys.breath, 0.6),
      djGlow: _readBool(prefs, PlayerPrefKeys.djGlow, false),
      djGlowIntensity: _readDouble(prefs, PlayerPrefKeys.djGlowIntensity, 0.8),
      swipeToSwitch: _readBool(prefs, PlayerPrefKeys.swipeToSwitch, true),
      preloadNext: _readBool(prefs, PlayerPrefKeys.preloadNext, true),
      autoSkipOnFailure: _readBool(
        prefs,
        PlayerPrefKeys.autoSkipOnFailure,
        true,
      ),
      showVolumeBar: _readBool(prefs, PlayerPrefKeys.showVolumeBar, false),
      applePrimaryHex: _readString(prefs, PlayerPrefKeys.applePrimaryHex, ''),
      appleSecondaryHex: _readString(
        prefs,
        PlayerPrefKeys.appleSecondaryHex,
        '',
      ),
      appleAccentHex: _readString(prefs, PlayerPrefKeys.appleAccentHex, ''),
      appleVolumeHex: _readString(prefs, PlayerPrefKeys.appleVolumeHex, ''),
      appleHiddenParts:
          (prefs.getStringList(PlayerPrefKeys.appleHiddenParts) ?? const [])
              .toSet(),
      appleSyncWallpaper: _readBool(
        prefs,
        PlayerPrefKeys.appleSyncWallpaper,
        false,
      ),
      appleWallpaperBlur: _readDouble(
        prefs,
        PlayerPrefKeys.appleWallpaperBlur,
        14.0,
      ),
      layoutMode: _readBool(prefs, PlayerPrefKeys.layoutMode, false),
      layoutPartId: _readString(prefs, PlayerPrefKeys.layoutPart, '进度条'),
      showBottomIndicator: _readBool(
        prefs,
        PlayerPrefKeys.showBottomIndicator,
        true,
      ),
      otherAudio: _readBool(prefs, PlayerPrefKeys.otherAudio, false),
      backgroundPlay: _readBool(prefs, PlayerPrefKeys.backgroundPlay, true),
      backgroundKeepAlive: _readBool(
        prefs,
        PlayerPrefKeys.backgroundKeepAlive,
        false,
      ),
      showVipBadge: _readBool(prefs, PlayerPrefKeys.showVipBadge, true),
    );
  }

  void setSkin(PlayerSkin skin) {
    state = state.copyWith(skin: skin);
    _prefs.setString(PlayerPrefKeys.playerStyle, skin.storageValue);
  }

  void setButtonStyle(PlayerButtonStyle style) {
    state = state.copyWith(buttonStyle: style);
    _prefs.setString(PlayerPrefKeys.buttonStyle, style.storageValue);
  }

  void setCircularCover(bool value) {
    state = state.copyWith(circularCover: value);
    _prefs.setBool(PlayerPrefKeys.circularCover, value);
  }

  void setCircularCoverSpin(bool value) {
    state = state.copyWith(circularCoverSpin: value);
    _prefs.setBool(PlayerPrefKeys.circularCoverSpin, value);
  }

  void setLyricPreview(bool value) {
    state = state.copyWith(lyricPreview: value);
    _prefs.setBool(PlayerPrefKeys.lyricPreview, value);
  }

  void setControlsUseCoverColor(bool value) {
    state = state.copyWith(controlsUseCoverColor: value);
    _prefs.setBool(PlayerPrefKeys.controlsUseCoverColor, value);
  }

  void setMainIconColorHex(String hex) {
    state = state.copyWith(mainIconColorHex: hex);
    _prefs.setString(PlayerPrefKeys.mainIconColorHex, hex);
  }

  void setSecondaryIconColorHex(String hex) {
    state = state.copyWith(secondaryIconColorHex: hex);
    _prefs.setString(PlayerPrefKeys.secondaryIconColorHex, hex);
  }

  void setPrimaryButtonColorHex(String hex) {
    state = state.copyWith(primaryButtonColorHex: hex);
    _prefs.setString(PlayerPrefKeys.primaryButtonColorHex, hex);
  }

  void resetControlColors() {
    state = state.copyWith(
      mainIconColorHex: '',
      secondaryIconColorHex: '',
      primaryButtonColorHex: '',
    );
    _prefs
      ..setString(PlayerPrefKeys.mainIconColorHex, '')
      ..setString(PlayerPrefKeys.secondaryIconColorHex, '')
      ..setString(PlayerPrefKeys.primaryButtonColorHex, '');
  }

  void setProgressStyle(PlayerProgressStyle style) {
    state = state.copyWith(progressStyle: style);
    _prefs.setInt(PlayerPrefKeys.progressStyle, style.id);
  }

  void setProgressAccentHex(String hex) {
    state = state.copyWith(progressAccentHex: hex);
    _prefs.setString(PlayerPrefKeys.progressAccentHex, hex);
  }

  void setDustMode(PlayerDustMode mode) {
    state = state.copyWith(dustMode: mode);
    _prefs.setString(PlayerPrefKeys.dustMode, mode.storageValue);
  }

  void setDustDensity(double value) {
    state = state.copyWith(dustDensity: value);
    _prefs.setDouble(PlayerPrefKeys.dustDensity, value);
  }

  void setDustSize(double value) {
    state = state.copyWith(dustSize: value);
    _prefs.setDouble(PlayerPrefKeys.dustSize, value);
  }

  void setBreath(double value) {
    state = state.copyWith(breath: value);
    _prefs.setDouble(PlayerPrefKeys.breath, value);
  }

  void setDjGlow(bool value) {
    state = state.copyWith(djGlow: value);
    _prefs.setBool(PlayerPrefKeys.djGlow, value);
  }

  void setDjGlowIntensity(double value) {
    state = state.copyWith(djGlowIntensity: value);
    _prefs.setDouble(PlayerPrefKeys.djGlowIntensity, value);
  }

  void setSwipeToSwitch(bool value) {
    state = state.copyWith(swipeToSwitch: value);
    _prefs.setBool(PlayerPrefKeys.swipeToSwitch, value);
  }

  void setPreloadNext(bool value) {
    state = state.copyWith(preloadNext: value);
    _prefs.setBool(PlayerPrefKeys.preloadNext, value);
  }

  void setAutoSkipOnFailure(bool value) {
    state = state.copyWith(autoSkipOnFailure: value);
    _prefs.setBool(PlayerPrefKeys.autoSkipOnFailure, value);
  }

  void setShowVolumeBar(bool value) {
    state = state.copyWith(showVolumeBar: value);
    _prefs.setBool(PlayerPrefKeys.showVolumeBar, value);
  }

  void setApplePrimaryHex(String hex) {
    state = state.copyWith(applePrimaryHex: hex);
    _prefs.setString(PlayerPrefKeys.applePrimaryHex, hex);
  }

  void setAppleSecondaryHex(String hex) {
    state = state.copyWith(appleSecondaryHex: hex);
    _prefs.setString(PlayerPrefKeys.appleSecondaryHex, hex);
  }

  void setAppleAccentHex(String hex) {
    state = state.copyWith(appleAccentHex: hex);
    _prefs.setString(PlayerPrefKeys.appleAccentHex, hex);
  }

  void setAppleVolumeHex(String hex) {
    state = state.copyWith(appleVolumeHex: hex);
    _prefs.setString(PlayerPrefKeys.appleVolumeHex, hex);
  }

  /// Apple Music 实时布局：显示 / 隐藏某个组件（`partId` 为 `AppleMusicLayoutPart.name`）。
  void setApplePartVisible(String partId, bool visible) {
    final next = {...state.appleHiddenParts};
    if (visible) {
      next.remove(partId);
    } else {
      next.add(partId);
    }
    state = state.copyWith(appleHiddenParts: Set.unmodifiable(next));
    _prefs.setStringList(
      PlayerPrefKeys.appleHiddenParts,
      next.toList()..sort(),
    );
  }

  void setAppleSyncWallpaper(bool value) {
    state = state.copyWith(appleSyncWallpaper: value);
    _prefs.setBool(PlayerPrefKeys.appleSyncWallpaper, value);
  }

  void setAppleWallpaperBlur(double value) {
    state = state.copyWith(appleWallpaperBlur: value);
    _prefs.setDouble(PlayerPrefKeys.appleWallpaperBlur, value);
  }

  /// Apple Music「恢复全部」：布局 + 颜色 + 音量条 / 歌词预览 / 壁纸同步。
  void resetAppleMusicSettings() {
    state = state.copyWith(
      applePrimaryHex: '',
      appleSecondaryHex: '',
      appleAccentHex: '',
      appleVolumeHex: '',
      appleHiddenParts: const {},
      showVolumeBar: false,
      lyricPreview: true,
      appleSyncWallpaper: false,
      appleWallpaperBlur: 14,
    );
    _prefs
      ..setString(PlayerPrefKeys.applePrimaryHex, '')
      ..setString(PlayerPrefKeys.appleSecondaryHex, '')
      ..setString(PlayerPrefKeys.appleAccentHex, '')
      ..setString(PlayerPrefKeys.appleVolumeHex, '')
      ..remove(PlayerPrefKeys.appleHiddenParts)
      ..setBool(PlayerPrefKeys.showVolumeBar, false)
      ..setBool(PlayerPrefKeys.lyricPreview, true)
      ..setBool(PlayerPrefKeys.appleSyncWallpaper, false)
      ..setDouble(PlayerPrefKeys.appleWallpaperBlur, 14);
  }

  void setLayoutMode(bool value) {
    state = state.copyWith(layoutMode: value);
    _prefs.setBool(PlayerPrefKeys.layoutMode, value);
  }

  void setLayoutPart(String partId) {
    state = state.copyWith(layoutPartId: partId);
    _prefs.setString(PlayerPrefKeys.layoutPart, partId);
  }

  void setShowBottomIndicator(bool value) {
    state = state.copyWith(showBottomIndicator: value);
    _prefs.setBool(PlayerPrefKeys.showBottomIndicator, value);
  }

  void setOtherAudio(bool value) {
    state = state.copyWith(otherAudio: value);
    _prefs.setBool(PlayerPrefKeys.otherAudio, value);
  }

  void setBackgroundPlay(bool value) {
    state = state.copyWith(backgroundPlay: value);
    _prefs.setBool(PlayerPrefKeys.backgroundPlay, value);
  }

  void setBackgroundKeepAlive(bool value) {
    state = state.copyWith(backgroundKeepAlive: value);
    _prefs.setBool(PlayerPrefKeys.backgroundKeepAlive, value);
  }

  void setShowVipBadge(bool value) {
    state = state.copyWith(showVipBadge: value);
    _prefs.setBool(PlayerPrefKeys.showVipBadge, value);
  }
}

/// 歌词排版 / 颜色 / 封面文字偏好。
class LyricPrefs {
  const LyricPrefs({
    this.fontSize = 17,
    this.lineSpacing = 24,
    this.offset = 0.0,
    this.alignment = LyricAlignMode.center,
    this.translation = true,
    this.keepCustomColors = false,
    this.currentColorRaw = '',
    this.dimColorRaw = '',
    this.glowColorRaw = '',
    this.gradStartRaw = '',
    this.gradEndRaw = '',
    this.glowLevel = 1,
    this.blurStart = 1,
    this.blurAmount = 1.1,
    this.tilt = 0,
    this.tiltY = 0,
    this.backgroundMode = LyricBackgroundMode.cover,
    this.backgroundImagePath = '',
    this.backgroundBlur = 12.0,
    this.syncCoverBackground = false,
    this.backgroundColorHex = '',
    this.offsetX = 0.0,
    this.anchorY = 0.0,
    this.scale = 1.0,
    this.coverTitleColorHex = '',
    this.coverArtistColorHex = '',
    this.coverPreviewLyricColorHex = '',
    this.coverPreviewDimColorHex = '',
    this.coverTextGradient = false,
    this.coverTextHighlight = false,
    this.coverTextHighlightIntensity = 1.0,
  });

  final int fontSize;
  final int lineSpacing;

  /// 歌词进度偏移（秒）：正数提前、负数延后（iOS `glass.lyricOffset`）。
  final double offset;
  final LyricAlignMode alignment;
  final bool translation;

  /// 是否保持自定义颜色（iOS `glass.lyricGradMode == 1`）。
  final bool keepCustomColors;
  final String currentColorRaw;
  final String dimColorRaw;
  final String glowColorRaw;
  final String gradStartRaw;
  final String gradEndRaw;
  final int glowLevel;
  final int blurStart;
  final double blurAmount;
  final int tilt;
  final int tiltY;
  final LyricBackgroundMode backgroundMode;
  final String backgroundImagePath;
  final double backgroundBlur;
  final bool syncCoverBackground;
  final String backgroundColorHex;

  /// 歌词整页的布局偏移（经典布局编辑器里的「歌词」组件）。
  final double offsetX;
  final double anchorY;
  final double scale;
  final String coverTitleColorHex;
  final String coverArtistColorHex;
  final String coverPreviewLyricColorHex;
  final String coverPreviewDimColorHex;
  final bool coverTextGradient;
  final bool coverTextHighlight;
  final double coverTextHighlightIntensity;

  LyricPrefs copyWith({
    int? fontSize,
    int? lineSpacing,
    double? offset,
    LyricAlignMode? alignment,
    bool? translation,
    bool? keepCustomColors,
    String? currentColorRaw,
    String? dimColorRaw,
    String? glowColorRaw,
    String? gradStartRaw,
    String? gradEndRaw,
    int? glowLevel,
    int? blurStart,
    double? blurAmount,
    int? tilt,
    int? tiltY,
    LyricBackgroundMode? backgroundMode,
    String? backgroundImagePath,
    double? backgroundBlur,
    bool? syncCoverBackground,
    String? backgroundColorHex,
    double? offsetX,
    double? anchorY,
    double? scale,
    String? coverTitleColorHex,
    String? coverArtistColorHex,
    String? coverPreviewLyricColorHex,
    String? coverPreviewDimColorHex,
    bool? coverTextGradient,
    bool? coverTextHighlight,
    double? coverTextHighlightIntensity,
  }) {
    return LyricPrefs(
      fontSize: fontSize ?? this.fontSize,
      lineSpacing: lineSpacing ?? this.lineSpacing,
      offset: offset ?? this.offset,
      alignment: alignment ?? this.alignment,
      translation: translation ?? this.translation,
      keepCustomColors: keepCustomColors ?? this.keepCustomColors,
      currentColorRaw: currentColorRaw ?? this.currentColorRaw,
      dimColorRaw: dimColorRaw ?? this.dimColorRaw,
      glowColorRaw: glowColorRaw ?? this.glowColorRaw,
      gradStartRaw: gradStartRaw ?? this.gradStartRaw,
      gradEndRaw: gradEndRaw ?? this.gradEndRaw,
      glowLevel: glowLevel ?? this.glowLevel,
      blurStart: blurStart ?? this.blurStart,
      blurAmount: blurAmount ?? this.blurAmount,
      tilt: tilt ?? this.tilt,
      tiltY: tiltY ?? this.tiltY,
      backgroundMode: backgroundMode ?? this.backgroundMode,
      backgroundImagePath: backgroundImagePath ?? this.backgroundImagePath,
      backgroundBlur: backgroundBlur ?? this.backgroundBlur,
      syncCoverBackground: syncCoverBackground ?? this.syncCoverBackground,
      backgroundColorHex: backgroundColorHex ?? this.backgroundColorHex,
      offsetX: offsetX ?? this.offsetX,
      anchorY: anchorY ?? this.anchorY,
      scale: scale ?? this.scale,
      coverTitleColorHex: coverTitleColorHex ?? this.coverTitleColorHex,
      coverArtistColorHex: coverArtistColorHex ?? this.coverArtistColorHex,
      coverPreviewLyricColorHex:
          coverPreviewLyricColorHex ?? this.coverPreviewLyricColorHex,
      coverPreviewDimColorHex:
          coverPreviewDimColorHex ?? this.coverPreviewDimColorHex,
      coverTextGradient: coverTextGradient ?? this.coverTextGradient,
      coverTextHighlight: coverTextHighlight ?? this.coverTextHighlight,
      coverTextHighlightIntensity:
          coverTextHighlightIntensity ?? this.coverTextHighlightIntensity,
    );
  }
}

final lyricPrefsProvider = NotifierProvider<LyricPrefsNotifier, LyricPrefs>(
  LyricPrefsNotifier.new,
);

class LyricPrefsNotifier extends Notifier<LyricPrefs> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  LyricPrefs build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final fontSize = _readInt(prefs, LyricPrefKeys.fontSize, 17);
    final spacing = _readInt(prefs, LyricPrefKeys.lineSpacing, 24);
    final offset = _readDouble(prefs, LyricPrefKeys.offset, 0);
    return LyricPrefs(
      fontSize: fontSize.clamp(12, 28),
      lineSpacing: spacing.clamp(14, 40),
      offset: offset.clamp(-10, 10).toDouble(),
      alignment: LyricAlignMode.fromStorage(
        _readString(prefs, LyricPrefKeys.alignment, ''),
      ),
      translation: _readBool(prefs, LyricPrefKeys.translation, true),
      keepCustomColors: _readInt(prefs, LyricPrefKeys.keepCustomColors, 0) == 1,
      currentColorRaw: _readString(prefs, LyricPrefKeys.currentColor, ''),
      dimColorRaw: _readString(prefs, LyricPrefKeys.dimColor, ''),
      glowColorRaw: _readString(prefs, LyricPrefKeys.glowColor, ''),
      gradStartRaw: _readString(prefs, LyricPrefKeys.gradStart, ''),
      gradEndRaw: _readString(prefs, LyricPrefKeys.gradEnd, ''),
      glowLevel: _readInt(prefs, LyricPrefKeys.glowLevel, 1).clamp(0, 5),
      blurStart: _readInt(prefs, LyricPrefKeys.blurStart, 1).clamp(0, 4),
      blurAmount: _readDouble(prefs, LyricPrefKeys.blurAmount, 1.1),
      tilt: _readInt(prefs, LyricPrefKeys.tilt, 0).clamp(0, 45),
      tiltY: _readInt(prefs, LyricPrefKeys.tiltY, 0).clamp(-45, 45),
      backgroundMode: LyricBackgroundMode.fromStorage(
        _readString(prefs, LyricPrefKeys.backgroundMode, ''),
      ),
      backgroundImagePath: _readString(
        prefs,
        LyricPrefKeys.backgroundImage,
        '',
      ),
      backgroundBlur: _readDouble(
        prefs,
        LyricPrefKeys.backgroundBlur,
        12.0,
      ).clamp(0, 30).toDouble(),
      syncCoverBackground: _readBool(prefs, LyricPrefKeys.syncCover, false),
      backgroundColorHex: _readString(prefs, LyricPrefKeys.backgroundColor, ''),
      offsetX: _readDouble(prefs, LyricPrefKeys.offsetX, 0),
      anchorY: _readDouble(prefs, LyricPrefKeys.anchorY, 0),
      scale: _readDouble(prefs, LyricPrefKeys.scale, 1).clamp(0.3, 1.5),
      coverTitleColorHex: _readString(prefs, LyricPrefKeys.coverTitleColor, ''),
      coverArtistColorHex: _readString(
        prefs,
        LyricPrefKeys.coverArtistColor,
        '',
      ),
      coverPreviewLyricColorHex: _readString(
        prefs,
        LyricPrefKeys.coverPreviewLyricColor,
        '',
      ),
      coverPreviewDimColorHex: _readString(
        prefs,
        LyricPrefKeys.coverPreviewDimColor,
        '',
      ),
      coverTextGradient: _readBool(
        prefs,
        LyricPrefKeys.coverTextGradient,
        false,
      ),
      coverTextHighlight: _readBool(
        prefs,
        LyricPrefKeys.coverTextHighlight,
        false,
      ),
      coverTextHighlightIntensity: _readDouble(
        prefs,
        LyricPrefKeys.coverTextHighlightIntensity,
        1.0,
      ).clamp(0.2, 2.0).toDouble(),
    );
  }

  void setFontSize(int value) {
    final clamped = value.clamp(12, 28);
    state = state.copyWith(fontSize: clamped);
    _prefs.setInt(LyricPrefKeys.fontSize, clamped);
  }

  void setLineSpacing(int value) {
    final clamped = value.clamp(14, 40);
    state = state.copyWith(lineSpacing: clamped);
    _prefs.setInt(LyricPrefKeys.lineSpacing, clamped);
  }

  void setOffset(double value) {
    final clamped = value.clamp(-10, 10).toDouble();
    state = state.copyWith(offset: clamped);
    _prefs.setDouble(LyricPrefKeys.offset, clamped);
  }

  void setAlignment(LyricAlignMode value) {
    state = state.copyWith(alignment: value);
    _prefs.setString(LyricPrefKeys.alignment, value.storageValue);
  }

  void setTranslation(bool value) {
    state = state.copyWith(translation: value);
    _prefs.setBool(LyricPrefKeys.translation, value);
  }

  void setKeepCustomColors(bool value) {
    state = state.copyWith(keepCustomColors: value);
    _prefs.setInt(LyricPrefKeys.keepCustomColors, value ? 1 : 0);
  }

  void setCurrentColorHex(String hex) {
    state = state.copyWith(currentColorRaw: hex, keepCustomColors: true);
    _prefs
      ..setString(LyricPrefKeys.currentColor, hex)
      ..setInt(LyricPrefKeys.keepCustomColors, 1);
  }

  void setDimColorHex(String hex) {
    state = state.copyWith(dimColorRaw: hex, keepCustomColors: true);
    _prefs
      ..setString(LyricPrefKeys.dimColor, hex)
      ..setInt(LyricPrefKeys.keepCustomColors, 1);
  }

  void setGlowColorHex(String hex) {
    state = state.copyWith(glowColorRaw: hex);
    _prefs.setString(LyricPrefKeys.glowColor, hex);
  }

  void setGradStartHex(String hex) {
    state = state.copyWith(gradStartRaw: hex, keepCustomColors: true);
    _prefs
      ..setString(LyricPrefKeys.gradStart, hex)
      ..setInt(LyricPrefKeys.keepCustomColors, 1);
  }

  void setGradEndHex(String hex) {
    state = state.copyWith(gradEndRaw: hex, keepCustomColors: true);
    _prefs
      ..setString(LyricPrefKeys.gradEnd, hex)
      ..setInt(LyricPrefKeys.keepCustomColors, 1);
  }

  void setGlowLevel(int value) {
    final clamped = value.clamp(0, 5);
    state = state.copyWith(glowLevel: clamped);
    _prefs.setInt(LyricPrefKeys.glowLevel, clamped);
  }

  void setBlurStart(int value) {
    final clamped = value.clamp(0, 4);
    state = state.copyWith(blurStart: clamped);
    _prefs.setInt(LyricPrefKeys.blurStart, clamped);
  }

  void setBlurAmount(double value) {
    state = state.copyWith(blurAmount: value);
    _prefs.setDouble(LyricPrefKeys.blurAmount, value);
  }

  void setTilt(int value) {
    state = state.copyWith(tilt: value.clamp(0, 45));
    _prefs.setInt(LyricPrefKeys.tilt, value.clamp(0, 45));
  }

  void setTiltY(int value) {
    state = state.copyWith(tiltY: value.clamp(-45, 45));
    _prefs.setInt(LyricPrefKeys.tiltY, value.clamp(-45, 45));
  }

  void setBackgroundMode(LyricBackgroundMode mode) {
    state = state.copyWith(backgroundMode: mode);
    _prefs.setString(LyricPrefKeys.backgroundMode, mode.storageValue);
  }

  void setBackgroundImage(String path) {
    state = state.copyWith(
      backgroundImagePath: path,
      backgroundMode: path.isEmpty
          ? LyricBackgroundMode.cover
          : LyricBackgroundMode.image,
    );
    _prefs
      ..setString(LyricPrefKeys.backgroundImage, path)
      ..setString(
        LyricPrefKeys.backgroundMode,
        (path.isEmpty ? LyricBackgroundMode.cover : LyricBackgroundMode.image)
            .storageValue,
      );
  }

  void setBackgroundBlur(double value) {
    final clamped = value.clamp(0, 30).toDouble();
    state = state.copyWith(backgroundBlur: clamped);
    _prefs.setDouble(LyricPrefKeys.backgroundBlur, clamped);
  }

  void setSyncCoverBackground(bool value) {
    state = state.copyWith(syncCoverBackground: value);
    _prefs.setBool(LyricPrefKeys.syncCover, value);
  }

  void setBackgroundColorHex(String hex) {
    state = state.copyWith(
      backgroundColorHex: hex,
      backgroundMode: hex.isEmpty
          ? state.backgroundMode
          : LyricBackgroundMode.solid,
    );
    _prefs.setString(LyricPrefKeys.backgroundColor, hex);
    if (hex.isNotEmpty) {
      _prefs.setString(
        LyricPrefKeys.backgroundMode,
        LyricBackgroundMode.solid.storageValue,
      );
    }
  }

  void setOffsetX(double value) {
    final clamped = value.clamp(-80, 80).toDouble();
    state = state.copyWith(offsetX: clamped);
    _prefs.setDouble(LyricPrefKeys.offsetX, clamped);
  }

  void setAnchorY(double value) {
    final clamped = value.clamp(-80, 80).toDouble();
    state = state.copyWith(anchorY: clamped);
    _prefs.setDouble(LyricPrefKeys.anchorY, clamped);
  }

  void setScale(double value) {
    final clamped = value.clamp(0.3, 1.5).toDouble();
    state = state.copyWith(scale: clamped);
    _prefs.setDouble(LyricPrefKeys.scale, clamped);
  }

  void resetLyricColors() {
    state = state.copyWith(
      currentColorRaw: '',
      dimColorRaw: '',
      glowColorRaw: '',
      keepCustomColors: false,
    );
    _prefs
      ..setString(LyricPrefKeys.currentColor, '')
      ..setString(LyricPrefKeys.dimColor, '')
      ..setString(LyricPrefKeys.glowColor, '')
      ..setInt(LyricPrefKeys.keepCustomColors, 0);
  }

  void resetLyricGradient() {
    state = state.copyWith(
      gradStartRaw: '',
      gradEndRaw: '',
      keepCustomColors: false,
    );
    _prefs
      ..setString(LyricPrefKeys.gradStart, '')
      ..setString(LyricPrefKeys.gradEnd, '')
      ..setInt(LyricPrefKeys.keepCustomColors, 0);
  }

  /// iOS「恢复歌词默认」：对齐居中、歌词偏移清零。
  void resetLyricLayout() {
    state = state.copyWith(
      alignment: LyricAlignMode.center,
      offsetX: 0,
      anchorY: 0,
      scale: 1,
    );
    _prefs
      ..setString(LyricPrefKeys.alignment, LyricAlignMode.center.storageValue)
      ..setDouble(LyricPrefKeys.offsetX, 0)
      ..setDouble(LyricPrefKeys.anchorY, 0)
      ..setDouble(LyricPrefKeys.scale, 1);
  }

  /// 完整恢复歌词默认（排版 + 颜色 + 背景）。
  void resetAllLyrics() {
    state = state.copyWith(
      fontSize: 17,
      lineSpacing: 24,
      offset: 0,
      alignment: LyricAlignMode.center,
      translation: true,
      keepCustomColors: false,
      currentColorRaw: '',
      dimColorRaw: '',
      glowColorRaw: '',
      gradStartRaw: '',
      gradEndRaw: '',
      glowLevel: 1,
      blurStart: 1,
      blurAmount: 1.1,
      tilt: 0,
      tiltY: 0,
      backgroundMode: LyricBackgroundMode.cover,
      backgroundImagePath: '',
      backgroundBlur: 12,
      syncCoverBackground: false,
      backgroundColorHex: '',
      offsetX: 0,
      anchorY: 0,
      scale: 1,
    );
    _prefs
      ..setInt(LyricPrefKeys.fontSize, 17)
      ..setInt(LyricPrefKeys.lineSpacing, 24)
      ..setDouble(LyricPrefKeys.offset, 0)
      ..setString(LyricPrefKeys.alignment, LyricAlignMode.center.storageValue)
      ..setBool(LyricPrefKeys.translation, true)
      ..setInt(LyricPrefKeys.keepCustomColors, 0)
      ..setString(LyricPrefKeys.currentColor, '')
      ..setString(LyricPrefKeys.dimColor, '')
      ..setString(LyricPrefKeys.glowColor, '')
      ..setString(LyricPrefKeys.gradStart, '')
      ..setString(LyricPrefKeys.gradEnd, '')
      ..setInt(LyricPrefKeys.glowLevel, 1)
      ..setInt(LyricPrefKeys.blurStart, 1)
      ..setDouble(LyricPrefKeys.blurAmount, 1.1)
      ..setInt(LyricPrefKeys.tilt, 0)
      ..setInt(LyricPrefKeys.tiltY, 0)
      ..setString(
        LyricPrefKeys.backgroundMode,
        LyricBackgroundMode.cover.storageValue,
      )
      ..setString(LyricPrefKeys.backgroundImage, '')
      ..setDouble(LyricPrefKeys.backgroundBlur, 12)
      ..setBool(LyricPrefKeys.syncCover, false)
      ..setString(LyricPrefKeys.backgroundColor, '')
      ..setDouble(LyricPrefKeys.offsetX, 0)
      ..setDouble(LyricPrefKeys.anchorY, 0)
      ..setDouble(LyricPrefKeys.scale, 1);
  }

  void setCoverTitleColorHex(String hex) {
    state = state.copyWith(coverTitleColorHex: hex);
    _prefs.setString(LyricPrefKeys.coverTitleColor, hex);
  }

  void setCoverArtistColorHex(String hex) {
    state = state.copyWith(coverArtistColorHex: hex);
    _prefs.setString(LyricPrefKeys.coverArtistColor, hex);
  }

  void setCoverPreviewLyricColorHex(String hex) {
    state = state.copyWith(coverPreviewLyricColorHex: hex);
    _prefs.setString(LyricPrefKeys.coverPreviewLyricColor, hex);
  }

  void setCoverPreviewDimColorHex(String hex) {
    state = state.copyWith(coverPreviewDimColorHex: hex);
    _prefs.setString(LyricPrefKeys.coverPreviewDimColor, hex);
  }

  void setCoverTextGradient(bool value) {
    state = state.copyWith(coverTextGradient: value);
    _prefs.setBool(LyricPrefKeys.coverTextGradient, value);
  }

  void setCoverTextHighlight(bool value) {
    state = state.copyWith(coverTextHighlight: value);
    _prefs.setBool(LyricPrefKeys.coverTextHighlight, value);
  }

  void setCoverTextHighlightIntensity(double value) {
    final clamped = value.clamp(0.2, 2.0).toDouble();
    state = state.copyWith(coverTextHighlightIntensity: clamped);
    _prefs.setDouble(LyricPrefKeys.coverTextHighlightIntensity, clamped);
  }

  void resetCoverTextDefaults() {
    state = state.copyWith(
      coverTitleColorHex: '',
      coverArtistColorHex: '',
      coverPreviewLyricColorHex: '',
      coverPreviewDimColorHex: '',
      coverTextGradient: false,
      coverTextHighlight: false,
      coverTextHighlightIntensity: 1.0,
    );
    _prefs
      ..setString(LyricPrefKeys.coverTitleColor, '')
      ..setString(LyricPrefKeys.coverArtistColor, '')
      ..setString(LyricPrefKeys.coverPreviewLyricColor, '')
      ..setString(LyricPrefKeys.coverPreviewDimColor, '')
      ..setBool(LyricPrefKeys.coverTextGradient, false)
      ..setBool(LyricPrefKeys.coverTextHighlight, false)
      ..setDouble(LyricPrefKeys.coverTextHighlightIntensity, 1.0);
  }
}

/// 封面页文字解析色（iOS `albumTitleForeground` / `albumArtistForeground` 等）。
class CoverTextColors {
  const CoverTextColors({
    required this.title,
    required this.artist,
    required this.previewLyric,
    required this.previewDim,
  });

  final Color title;
  final Color artist;
  final Color previewLyric;
  final Color previewDim;

  factory CoverTextColors.resolve({
    required LyricPrefs prefs,
    required CoverPalette palette,
  }) {
    return CoverTextColors(
      title: playerColorFromHex(prefs.coverTitleColorHex) ?? palette.text,
      artist:
          playerColorFromHex(prefs.coverArtistColorHex) ?? palette.secondary,
      previewLyric:
          playerColorFromHex(prefs.coverPreviewLyricColorHex) ?? palette.text,
      previewDim:
          playerColorFromHex(prefs.coverPreviewDimColorHex) ??
          palette.secondary,
    );
  }

  /// 封面文字高光阴影（iOS `albumGlow`）。
  List<Shadow> glow(
    LyricPrefs prefs, {
    required Color color,
    bool strong = false,
  }) {
    if (!prefs.coverTextHighlight) return const [];
    return [
      Shadow(
        color: color.withValues(
          alpha: ((strong ? 0.46 : 0.30) * prefs.coverTextHighlightIntensity)
              .clamp(0.0, 1.0),
        ),
        blurRadius: strong ? 10 : 7,
        offset: const Offset(0, 2),
      ),
    ];
  }
}
