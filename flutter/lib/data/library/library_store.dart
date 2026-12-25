import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/settings/settings_controller.dart';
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
    return LibraryState(
      favorites: favorites,
      playlists: playlists,
      history: history,
      totalListeningSeconds: listening,
    );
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

  Future<void> toggleFavorite(Song song) async {
    final list = [...(state.favorites[song.source] ?? const <Song>[])];
    final index = list.indexWhere(
      (item) => item.identityKey == song.identityKey,
    );
    if (index >= 0) {
      list.removeAt(index);
    } else {
      list.insert(0, song);
    }
    final favorites = {...state.favorites, song.source: list};
    state = state.copyWith(favorites: favorites);
    await _prefs.setString(
      _favoriteKeys[song.source]!,
      jsonEncode(list.map((item) => item.toJson()).toList()),
    );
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
