import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/settings/settings_controller.dart';
import '../api/api_providers.dart';
import '../models/models.dart';

class LocalPlaylist {
  LocalPlaylist({
    required this.id,
    required this.name,
    required this.songs,
    required this.createdAt,
  });

  factory LocalPlaylist.create(String name) => LocalPlaylist(
    id: _newId(),
    name: name,
    songs: const [],
    createdAt: _nowReferenceSeconds(),
  );

  factory LocalPlaylist.fromJson(Map<String, dynamic> json) => LocalPlaylist(
    id: jsonText(json['id']),
    name: jsonText(json['name'], '未命名歌单'),
    songs: asJsonMapList(json['songs']).map(Song.fromJson).toList(),
    createdAt: jsonDouble(json['createdAt']),
  );

  final String id;
  final String name;
  final List<Song> songs;

  /// 与 iOS JSONEncoder 默认 Date 编码一致：2001-01-01 起的秒数
  final double createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'songs': songs.map((song) => song.toJson()).toList(),
    'createdAt': createdAt,
  };

  LocalPlaylist copyWith({String? name, List<Song>? songs}) => LocalPlaylist(
    id: id,
    name: name ?? this.name,
    songs: songs ?? this.songs,
    createdAt: createdAt,
  );
}

String _newId() {
  final random = Random();
  final suffix = List.generate(
    8,
    (_) => random.nextInt(36).toRadixString(36),
  ).join();
  return '${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}-$suffix';
}

double _nowReferenceSeconds() =>
    DateTime.now().millisecondsSinceEpoch / 1000.0 - 978307200.0;

class LibraryState {
  const LibraryState({
    this.favorites = const {},
    this.playlists = const [],
    this.history = const [],
    this.totalListeningSeconds = 0,
  });

  final Map<SongSource, List<Song>> favorites;
  final List<LocalPlaylist> playlists;
  final List<Song> history;
  final double totalListeningSeconds;

  List<Song> favoritesOf(SongSource source) => favorites[source] ?? const [];

  int get favoriteCount =>
      favorites.values.fold(0, (total, songs) => total + songs.length);

  LibraryState copyWith({
    Map<SongSource, List<Song>>? favorites,
    List<LocalPlaylist>? playlists,
    List<Song>? history,
    double? totalListeningSeconds,
  }) {
    return LibraryState(
      favorites: favorites ?? this.favorites,
      playlists: playlists ?? this.playlists,
      history: history ?? this.history,
      totalListeningSeconds:
          totalListeningSeconds ?? this.totalListeningSeconds,
    );
  }
}

final libraryProvider = NotifierProvider<LibraryStore, LibraryState>(
  LibraryStore.new,
);

/// 是否在 [LibraryStore] 首次构建（App 启动 / 首次进入音乐库）时自动拉取云端红心。
/// 测试可 override 为 false；正常运行时登录态由账号仓库在 App 启动时恢复。
final libraryAutoSyncProvider = Provider<bool>((ref) => true);

/// 一次云端红心同步的结果（用于决定是否提示 likesSynced / likesSyncFailed）。
class FavoritesSyncOutcome {
  const FavoritesSyncOutcome({
    this.neteaseAttempted = false,
    this.neteaseSynced = false,
    this.qqAttempted = false,
    this.qqSynced = false,
  });

  final bool neteaseAttempted;
  final bool neteaseSynced;
  final bool qqAttempted;
  final bool qqSynced;

  bool get hasFailure =>
      (neteaseAttempted && !neteaseSynced) || (qqAttempted && !qqSynced);

  bool get anySynced => neteaseSynced || qqSynced;
}

