import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/settings/settings_controller.dart';
import '../../l10n/gen/app_localizations.dart';
import 'player_prefs.dart';

/// 经典播放器可自由调整的组件（rawValue 与 iOS `PlayerLayoutPart` 一致，便于兼容存档）。
enum PlayerLayoutPart {
  topBack('返回'),
  topTitle('顶部标题'),
  topFavorite('收藏'),
  cover('封面'),
  title('歌名'),
  previewLyric('预览歌词'),
  vinylAlbum('黑胶播放器'),
  vinylLyric('黑胶歌词'),
  vinylLyricsHeader('黑胶歌词顶部'),
  vinylLyricsText('黑胶歌词文字'),
  progress('进度条'),
  controls('控制行'),
  loop('循环按钮'),
  previous('上一首'),
  playPause('播放暂停'),
  next('下一首'),
  queue('播放列表'),
  lyric('歌词'),
  grabber('指示线');

  const PlayerLayoutPart(this.rawValue);

  final String rawValue;

  /// iOS `editableCases`：黑胶内部组件不在经典编辑器中显示，整套歌词用 [lyric] 表示。
  static const List<PlayerLayoutPart> editableCases = [
    topBack,
    topTitle,
    topFavorite,
    cover,
    title,
    previewLyric,
    progress,
    controls,
    loop,
    previous,
    playPause,
    next,
    queue,
    lyric,
    grabber,
  ];

  static PlayerLayoutPart? fromRaw(String? raw) {
    for (final part in PlayerLayoutPart.values) {
      if (part.rawValue == raw) return part;
    }
    return null;
  }
}

/// Apple Music 实时布局组件（iOS `AppleMusicLayoutPart`）。
enum AppleMusicLayoutPart {
  top,
  cover,
  title,
  previewLyric,
  progress,
  previous,
  play,
  next,
  volume,
  actions;

  /// 存储键（与 iOS `AppleMusicLayoutPart.rawValue` 的中文 rawValue 保持一致）。
  String get storageKey => switch (this) {
    AppleMusicLayoutPart.top => '顶部指示线',
    AppleMusicLayoutPart.cover => '封面',
    AppleMusicLayoutPart.title => '歌名歌手',
    AppleMusicLayoutPart.previewLyric => '预览歌词',
    AppleMusicLayoutPart.progress => '进度条',
    AppleMusicLayoutPart.previous => '上一首',
    AppleMusicLayoutPart.play => '播放按钮',
    AppleMusicLayoutPart.next => '下一首',
    AppleMusicLayoutPart.volume => '音量条',
    AppleMusicLayoutPart.actions => '底部按钮',
  };

  String rawValue(AppLocalizations l10n) {
    switch (this) {
      case AppleMusicLayoutPart.top:
        return _isEn(l10n) ? 'Top indicator' : '顶部指示线';
      case AppleMusicLayoutPart.cover:
        return _isEn(l10n) ? 'Cover' : '封面';
      case AppleMusicLayoutPart.title:
        return _isEn(l10n) ? 'Title & artist' : '歌名歌手';
      case AppleMusicLayoutPart.previewLyric:
        return _isEn(l10n) ? 'Preview lyrics' : '预览歌词';
      case AppleMusicLayoutPart.progress:
        return _isEn(l10n) ? 'Progress' : '进度条';
      case AppleMusicLayoutPart.previous:
        return _isEn(l10n) ? 'Previous' : '上一首';
      case AppleMusicLayoutPart.play:
        return _isEn(l10n) ? 'Play button' : '播放按钮';
      case AppleMusicLayoutPart.next:
        return _isEn(l10n) ? 'Next' : '下一首';
      case AppleMusicLayoutPart.volume:
        return _isEn(l10n) ? 'Volume bar' : '音量条';
      case AppleMusicLayoutPart.actions:
        return _isEn(l10n) ? 'Bottom actions' : '底部按钮';
    }
  }

