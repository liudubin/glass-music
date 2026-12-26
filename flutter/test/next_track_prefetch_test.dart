import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/services/playback/playback_service.dart';

Song _song(int id) => Song(
  id: id,
  name: 'song-$id',
  artists: 'artist',
  album: 'album',
  duration: 200,
  source: SongSource.netease,
);

ResolvedAudio _resolved(Song song, {String? url}) =>
    ResolvedAudio(url: url ?? 'https://example.com/${song.id}.mp3', song: song);

void main() {
  group('NextTrackPrefetchCache', () {
    test(
      'prefetch stores by identityKey + quality and take consumes it',
      () async {
        final calls = <String>[];
        final cache = NextTrackPrefetchCache(
          resolver: (song, quality) async {
            calls.add('${song.identityKey}@${quality.name}');
            return _resolved(song);
          },
        );
        final a = _song(1);
        expect(
          NextTrackPrefetchCache.keyFor(a, AudioQuality.hires),
          'netease-1@hires',
        );

        await cache.prefetch(a, AudioQuality.hires);
        expect(calls, ['netease-1@hires']);
        expect(cache.length, 1);
        expect(cache.hasFresh(a, AudioQuality.hires), isTrue);

        final resolved = cache.take(a, AudioQuality.hires);
        expect(resolved, isNotNull);
        expect(resolved!.url, 'https://example.com/1.mp3');
        expect(resolved.song.identityKey, a.identityKey);
        expect(cache.take(a, AudioQuality.hires), isNull);
        expect(cache.length, 0);
        expect(calls, hasLength(1), reason: '命中缓存时不应再次解析');
      },
    );

    test(
      'qualities are cached independently; take only matches exact quality',
      () async {
        final calls = <String>[];
        final cache = NextTrackPrefetchCache(
          resolver: (song, quality) async {
            calls.add(quality.name);
            return _resolved(
              song,
              url: 'https://example.com/${quality.name}.mp3',
            );
          },
        );
        final a = _song(1);
        await cache.prefetch(a, AudioQuality.hires);
        await cache.prefetch(a, AudioQuality.exhigh);
        expect(cache.length, 2);
        expect(calls, ['hires', 'exhigh']);

        expect(cache.take(a, AudioQuality.lossless), isNull);
        expect(cache.length, 2);
        expect(
          cache.take(a, AudioQuality.hires)!.url,
          'https://example.com/hires.mp3',
        );
        expect(
          cache.take(a, AudioQuality.exhigh)!.url,
          'https://example.com/exhigh.mp3',
        );
        expect(cache.length, 0);
      },
    );

    test('invalidate drops entries and ignores in-flight prefetches', () async {
      final completer = Completer<ResolvedAudio>();
      var calls = 0;
      final cache = NextTrackPrefetchCache(
        resolver: (song, quality) {
          calls += 1;
          return completer.future;
        },
      );
      final a = _song(1);
      final pending = cache.prefetch(a, AudioQuality.hires);
      cache.invalidate();
      completer.complete(_resolved(a));
      await pending;
      expect(calls, 1);
      expect(cache.length, 0);
      expect(cache.take(a, AudioQuality.hires), isNull);
    });

    test('in-flight prefetch is deduplicated by key', () async {
      final completer = Completer<ResolvedAudio>();
      var calls = 0;
      final cache = NextTrackPrefetchCache(
        resolver: (song, quality) {
          calls += 1;
          return completer.future;
        },
      );
      final a = _song(1);
      final first = cache.prefetch(a, AudioQuality.hires);
      final second = cache.prefetch(a, AudioQuality.hires);
      expect(identical(first, second), isTrue);
      completer.complete(_resolved(a));
      await first;
      expect(calls, 1);
      expect(cache.length, 1);
    });

    test('failed resolve is not cached and does not throw', () async {
      var calls = 0;
      final cache = NextTrackPrefetchCache(
        resolver: (song, quality) async {
          calls += 1;
          throw StateError('resolve failed');
        },
      );
      final a = _song(1);
      await cache.prefetch(a, AudioQuality.hires);
      expect(calls, 1);
      expect(cache.length, 0);
      expect(cache.hasFresh(a, AudioQuality.hires), isFalse);
      // 等 whenComplete 清理进行中的请求，失败后可以再次预解析。
      await Future<void>.delayed(Duration.zero);
      await cache.prefetch(a, AudioQuality.hires);
      expect(calls, 2);
    });

    test('entries expire after the 10 minute TTL', () async {
      var now = DateTime(2026, 1, 1, 12);
      var calls = 0;
      final cache = NextTrackPrefetchCache(
        resolver: (song, quality) async {
          calls += 1;
          return _resolved(song);
        },
        now: () => now,
      );
      final a = _song(1);
      await cache.prefetch(a, AudioQuality.hires);
      expect(cache.hasFresh(a, AudioQuality.hires), isTrue);
      now = now.add(const Duration(minutes: 9, seconds: 59));
      expect(cache.take(a, AudioQuality.hires), isNotNull);

      await cache.prefetch(a, AudioQuality.hires);
      now = now.add(const Duration(minutes: 10));
      expect(cache.hasFresh(a, AudioQuality.hires), isFalse);
      expect(cache.take(a, AudioQuality.hires), isNull);
      expect(calls, 2);
    });

    test(
      'retainQuality discards other qualities and their in-flight requests',
      () async {
        final completers = <String, Completer<ResolvedAudio>>{};
        final cache = NextTrackPrefetchCache(
          resolver: (song, quality) {
            return (completers[quality.name] = Completer<ResolvedAudio>())
                .future;
          },
        );
        final a = _song(1);
        final hires = cache.prefetch(a, AudioQuality.hires);
        final exhigh = cache.prefetch(a, AudioQuality.exhigh);
        completers['hires']!.complete(_resolved(a));
        await hires;
        expect(cache.hasFresh(a, AudioQuality.hires), isTrue);

        cache.retainQuality(AudioQuality.exhigh);
        expect(cache.hasFresh(a, AudioQuality.hires), isFalse);
        completers['exhigh']!.complete(
          _resolved(a, url: 'https://example.com/exhigh.mp3'),
        );
        await exhigh;
        expect(cache.length, 1);
        expect(
          cache.take(a, AudioQuality.exhigh)!.url,
          'https://example.com/exhigh.mp3',
        );
      },
    );

    test('keeps at most maxEntries (oldest evicted)', () async {
      final cache = NextTrackPrefetchCache(
        resolver: (song, quality) async => _resolved(song),
      );
      for (var i = 1; i <= 5; i++) {
        await cache.prefetch(_song(i), AudioQuality.hires);
      }
      expect(cache.length, 3);
      expect(cache.hasFresh(_song(1), AudioQuality.hires), isFalse);
      expect(cache.hasFresh(_song(2), AudioQuality.hires), isFalse);
      expect(cache.hasFresh(_song(3), AudioQuality.hires), isTrue);
      expect(cache.hasFresh(_song(4), AudioQuality.hires), isTrue);
      expect(cache.hasFresh(_song(5), AudioQuality.hires), isTrue);
    });
  });
}
