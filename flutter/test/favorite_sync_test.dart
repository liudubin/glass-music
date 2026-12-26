import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/data/api/api_providers.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/api/qq_api.dart';
import 'package:glass_music/data/library/library_store.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNetEaseApi extends NetEaseApi {
  _FakeNetEaseApi({this.loggedIn = false});

  bool loggedIn;
  bool likeResult = true;
  bool throwOnLike = false;
  bool failLikedIds = false;
  bool failDetails = false;
  List<int> cloudIds = const [];
  List<Song> cloudSongs = const [];
  final List<({int id, bool liked})> likeCalls = [];
  final List<List<int>> detailCalls = [];
  int likedIdsCalls = 0;

  @override
  bool get isLoggedIn => loggedIn;

  @override
  Future<bool> like(int id, {required bool liked}) async {
    likeCalls.add((id: id, liked: liked));
    if (throwOnLike) throw Exception('like failed');
    return likeResult;
  }

  @override
  Future<List<int>> likedSongIds({int? uid}) async {
    likedIdsCalls += 1;
    if (failLikedIds) throw Exception('network');
    return cloudIds;
  }

  @override
  Future<List<Song>> songsDetail(List<int> ids) async {
    detailCalls.add(List<int>.from(ids));
    if (failDetails) throw Exception('details failed');
    return cloudSongs.where((song) => ids.contains(song.id)).toList();
  }
}

class _FakeQQApi extends QQMusicApi {
  _FakeQQApi({this.loggedIn = false});

  bool loggedIn;
  bool throwOnLike = false;
  bool failFavorites = false;
  List<Song> cloudSongs = const [];
  final List<({String mid, bool liked})> likeCalls = [];
  int favoriteCalls = 0;

  @override
  bool get isLoggedIn => loggedIn;

  @override
  Future<bool> like(String songmid, {required bool liked}) async {
    likeCalls.add((mid: songmid, liked: liked));
    if (throwOnLike) throw Exception('like failed');
    return true;
  }

  @override
  Future<List<Song>> favoriteSongs({int limit = 0}) async {
    favoriteCalls += 1;
    if (failFavorites) throw Exception('network');
    return cloudSongs;
  }
}

const _neteaseSong = Song(
  id: 100,
  name: '夜曲',
  artists: '周杰伦',
  album: '范特西',
  duration: 240,
  source: SongSource.netease,
);

const _neteaseCloudSong = Song(
  id: 200,
  name: '晴天',
  artists: '周杰伦',
  album: '叶惠美',
  duration: 269,
  source: SongSource.netease,
);

const _neteaseLocalOnly = Song(
  id: 999,
  name: '只本地',
  artists: '某歌手',
  album: '',
  duration: 1,
  source: SongSource.netease,
);

const _qqSong = Song(
  id: 300,
  name: '稻香',
  artists: '周杰伦',
  album: '魔杰座',
  duration: 223,
  source: SongSource.qq,
  qqMid: 'mid300',
);

const _qqCloudSong = Song(
  id: 301,
  name: '七里香',
  artists: '周杰伦',
  album: '七里香',
  duration: 299,
  source: SongSource.qq,
  qqMid: 'mid301',
);

const _localFileSong = Song(
  id: 42,
  name: '本地文件歌曲',
  artists: '',
  album: '',
  duration: 0,
  source: SongSource.netease,
  localPath: '/tmp/local.mp3',
);