  static bool _isEn(AppLocalizations l10n) => l10n.localeName.startsWith('en');

  static const List<AppleMusicLayoutPart> editableCases =
      AppleMusicLayoutPart.values;
}

/// 组件偏移与缩放（对应 iOS `PlayerLayoutEntry`）；JSON 键为 x / y / scale。
class PlayerLayoutEntry {
  const PlayerLayoutEntry({this.x = 0, this.y = 0, this.scale = 1});

  final double x;
  final double y;
  final double scale;

  factory PlayerLayoutEntry.fromJson(Map<String, dynamic> json) {
    double read(String key, double fallback) {
      final value = json[key];
      return value is num ? value.toDouble() : fallback;
    }

    return PlayerLayoutEntry(
      x: read('x', 0),
      y: read('y', 0),
      scale: read('scale', 1),
    );
  }

  Map<String, dynamic> toJson() => {'x': x, 'y': y, 'scale': scale};

  PlayerLayoutEntry copyWith({double? x, double? y, double? scale}) {
    return PlayerLayoutEntry(
      x: x ?? this.x,
      y: y ?? this.y,
      scale: scale ?? this.scale,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlayerLayoutEntry &&
          other.x == x &&
          other.y == y &&
          other.scale == scale;

  @override
  int get hashCode => Object.hash(x, y, scale);

  @override
  String toString() => 'PlayerLayoutEntry(x: $x, y: $y, scale: $scale)';
}

/// 各组件默认位置 / 大小（iOS `PlayerLayoutStore.defaultEntry`）。
abstract final class PlayerLayoutDefaults {
  static const grid = 2.0;

  static PlayerLayoutEntry forPart(PlayerLayoutPart part) {
    switch (part) {
      case PlayerLayoutPart.progress:
        return const PlayerLayoutEntry(x: 0, y: 17, scale: 1);
      case PlayerLayoutPart.controls:
        return const PlayerLayoutEntry(x: 0, y: 14, scale: 1.05);
      case PlayerLayoutPart.loop:
        return const PlayerLayoutEntry(x: -5, y: 0, scale: 1.15);
      case PlayerLayoutPart.queue:
        return const PlayerLayoutEntry(x: 5, y: 0, scale: 1.15);
      case PlayerLayoutPart.grabber:
        return const PlayerLayoutEntry(x: 0, y: 27, scale: 0.7);
      case PlayerLayoutPart.vinylAlbum:
        return const PlayerLayoutEntry(x: 0, y: 20, scale: 1);
      case PlayerLayoutPart.topBack:
      case PlayerLayoutPart.topTitle:
      case PlayerLayoutPart.topFavorite:
      case PlayerLayoutPart.cover:
      case PlayerLayoutPart.title:
      case PlayerLayoutPart.previewLyric:
      case PlayerLayoutPart.vinylLyric:
      case PlayerLayoutPart.vinylLyricsHeader:
      case PlayerLayoutPart.vinylLyricsText:
      case PlayerLayoutPart.previous:
      case PlayerLayoutPart.playPause:
      case PlayerLayoutPart.next:
      case PlayerLayoutPart.lyric:
        return const PlayerLayoutEntry();
    }
  }

  static PlayerLayoutEntry forApple(AppleMusicLayoutPart part) {
    if (part == AppleMusicLayoutPart.top) {
      return const PlayerLayoutEntry(y: -63);
    }
    return const PlayerLayoutEntry();
  }

  static String legacyAppleKey(AppleMusicLayoutPart part) {
    switch (part) {
      case AppleMusicLayoutPart.top:
        return 'glass.appleMusic.topY';
      case AppleMusicLayoutPart.cover:
        return 'glass.appleMusic.coverScale';
      case AppleMusicLayoutPart.title:
        return 'glass.appleMusic.titleY';
      case AppleMusicLayoutPart.previewLyric:
        return 'glass.appleMusic.lyricY';
      case AppleMusicLayoutPart.volume:
        return 'glass.appleMusic.volumeY';
      case AppleMusicLayoutPart.actions:
        return 'glass.appleMusic.actionsY';
      case AppleMusicLayoutPart.previous:
      case AppleMusicLayoutPart.play:
      case AppleMusicLayoutPart.next:
      case AppleMusicLayoutPart.progress:
        return 'glass.appleMusic.controlsY';
    }
  }
}

const String playerLayoutDataKey = 'glass.playerLayoutData';
const String appleMusicLayoutDataKey = 'glass.appleMusic.layoutData';

Map<String, PlayerLayoutEntry> _decodeEntries(String? raw) {
  if (raw == null || raw.trim().isEmpty) return {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    final result = <String, PlayerLayoutEntry>{};
    decoded.forEach((key, value) {
      if (key is String && value is Map) {
        result[key] = PlayerLayoutEntry.fromJson(
          value.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
    });
    return result;
  } catch (_) {
    return {};
  }
}

String _encodeEntries(Map<String, PlayerLayoutEntry> entries) {
  return jsonEncode({
    for (final entry in entries.entries) entry.key: entry.value.toJson(),
  });
}

final playerLayoutProvider =
    NotifierProvider<PlayerLayoutNotifier, Map<String, PlayerLayoutEntry>>(
      PlayerLayoutNotifier.new,
    );

/// 经典 / 黑胶播放器布局存储（iOS `PlayerLayoutStore`，键 `glass.playerLayoutData`）。
class PlayerLayoutNotifier extends Notifier<Map<String, PlayerLayoutEntry>> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  Map<String, PlayerLayoutEntry> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final entries = _decodeEntries(prefs.getString(playerLayoutDataKey));
    // 没有存档时不写入任何“迁移”条目（避免全新安装就产生 vinyl 默认值存档）。
    if (entries.isEmpty) return {};
    final migrated = Map<String, PlayerLayoutEntry>.from(entries);
    var changed = false;

    // 兼容旧版黑胶默认值（iOS `PlayerLayoutStore.load` 迁移）。
    final album = migrated[PlayerLayoutPart.vinylAlbum.rawValue];
    if (album == null ||
        album == const PlayerLayoutEntry(y: -8) ||
        album == const PlayerLayoutEntry(y: -56) ||
        album == const PlayerLayoutEntry()) {
      migrated[PlayerLayoutPart.vinylAlbum.rawValue] = const PlayerLayoutEntry(
        y: 20,
      );
      changed = true;
    }
    final legacyLyric = migrated[PlayerLayoutPart.vinylLyric.rawValue];
    if (legacyLyric == const PlayerLayoutEntry(y: -10) ||
        legacyLyric == const PlayerLayoutEntry(x: -2, y: -56)) {
      migrated[PlayerLayoutPart.vinylLyric.rawValue] =
          const PlayerLayoutEntry();
      changed = true;
    }
    if (migrated[PlayerLayoutPart.vinylLyricsHeader.rawValue] == null &&
        migrated[PlayerLayoutPart.vinylLyricsText.rawValue] == null) {
      final legacy =
          migrated[PlayerLayoutPart.vinylLyric.rawValue] ??
          const PlayerLayoutEntry();
      migrated[PlayerLayoutPart.vinylLyricsHeader.rawValue] = legacy;
      migrated[PlayerLayoutPart.vinylLyricsText.rawValue] = legacy;
      migrated.remove(PlayerLayoutPart.vinylLyric.rawValue);
      changed = true;
    }
    if (changed) {
      prefs.setString(playerLayoutDataKey, _encodeEntries(migrated));
    }
    return migrated;
  }

  PlayerLayoutEntry entry(PlayerLayoutPart part) {
    return state[part.rawValue] ?? PlayerLayoutDefaults.forPart(part);
  }

  /// 当前生效值（含编辑器滑杆以「未持久化」读取的默认值）。
  PlayerLayoutEntry effective(PlayerLayoutPart part) {
    return state[part.rawValue] ?? PlayerLayoutDefaults.forPart(part);
  }

  bool isCustomized(PlayerLayoutPart part) => state.containsKey(part.rawValue);

  void _save(Map<String, PlayerLayoutEntry> next) {
    state = next;
    _prefs.setString(playerLayoutDataKey, _encodeEntries(next));
  }

  void setEntry(PlayerLayoutPart part, PlayerLayoutEntry entry) {
    _save({...state, part.rawValue: entry});
  }

  /// 拖动：按 2pt 网格吸附（grid snap）。
  void moveBy(PlayerLayoutPart part, Offset delta) {
    final current = effective(part);
    final nextX =
        ((current.x + delta.dx) / PlayerLayoutDefaults.grid).round() *
        PlayerLayoutDefaults.grid;
    final nextY =
        ((current.y + delta.dy) / PlayerLayoutDefaults.grid).round() *
        PlayerLayoutDefaults.grid;
    setEntry(part, current.copyWith(x: nextX, y: nextY));
  }

  void reset(PlayerLayoutPart part) {
    if (!state.containsKey(part.rawValue)) return;
    final next = Map<String, PlayerLayoutEntry>.from(state)
      ..remove(part.rawValue);
    _save(next);
  }

  void resetAll() {
    _save({});
  }
}

final appleMusicLayoutProvider =
    NotifierProvider<AppleMusicLayoutNotifier, Map<String, PlayerLayoutEntry>>(
      AppleMusicLayoutNotifier.new,
    );

/// Apple Music 布局存储（iOS `AppleMusicLayoutStore`，键 `glass.appleMusic.layoutData`）。
class AppleMusicLayoutNotifier
    extends Notifier<Map<String, PlayerLayoutEntry>> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  Map<String, PlayerLayoutEntry> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs.getString(appleMusicLayoutDataKey);
    var entries = _decodeEntries(raw);
    if (entries.isEmpty) {
      const legacyKeys = [
        'glass.appleMusic.topY',
        'glass.appleMusic.coverScale',
        'glass.appleMusic.titleY',
        'glass.appleMusic.lyricY',
        'glass.appleMusic.controlsY',
        'glass.appleMusic.actionsY',
      ];
      // 全新安装没有旧键：保持空存档，读取时回退默认值即可。
      if (!legacyKeys.any((key) => prefs.get(key) != null)) return {};
      entries = _migrateLegacy(prefs);
      if (entries.isNotEmpty) {
        prefs.setString(appleMusicLayoutDataKey, _encodeEntries(entries));
      }
    } else {
      final top = entries[AppleMusicLayoutPart.top.storageKey];
      if (top == const PlayerLayoutEntry()) {
        entries = {
          ...entries,
          AppleMusicLayoutPart.top.storageKey: PlayerLayoutDefaults.forApple(
            AppleMusicLayoutPart.top,
          ),
        };
        prefs.setString(appleMusicLayoutDataKey, _encodeEntries(entries));
      }
    }
    return entries;
  }