class LibraryStore extends Notifier<LibraryState> {
  static const _favoriteKeys = {
    SongSource.netease: 'glass.fav.netease.v1',
    SongSource.qq: 'glass.fav.qq.v1',
    SongSource.kugou: 'glass.fav.kugou.v1',
    SongSource.plugin: 'glass.fav.plugin.v1',
  };
  static const _playlistsKey = 'glass.localLibrary.playlists';
  static const _historyKey = 'glass.history';
  static const _listeningKey = 'glass.player.listeningSeconds.v1';
  static const _maxHistory = 200;

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  bool _autoSyncScheduled = false;
  Future<FavoritesSyncOutcome>? _cloudSyncInFlight;

  @override
  LibraryState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final favorites = <SongSource, List<Song>>{};
    for (final entry in _favoriteKeys.entries) {
      favorites[entry.key] = _decodeSongs(prefs.getString(entry.value));
    }
    final playlists = _decodeList(prefs.getString(_playlistsKey))
        .map(LocalPlaylist.fromJson)
        .where((playlist) => playlist.id.isNotEmpty)
        .toList();
    final history = _decodeSongs(prefs.getString(_historyKey));
    var listening = prefs.getDouble(_listeningKey) ?? 0;
    if (!listening.isFinite || listening < 0) listening = 0;
    final state = LibraryState(
      favorites: favorites,
      playlists: playlists,
      history: history,
      totalListeningSeconds: listening,
    );
    _scheduleAutoCloudSync();
    return state;
  }

  /// App 启动（首次构建音乐库）时拉取云端红心：仅在真实 Cookie 登录态下触发，
  /// 避免测试里仅覆写 isLoggedIn 的 fake API 被发到真实网络。
  void _scheduleAutoCloudSync() {
    if (_autoSyncScheduled) return;
    try {
      if (!ref.read(libraryAutoSyncProvider)) return;
      final netease = ref.read(netEaseApiProvider);
      final qq = ref.read(qqMusicApiProvider);
      final ready =
          (netease.isLoggedIn && netease.cookies.isNotEmpty) ||
          (qq.isLoggedIn && qq.cookies.isNotEmpty);
      if (!ready) return;
    } catch (_) {
      return;
    }
    _autoSyncScheduled = true;
    Future<void>.microtask(() async {
      try {
        await syncFavoritesFromCloud();
      } catch (_) {
        // 启动同步失败静默处理；登录成功 / 手动同步时再提示
      }
    });
  }

  List<Map<String, dynamic>> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return asJsonMapList(decoded);
    } catch (_) {
      // ignore corrupted data
    }
    return const [];
  }

  List<Song> _decodeSongs(String? raw) {
    return _decodeList(raw)
        .map(Song.fromJson)
        .where((song) => song.name.isNotEmpty)
        .toList();
  }

  List<Song> get _historySnapshot => state.history;

  bool isFavorite(Song song) {
    return (state.favorites[song.source] ?? const <Song>[]).any(
      (item) => item.identityKey == song.identityKey,
    );
  }

  Future<void> _commitFavorites(SongSource source, List<Song> list) async {
    state = state.copyWith(favorites: {...state.favorites, source: list});
    await _prefs.setString(
      _favoriteKeys[source]!,
      jsonEncode(list.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> toggleFavorite(Song song) async {
    await toggleFavoriteWithSync(song);
  }

  /// 切换收藏并在已登录时同步云端；返回最终是否保留了本次切换结果。
  ///
  /// - 网易云：先本地生效，云端 like 失败 / 返回 false 时回滚（iOS FavoritesStore）；
  /// - QQ：本地始终保留，已登录且有 songmid 时尽力调用云端 like，失败忽略（iOS 同）；
  /// - 本地导入歌曲 / 酷狗 / 插件：仅本地。未登录时行为与旧版本完全一致。
  Future<bool> toggleFavoriteWithSync(Song song) async {
    final previous = state.favorites[song.source] ?? const <Song>[];
    final wasFavorite = previous.any(
      (item) => item.identityKey == song.identityKey,
    );
    final next = [...previous];
    if (wasFavorite) {
      next.removeWhere((item) => item.identityKey == song.identityKey);
    } else {
      next.insert(0, song);
    }
    final liked = !wasFavorite;
    await _commitFavorites(song.source, next);
    if (song.isLocal) return true;

    switch (song.source) {
      case SongSource.netease:
        final api = ref.read(netEaseApiProvider);
        if (!api.isLoggedIn) return true;
        var synced = false;
        try {
          synced = await api.like(song.id, liked: liked);
        } catch (_) {
          synced = false;
        }
        if (synced) return true;
        // 云端失败：回滚本地（iOS：updateNetease(song, liked: !liked)）
        await _commitFavorites(song.source, previous);
        return false;
      case SongSource.qq:
        final api = ref.read(qqMusicApiProvider);
        final mid = song.qqMid;
        if (!api.isLoggedIn || mid == null || mid.isEmpty) return true;
        try {
          await api.like(mid, liked: liked);
        } catch (_) {
          // iOS：QQ 云端红心失败不影响本地收藏
        }
        return true;
      case SongSource.kugou:
      case SongSource.plugin:
        return true;
    }
  }

  /// 拉取云端红心并合并到本地收藏（登录后 / App 启动 / 手动同步）。
  ///
  /// - 网易云：先取 liked ids，缺少元数据的 id 用 song detail 补齐；保留本地已有收藏
  ///   （云端返回空也保留，不因空响应清空）；
  /// - QQ：`favoriteSongs` 非空时以云端列表覆盖本地（iOS `syncQQFromCloud` 语义），
  ///   空响应保留本地；
  /// - 任一平台失败都不抛异常，结果体现在 [FavoritesSyncOutcome]。
  Future<FavoritesSyncOutcome> syncFavoritesFromCloud() async {
    final inFlight = _cloudSyncInFlight;
    if (inFlight != null) return inFlight;
    final future = _runCloudSync();
    _cloudSyncInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_cloudSyncInFlight, future)) _cloudSyncInFlight = null;
    }
  }

  Future<FavoritesSyncOutcome> _runCloudSync() async {
    var neteaseAttempted = false;
    var neteaseSynced = false;
    var qqAttempted = false;
    var qqSynced = false;

    final neteaseApi = ref.read(netEaseApiProvider);
    if (neteaseApi.isLoggedIn) {
      neteaseAttempted = true;
      try {
        final ids = await neteaseApi.likedSongIds();
        if (ids.isNotEmpty) {
          final current = state.favorites[SongSource.netease] ?? const <Song>[];
          final byId = <int, Song>{for (final song in current) song.id: song};
          final missing = [
            for (final id in ids)
              if (!byId.containsKey(id)) id,
          ];
          if (missing.isNotEmpty) {
            try {
              final details = await neteaseApi.songsDetail(missing);
              for (final song in details) {
                byId.putIfAbsent(song.id, () => song);
              }
            } catch (_) {
              // 元数据补齐失败时仍合并本地已知歌曲
            }
          }
          final cloudIds = ids.toSet();
          final merged = <Song>[
            for (final id in ids)
              if (byId[id] != null) byId[id]!,
            ...current.where((song) => !cloudIds.contains(song.id)),
          ];
          if (!_sameSongs(merged, current)) {
            await _commitFavorites(SongSource.netease, merged);
          }
        }
        neteaseSynced = true;
      } catch (_) {
        neteaseSynced = false;
      }
    }

    final qqApi = ref.read(qqMusicApiProvider);
    if (qqApi.isLoggedIn) {
      qqAttempted = true;
      try {
        final songs = await qqApi.favoriteSongs(limit: 0);
        if (songs.isNotEmpty) {
          final current = state.favorites[SongSource.qq] ?? const <Song>[];
          if (!_sameSongs(songs, current)) {
            await _commitFavorites(SongSource.qq, songs);
          }
        }
        qqSynced = true;
      } catch (_) {
        qqSynced = false;
      }
    }

    return FavoritesSyncOutcome(
      neteaseAttempted: neteaseAttempted,
      neteaseSynced: neteaseSynced,
      qqAttempted: qqAttempted,
      qqSynced: qqSynced,
    );
  }

  static bool _sameSongs(List<Song> a, List<Song> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].identityKey != b[i].identityKey) return false;
    }
    return true;
  }

  Future<LocalPlaylist> createPlaylist(String name) async {
    final playlist = LocalPlaylist.create(
      name.trim().isEmpty ? '未命名歌单' : name.trim(),
    );
    final playlists = [...state.playlists, playlist];
    state = state.copyWith(playlists: playlists);
    await _persistPlaylists(playlists);
    return playlist;
  }

  Future<void> renamePlaylist(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final playlists = [
      for (final playlist in state.playlists)
        if (playlist.id == id) playlist.copyWith(name: trimmed) else playlist,
    ];
    state = state.copyWith(playlists: playlists);
    await _persistPlaylists(playlists);
  }

  Future<void> deletePlaylist(String id) async {
    final playlists = state.playlists
        .where((playlist) => playlist.id != id)
        .toList();
    state = state.copyWith(playlists: playlists);
    await _persistPlaylists(playlists);
  }

  Future<void> addToPlaylist(String playlistId, Song song) async {
    final playlists = [
      for (final playlist in state.playlists)
        if (playlist.id == playlistId)
          playlist.songs.any((item) => item.identityKey == song.identityKey)
              ? playlist
              : playlist.copyWith(songs: [...playlist.songs, song])
        else
          playlist,
    ];
    state = state.copyWith(playlists: playlists);
    await _persistPlaylists(playlists);
  }

  Future<void> removeFromPlaylist(String playlistId, Song song) async {
    final playlists = [
      for (final playlist in state.playlists)
        if (playlist.id == playlistId)
          playlist.copyWith(
            songs: playlist.songs
                .where((item) => item.identityKey != song.identityKey)
                .toList(),
          )
        else
          playlist,
    ];
    state = state.copyWith(playlists: playlists);
    await _persistPlaylists(playlists);
  }

  Future<void> _persistPlaylists(List<LocalPlaylist> playlists) async {
    await _prefs.setString(
      _playlistsKey,
      jsonEncode(playlists.map((playlist) => playlist.toJson()).toList()),
    );
  }

  Future<void> recordPlayed(Song song) async {
    final history = [..._historySnapshot]
      ..removeWhere((item) => item.identityKey == song.identityKey);
    history.insert(0, song);
    if (history.length > _maxHistory) {
      history.removeRange(_maxHistory, history.length);
    }
    state = state.copyWith(history: history);
    await _prefs.setString(
      _historyKey,
      jsonEncode(history.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> clearHistory() async {
    state = state.copyWith(history: const []);
    await _prefs.remove(_historyKey);
  }

  Future<void> addListeningSeconds(double seconds) async {
    if (!seconds.isFinite || seconds <= 0) return;
    final total = state.totalListeningSeconds + seconds;
    state = state.copyWith(totalListeningSeconds: total);
    await _prefs.setDouble(_listeningKey, total);
  }
}

final searchHistoryProvider =
    NotifierProvider<SearchHistoryStore, List<String>>(SearchHistoryStore.new);

class SearchHistoryStore extends Notifier<List<String>> {
  static const _key = 'glass.search.history.v1';
  static const _maxCount = 20;

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  List<String> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs.getStringList(_key) ?? const [];
  }

  Future<void> record(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    final history = [...state]
      ..removeWhere((item) => item.toLowerCase() == trimmed.toLowerCase());
    history.insert(0, trimmed);
    if (history.length > _maxCount) {
      history.removeRange(_maxCount, history.length);
    }
    state = history;
    await _prefs.setStringList(_key, history);
  }

  Future<void> remove(String keyword) async {
    final history = state.where((item) => item != keyword).toList();
    state = history;
    await _prefs.setStringList(_key, history);
  }

  Future<void> clear() async {
    state = const [];
    await _prefs.remove(_key);
  }
}