Future<ProviderContainer> _container({
  required _FakeNetEaseApi netease,
  required _FakeQQApi qq,
  Map<String, Object> initialPrefs = const {},
  bool autoSync = false,
}) async {
  SharedPreferences.setMockInitialValues(initialPrefs);
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      netEaseApiProvider.overrideWithValue(netease),
      qqMusicApiProvider.overrideWithValue(qq),
      libraryAutoSyncProvider.overrideWithValue(autoSync),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

List<String> _storedNames(SharedPreferences prefs, String key) {
  final raw = prefs.getString(key);
  if (raw == null || raw.isEmpty) return const [];
  return asJsonMapList(jsonDecode(raw))
      .map((song) => jsonText(song['name']))
      .toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('toggleFavorite', () {
    test(
      'offline NetEase toggle stays local and never calls the API',
      () async {
        final netease = _FakeNetEaseApi();
        final qq = _FakeQQApi();
        final container = await _container(netease: netease, qq: qq);
        final notifier = container.read(libraryProvider.notifier);
        final prefs = container.read(sharedPreferencesProvider);

        expect(notifier.isFavorite(_neteaseSong), isFalse);
        await notifier.toggleFavorite(_neteaseSong);
        expect(notifier.isFavorite(_neteaseSong), isTrue);
        expect(netease.likeCalls, isEmpty);
        expect(_storedNames(prefs, 'glass.fav.netease.v1'), ['夜曲']);

        await notifier.toggleFavorite(_neteaseSong);
        expect(notifier.isFavorite(_neteaseSong), isFalse);
        expect(netease.likeCalls, isEmpty);
        expect(_storedNames(prefs, 'glass.fav.netease.v1'), isEmpty);
      },
    );

    test(
      'logged-in NetEase pushes like and keeps the local favourite',
      () async {
        final netease = _FakeNetEaseApi(loggedIn: true);
        final qq = _FakeQQApi();
        final container = await _container(netease: netease, qq: qq);
        final notifier = container.read(libraryProvider.notifier);
        final prefs = container.read(sharedPreferencesProvider);

        final ok = await notifier.toggleFavoriteWithSync(_neteaseSong);
        expect(ok, isTrue);
        expect(notifier.isFavorite(_neteaseSong), isTrue);
        expect(netease.likeCalls, [(id: 100, liked: true)]);
        expect(_storedNames(prefs, 'glass.fav.netease.v1'), ['夜曲']);

        netease.likeResult = false;
        final failed = await notifier.toggleFavoriteWithSync(_neteaseSong);
        expect(failed, isFalse);
        expect(notifier.isFavorite(_neteaseSong), isTrue);
        expect(netease.likeCalls.last, (id: 100, liked: false));
        expect(_storedNames(prefs, 'glass.fav.netease.v1'), ['夜曲']);
      },
    );

    test('NetEase like false rolls back an optimistic add', () async {
      final netease = _FakeNetEaseApi(loggedIn: true)..likeResult = false;
      final qq = _FakeQQApi();
      final container = await _container(netease: netease, qq: qq);
      final notifier = container.read(libraryProvider.notifier);
      final prefs = container.read(sharedPreferencesProvider);

      final ok = await notifier.toggleFavoriteWithSync(_neteaseSong);
      expect(ok, isFalse);
      expect(notifier.isFavorite(_neteaseSong), isFalse);
      expect(netease.likeCalls, [(id: 100, liked: true)]);
      expect(_storedNames(prefs, 'glass.fav.netease.v1'), isEmpty);
    });

    test('NetEase like exception rolls back an optimistic add', () async {
      final netease = _FakeNetEaseApi(loggedIn: true)..throwOnLike = true;
      final qq = _FakeQQApi();
      final container = await _container(netease: netease, qq: qq);
      final notifier = container.read(libraryProvider.notifier);

      final ok = await notifier.toggleFavoriteWithSync(_neteaseSong);
      expect(ok, isFalse);
      expect(notifier.isFavorite(_neteaseSong), isFalse);
    });

    test('QQ keeps the local favourite even when cloud like fails', () async {
      final netease = _FakeNetEaseApi();
      final qq = _FakeQQApi(loggedIn: true)..throwOnLike = true;
      final container = await _container(netease: netease, qq: qq);
      final notifier = container.read(libraryProvider.notifier);
      final prefs = container.read(sharedPreferencesProvider);

      expect(await notifier.toggleFavoriteWithSync(_qqSong), isTrue);
      expect(notifier.isFavorite(_qqSong), isTrue);
      expect(qq.likeCalls, [(mid: 'mid300', liked: true)]);
      expect(_storedNames(prefs, 'glass.fav.qq.v1'), ['稻香']);

      expect(await notifier.toggleFavoriteWithSync(_qqSong), isTrue);
      expect(notifier.isFavorite(_qqSong), isFalse);
      expect(qq.likeCalls.last, (mid: 'mid300', liked: false));
      expect(_storedNames(prefs, 'glass.fav.qq.v1'), isEmpty);
    });

    test('QQ song without songmid is local only', () async {
      final netease = _FakeNetEaseApi();
      final qq = _FakeQQApi(loggedIn: true);
      final container = await _container(netease: netease, qq: qq);
      final notifier = container.read(libraryProvider.notifier);
      const noMid = Song(
        id: 777,
        name: '无 mid',
        artists: '',
        album: '',
        duration: 1,
        source: SongSource.qq,
      );

      expect(await notifier.toggleFavoriteWithSync(noMid), isTrue);
      expect(notifier.isFavorite(noMid), isTrue);
      expect(qq.likeCalls, isEmpty);
    });

    test('local imported songs never reach cloud APIs', () async {
      final netease = _FakeNetEaseApi(loggedIn: true);
      final qq = _FakeQQApi(loggedIn: true);
      final container = await _container(netease: netease, qq: qq);
      final notifier = container.read(libraryProvider.notifier);

      expect(await notifier.toggleFavoriteWithSync(_localFileSong), isTrue);
      expect(notifier.isFavorite(_localFileSong), isTrue);
      expect(netease.likeCalls, isEmpty);
      expect(qq.likeCalls, isEmpty);
    });
  });

  group('syncFavoritesFromCloud', () {
    test(
      'QQ cloud replaces local when non-empty and keeps local on empty',
      () async {
        final netease = _FakeNetEaseApi();
        final qq = _FakeQQApi(loggedIn: true);
        final container = await _container(
          netease: netease,
          qq: qq,
          initialPrefs: {
            'glass.fav.qq.v1': jsonEncode([_qqSong.toJson()]),
          },
        );
        final notifier = container.read(libraryProvider.notifier);
        final prefs = container.read(sharedPreferencesProvider);
        expect(notifier.state.favoritesOf(SongSource.qq).single.name, '稻香');

        qq.cloudSongs = [_qqCloudSong];
        var outcome = await notifier.syncFavoritesFromCloud();
        expect(outcome.qqAttempted, isTrue);
        expect(outcome.qqSynced, isTrue);
        expect(outcome.hasFailure, isFalse);
        expect(notifier.state.favoritesOf(SongSource.qq).map((s) => s.name), [
          '七里香',
        ]);
        expect(_storedNames(prefs, 'glass.fav.qq.v1'), ['七里香']);

        qq.cloudSongs = const [];
        outcome = await notifier.syncFavoritesFromCloud();
        expect(outcome.qqSynced, isTrue);
        expect(notifier.state.favoritesOf(SongSource.qq).map((s) => s.name), [
          '七里香',
        ]);

        qq
          ..failFavorites = true
          ..cloudSongs = [
            const Song(
              id: 555,
              name: '新歌',
              artists: '',
              album: '',
              duration: 1,
              source: SongSource.qq,
              qqMid: 'mid555',
            ),
          ];
        outcome = await notifier.syncFavoritesFromCloud();
        expect(outcome.qqSynced, isFalse);
        expect(outcome.hasFailure, isTrue);
        expect(notifier.state.favoritesOf(SongSource.qq).map((s) => s.name), [
          '七里香',
        ]);
      },
    );

    test(
      'NetEase unions cloud ids with local favourites and fetches details',
      () async {
        final netease = _FakeNetEaseApi(loggedIn: true)
          ..cloudIds = [100, 200]
          ..cloudSongs = [_neteaseCloudSong];
        final qq = _FakeQQApi();
        final container = await _container(
          netease: netease,
          qq: qq,
          initialPrefs: {
            'glass.fav.netease.v1': jsonEncode([
              _neteaseSong.toJson(),
              _neteaseLocalOnly.toJson(),
            ]),
          },
        );
        final notifier = container.read(libraryProvider.notifier);
        final prefs = container.read(sharedPreferencesProvider);
        expect(
          notifier.state.favoritesOf(SongSource.netease).map((s) => s.name),
          ['夜曲', '只本地'],
        );

        final outcome = await notifier.syncFavoritesFromCloud();
        expect(outcome.neteaseAttempted, isTrue);
        expect(outcome.neteaseSynced, isTrue);
        expect(outcome.qqAttempted, isFalse);
        expect(outcome.hasFailure, isFalse);
        expect(
          notifier.state.favoritesOf(SongSource.netease).map((s) => s.name),
          ['夜曲', '晴天', '只本地'],
        );
        expect(netease.detailCalls, [
          [200],
        ]);
        expect(_storedNames(prefs, 'glass.fav.netease.v1'), [
          '夜曲',
          '晴天',
          '只本地',
        ]);

        // 已知歌曲不再重复请求详情。
        final second = await notifier.syncFavoritesFromCloud();
        expect(second.neteaseSynced, isTrue);
        expect(netease.detailCalls, hasLength(1));
      },
    );

    test('NetEase empty cloud ids keep local favourites', () async {
      final netease = _FakeNetEaseApi(loggedIn: true);
      final qq = _FakeQQApi();
      final container = await _container(
        netease: netease,
        qq: qq,
        initialPrefs: {
          'glass.fav.netease.v1': jsonEncode([_neteaseSong.toJson()]),
        },
      );
      final notifier = container.read(libraryProvider.notifier);

      final outcome = await notifier.syncFavoritesFromCloud();
      expect(outcome.neteaseSynced, isTrue);
      expect(
        notifier.state.favoritesOf(SongSource.netease).map((s) => s.name),
        ['夜曲'],
      );
      expect(netease.detailCalls, isEmpty);
    });

    test(
      'NetEase failure keeps local favourites and reports failure',
      () async {
        final netease = _FakeNetEaseApi(loggedIn: true)..failLikedIds = true;
        final qq = _FakeQQApi();
        final container = await _container(
          netease: netease,
          qq: qq,
          initialPrefs: {
            'glass.fav.netease.v1': jsonEncode([_neteaseSong.toJson()]),
          },
        );
        final notifier = container.read(libraryProvider.notifier);

        final outcome = await notifier.syncFavoritesFromCloud();
        expect(outcome.neteaseAttempted, isTrue);
        expect(outcome.neteaseSynced, isFalse);
        expect(outcome.hasFailure, isTrue);
        expect(
          notifier.state.favoritesOf(SongSource.netease).map((s) => s.name),
          ['夜曲'],
        );
      },
    );

    test('NetEase detail failure still merges the ids already known', () async {
      final netease = _FakeNetEaseApi(loggedIn: true)
        ..cloudIds = [100, 200]
        ..cloudSongs = [_neteaseCloudSong]
        ..failDetails = true;
      final qq = _FakeQQApi();
      final container = await _container(
        netease: netease,
        qq: qq,
        initialPrefs: {
          'glass.fav.netease.v1': jsonEncode([_neteaseSong.toJson()]),
        },
      );
      final notifier = container.read(libraryProvider.notifier);

      final outcome = await notifier.syncFavoritesFromCloud();
      expect(outcome.neteaseSynced, isTrue);
      expect(
        notifier.state.favoritesOf(SongSource.netease).map((s) => s.name),
        ['夜曲'],
      );
      expect(netease.detailCalls, [
        [200],
      ]);
    });
  });

  group('auto sync at app start', () {
    test(
      'does not fire for a fake logged-in API without real cookies',
      () async {
        final netease = _FakeNetEaseApi(loggedIn: true);
        final qq = _FakeQQApi();
        final container = await _container(
          netease: netease,
          qq: qq,
          autoSync: true,
        );
        container.read(libraryProvider);
        await pumpEventQueue();
        expect(netease.likedIdsCalls, 0);
        expect(qq.favoriteCalls, 0);
      },
    );

    test('fires when a real cookie session exists', () async {
      final netease = _FakeNetEaseApi(loggedIn: true)
        ..cloudIds = [100]
        ..cloudSongs = [_neteaseSong];
      netease.importCookies({'MUSIC_U': 'cookie'});
      final qq = _FakeQQApi();
      final container = await _container(
        netease: netease,
        qq: qq,
        autoSync: true,
      );
      final notifier = container.read(libraryProvider.notifier);
      await pumpEventQueue();
      expect(netease.likedIdsCalls, 1);
      expect(notifier.isFavorite(_neteaseSong), isTrue);
    });
  });
}