  static Map<String, PlayerLayoutEntry> _migrateLegacy(
    SharedPreferences prefs,
  ) {
    double legacy(String key, double fallback) {
      final value = prefs.get(key);
      return value is num ? value.toDouble() : fallback;
    }

    final controls = PlayerLayoutEntry(
      y: legacy('glass.appleMusic.controlsY', 0),
    );
    return {
      AppleMusicLayoutPart.top.storageKey: PlayerLayoutEntry(
        y: legacy('glass.appleMusic.topY', -63),
      ),
      AppleMusicLayoutPart.cover.storageKey: PlayerLayoutEntry(
        scale: legacy('glass.appleMusic.coverScale', 1),
      ),
      AppleMusicLayoutPart.title.storageKey: PlayerLayoutEntry(
        y: legacy('glass.appleMusic.titleY', 0),
      ),
      AppleMusicLayoutPart.previewLyric.storageKey: PlayerLayoutEntry(
        y: legacy('glass.appleMusic.lyricY', 0),
      ),
      AppleMusicLayoutPart.previous.storageKey: controls,
      AppleMusicLayoutPart.play.storageKey: controls,
      AppleMusicLayoutPart.next.storageKey: controls,
      AppleMusicLayoutPart.progress.storageKey: controls,
      AppleMusicLayoutPart.actions.storageKey: PlayerLayoutEntry(
        y: legacy('glass.appleMusic.actionsY', 0),
      ),
    };
  }

