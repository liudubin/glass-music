import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/data/library/local_music_store.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/services/plugin/plugin_providers.dart';

void main() {
  group('parseLocalSongFileName', () {
    test('splits "Artist - Title"', () {
      final parsed = parseLocalSongFileName('周杰伦 - 夜曲.mp3');
      expect(parsed.artists, '周杰伦');
      expect(parsed.name, '夜曲');
    });

    test('splits only on the first separator', () {
      final parsed = parseLocalSongFileName('A - B - C.flac');
      expect(parsed.artists, 'A');
      expect(parsed.name, 'B - C');
    });

    test('keeps the whole name when there is no separator', () {
      final parsed = parseLocalSongFileName('No Artist.flac');
      expect(parsed.artists, '');
      expect(parsed.name, 'No Artist');
    });

    test('strips paths and uppercased extensions', () {
      final parsed = parseLocalSongFileName('music/singer - song.MP3');
      expect(parsed.artists, 'singer');
      expect(parsed.name, 'song');
    });

    test('supports en dash / em dash / full-width dash separators', () {
      expect(parseLocalSongFileName('歌手 – 歌名.wav').name, '歌名');
      expect(parseLocalSongFileName('歌手 — 歌名.m4a').name, '歌名');
      expect(parseLocalSongFileName('歌手 － 歌名.mp3').name, '歌名');
    });

    test('falls back to a placeholder for an empty file name', () {
      final parsed = parseLocalSongFileName('.mp3');
      expect(parsed.name, '本地音乐');
      expect(parsed.artists, '');
    });
  });

  group('localMusicSongId', () {
    test('is positive, stable and differs by relative path', () {
      final a = localMusicSongId('LocalMusic/song.mp3');
      final b = localMusicSongId('LocalMusic/song.mp3');
      final c = localMusicSongId('LocalMusic/song (2).mp3');
      expect(a, greaterThan(0));
      expect(a, b);
      expect(a, isNot(c));
    });
  });

  group('LocalMusicStore', () {
    late Directory root;
    late Directory support;
    late Directory documents;
    late Directory sources;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('glass_local_music_');
      support = Directory('${root.path}${Platform.pathSeparator}support');
      documents = Directory('${root.path}${Platform.pathSeparator}documents');
      sources = Directory('${root.path}${Platform.pathSeparator}sources');
      await support.create(recursive: true);
      await documents.create(recursive: true);
      await sources.create(recursive: true);
    });

    tearDown(() async {
      try {
        await root.delete(recursive: true);
      } catch (_) {
        // ignore cleanup failures on Windows file locks
      }
    });

    ProviderContainer createContainer() {
      return ProviderContainer(
        overrides: [
          appSupportDirectoryProvider.overrideWithValue(Future.value(support)),
          appDocumentsDirectoryProvider.overrideWithValue(
            Future.value(documents),
          ),
        ],
      );
    }

    Future<File> writeSource(String name, List<int> bytes) async {
      final file = File('${sources.path}${Platform.pathSeparator}$name');
      await file.writeAsBytes(bytes, flush: true);
      return file;
    }

    test('starts empty and imports files into Documents/LocalMusic', () async {
      final container = createContainer();
      addTearDown(container.dispose);
      expect(await container.read(localMusicProvider.future), isEmpty);

      final artistSong = await writeSource('周杰伦 - 夜曲.mp3', [1, 2, 3]);
      final plainSong = await writeSource('plain.flac', [4, 5]);
      final ignored = await writeSource('notes.txt', [6]);
      final missing = LocalMusicSource(
        name: 'missing.mp3',
        path: '${sources.path}${Platform.pathSeparator}missing.mp3',
      );

      final count = await container
          .read(localMusicProvider.notifier)
          .importLocalSources([
            LocalMusicSource(name: '周杰伦 - 夜曲.mp3', path: artistSong.path),
            LocalMusicSource(name: 'plain.flac', path: plainSong.path),
            LocalMusicSource(name: 'notes.txt', path: ignored.path),
            missing,
          ]);
      expect(count, 2);

      final songs = container.read(localMusicProvider).requireValue;
      expect(songs, hasLength(2));
      final first = songs.first;
      expect(first.name, '夜曲');
      expect(first.artists, '周杰伦');
      expect(first.album, '');
      expect(first.duration, 0);
      expect(first.fee, 0);
      expect(first.source, SongSource.netease);
      expect(first.isLocal, isTrue);
      expect(first.localPath, isNotNull);
      expect(File(first.localPath!).existsSync(), isTrue);
      expect(File(first.localPath!).readAsBytesSync(), [1, 2, 3]);
      expect(songs.last.name, 'plain');
      expect(songs.last.artists, '');
      expect(songs.every((song) => song.id > 0), isTrue);

      // 索引写在应用支持目录，格式 {"version":1,"songs":[...]}。
      final index = File(
        '${support.path}${Platform.pathSeparator}${LocalMusicStore.indexFileName}',
      );
      expect(index.existsSync(), isTrue);
      final decoded = jsonDecode(await index.readAsString());
      expect(decoded, isA<Map>());
      final map = decoded as Map<String, dynamic>;
      expect(map['version'], 1);
      expect(map['songs'], hasLength(2));
      expect((map['songs'] as List).first['localPath'], first.localPath);
    });

    test('persists index and reloads it in a new container', () async {
      final source = await writeSource('singer - title.mp3', [7]);
      final first = createContainer();
      addTearDown(first.dispose);
      await first.read(localMusicProvider.future);
      await first.read(localMusicProvider.notifier).importLocalSources([
        LocalMusicSource(name: 'singer - title.mp3', path: source.path),
      ]);
      final imported = first.read(localMusicProvider).requireValue.single;

      final second = createContainer();
      addTearDown(second.dispose);
      final reloaded = await second.read(localMusicProvider.future);
      expect(reloaded, hasLength(1));
      expect(reloaded.single.identityKey, imported.identityKey);
      expect(reloaded.single.name, 'title');
      expect(reloaded.single.artists, 'singer');
      expect(reloaded.single.localPath, imported.localPath);
    });

    test('renames duplicate targets instead of overwriting', () async {
      final source = await writeSource('same.mp3', [1]);
      final second = await writeSource('other.mp3', [2]);
      final container = createContainer();
      addTearDown(container.dispose);
      await container.read(localMusicProvider.future);
      final notifier = container.read(localMusicProvider.notifier);
      await notifier.importLocalSources([
        LocalMusicSource(name: 'same.mp3', path: source.path),
      ]);
      final count = await notifier.importLocalSources([
        LocalMusicSource(name: 'same.mp3', path: second.path),
      ]);
      expect(count, 1);

      final songs = container.read(localMusicProvider).requireValue;
      expect(songs, hasLength(2));
      expect(songs[0].id, isNot(songs[1].id));
      expect(songs[1].localPath, endsWith('same (2).mp3'));
      expect(File(songs[1].localPath!).readAsBytesSync(), [2]);
    });

    test('removeSong deletes the file and updates the persisted index', () async {
      final source = await writeSource('a - b.mp3', [3]);
      final container = createContainer();
      addTearDown(container.dispose);
      await container.read(localMusicProvider.future);
      final notifier = container.read(localMusicProvider.notifier);
      await notifier.importLocalSources([
        LocalMusicSource(name: 'a - b.mp3', path: source.path),
      ]);
      final song = container.read(localMusicProvider).requireValue.single;

      await notifier.removeSong(song);
      expect(container.read(localMusicProvider).requireValue, isEmpty);
      expect(File(song.localPath!).existsSync(), isFalse);

      final index = File(
        '${support.path}${Platform.pathSeparator}${LocalMusicStore.indexFileName}',
      );
      final decoded = jsonDecode(await index.readAsString());
      expect((decoded as Map<String, dynamic>)['songs'], isEmpty);

      final reloaded = createContainer();
      addTearDown(reloaded.dispose);
      expect(await reloaded.read(localMusicProvider.future), isEmpty);
    });

    test('ignores unsupported extensions and missing index', () async {
      final container = createContainer();
      addTearDown(container.dispose);
      expect(await container.read(localMusicProvider.future), isEmpty);
      final ignored = await writeSource('cover.jpg', [1]);
      final count = await container
          .read(localMusicProvider.notifier)
          .importLocalSources([
            LocalMusicSource(name: 'cover.jpg', path: ignored.path),
          ]);
      expect(count, 0);
      expect(container.read(localMusicProvider).requireValue, isEmpty);
    });
  });
}
