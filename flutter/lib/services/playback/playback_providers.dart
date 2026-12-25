import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_exception.dart';
import '../../data/api/api_providers.dart';
import '../../data/models/models.dart';
import 'playback_service.dart';

/// 由 main() 在 AudioService.init 后 override。
final audioHandlerProvider = Provider<GlassAudioHandler>(
  (ref) =>
      throw StateError('audioHandlerProvider must be overridden in main()'),
);

final playerStateProvider = StreamProvider<PlaybackSnapshot>((ref) async* {
  final handler = ref.watch(audioHandlerProvider);
  yield handler.currentState;
  yield* handler.states;
});

final playerPositionProvider = StreamProvider<PlayerPosition>((ref) async* {
  final handler = ref.watch(audioHandlerProvider);
  yield handler.currentPosition;
  yield* handler.positions;
});

/// 官方音源播放地址解析器（P2 在此接入第三方音源兜底链）。
class AudioUrlResolver {
  AudioUrlResolver(this._ref);

  final Ref _ref;

  Future<ResolvedAudio> resolve(Song song, AudioQuality quality) async {
    switch (song.source) {
      case SongSource.netease:
        return _ref.read(netEaseApiProvider).resolveSongUrl(song, quality);
      case SongSource.qq:
        return _ref.read(qqMusicApiProvider).resolveSongUrl(song, quality);
      case SongSource.kugou:
        return _ref.read(kugouMusicApiProvider).resolveSongUrl(song, quality);
      case SongSource.plugin:
        throw ApiException('第三方音源将在后续版本支持');
    }
  }
}

final audioUrlResolverProvider = Provider<AudioUrlResolver>(
  (ref) => AudioUrlResolver(ref),
);