  PlayerLayoutEntry entry(AppleMusicLayoutPart part) {
    return state[part.storageKey] ?? PlayerLayoutDefaults.forApple(part);
  }

  void _save(Map<String, PlayerLayoutEntry> next) {
    state = next;
    _prefs.setString(appleMusicLayoutDataKey, _encodeEntries(next));
  }

  void setEntry(AppleMusicLayoutPart part, PlayerLayoutEntry entry) {
    _save({...state, part.storageKey: entry});
  }

  void moveBy(AppleMusicLayoutPart part, Offset delta) {
    final current = entry(part);
    final nextX =
        ((current.x + delta.dx) / PlayerLayoutDefaults.grid).round() *
        PlayerLayoutDefaults.grid;
    final nextY =
        ((current.y + delta.dy) / PlayerLayoutDefaults.grid).round() *
        PlayerLayoutDefaults.grid;
    setEntry(part, current.copyWith(x: nextX, y: nextY));
  }

  void reset(AppleMusicLayoutPart part) {
    if (!state.containsKey(part.storageKey)) return;
    final next = Map<String, PlayerLayoutEntry>.from(state)
      ..remove(part.storageKey);
    _save(next);
  }

  void resetAll() {
    _save({});
  }
}

/// 经典播放器组件包装：应用持久化偏移 / 缩放，编辑模式下可拖动（网格吸附）。
class PlayerLayoutable extends ConsumerWidget {
  const PlayerLayoutable({
    super.key,
    required this.part,
    required this.child,
    this.editable = true,
  });

  final PlayerLayoutPart part;
  final Widget child;
  final bool editable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(
      playerLayoutProvider.select(
        (entries) =>
            entries[part.rawValue] ?? PlayerLayoutDefaults.forPart(part),
      ),
    );
    final editing =
        ref.watch(playerPrefsProvider.select((prefs) => prefs.layoutMode)) &&
        editable;
    Widget result = Transform.translate(
      offset: Offset(entry.x, entry.y),
      child: Transform.scale(scale: entry.scale, child: child),
    );
    if (editing) {
      result = MouseRegion(
        cursor: SystemMouseCursors.move,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onPanStart: (_) => ref
              .read(playerPrefsProvider.notifier)
              .setLayoutPart(part.rawValue),
          onPanUpdate: (details) => ref
              .read(playerLayoutProvider.notifier)
              .moveBy(part, details.delta),
          child: result,
        ),
      );
    }
    return result;
  }
}

/// Apple Music 组件包装：应用 X / Y / 大小，编辑模式下可拖动。
class AppleMusicLayoutable extends ConsumerWidget {
  const AppleMusicLayoutable({
    super.key,
    required this.part,
    required this.child,
  });

  final AppleMusicLayoutPart part;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(
      appleMusicLayoutProvider.select(
        (entries) =>
            entries[part.storageKey] ?? PlayerLayoutDefaults.forApple(part),
      ),
    );
    final editing = ref.watch(
      playerPrefsProvider.select((prefs) => prefs.layoutMode),
    );
    Widget result = Transform.translate(
      offset: Offset(entry.x, entry.y),
      child: Transform.scale(scale: entry.scale, child: child),
    );
    if (editing) {
      result = MouseRegion(
        cursor: SystemMouseCursors.move,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onPanUpdate: (details) => ref
              .read(appleMusicLayoutProvider.notifier)
              .moveBy(part, details.delta),
          child: result,
        ),
      );
    }
    return result;
  }
}
