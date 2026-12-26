import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/api/api_exception.dart';
import '../../data/models/models.dart';
import '../plugin/plugin_models.dart';

enum PlayMode { sequential, repeatOne, shuffle }

typedef SongUrlResolver = Future<ResolvedAudio> Function(
  Song song,
  AudioQuality quality,
);
typedef ListeningCallback = Future<void> Function(double seconds);
typedef PlayedCallback = Future<void> Function(Song song);

/// UI 使用的播放状态快照（不含播放进度，避免迷你播放器被 5Hz 进度刷屏）。
class PlaybackSnapshot {
  const PlaybackSnapshot({
    this.queue = const [],
    this.index = -1,
    this.playing = false,
    this.loading = false,
    this.mode = PlayMode.sequential,
    this.speed = 1.0,
    this.errorMessage,
    this.duration = Duration.zero,
    this.sleepRemaining,
    this.processing = AudioProcessingState.idle,
    this.volume = 1.0,
  });

  final List<Song> queue;
  final int index;
  final bool playing;
  final bool loading;
  final PlayMode mode;
  final double speed;
  final String? errorMessage;
  final Duration duration;
  final Duration? sleepRemaining;
  final AudioProcessingState processing;

  /// 应用内播放音量（0~1；Apple Music 皮肤「显示音量条」使用）。
  final double volume;

  Song? get currentSong =>
      (index >= 0 && index < queue.length) ? queue[index] : null;

  bool get hasPrevious => queue.length > 1;
  bool get hasNext => queue.length > 1;

  PlaybackSnapshot copyWith({
    List<Song>? queue,
    int? index,
    bool? playing,
    bool? loading,
    PlayMode? mode,
    double? speed,
    String? errorMessage,
    bool clearError = false,
    Duration? duration,
    Duration? sleepRemaining,
    bool clearSleepTimer = false,
    AudioProcessingState? processing,
    double? volume,
  }) {
    return PlaybackSnapshot(
      queue: queue ?? this.queue,
      index: index ?? this.index,
      playing: playing ?? this.playing,
      loading: loading ?? this.loading,
      mode: mode ?? this.mode,
      speed: speed ?? this.speed,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      duration: duration ?? this.duration,
      sleepRemaining: clearSleepTimer
          ? null
          : (sleepRemaining ?? this.sleepRemaining),
      processing: processing ?? this.processing,
      volume: volume ?? this.volume,
    );
  }
}

class PlayerPosition {
  const PlayerPosition({
    this.position = Duration.zero,
    this.duration = Duration.zero,
  });

  final Duration position;
  final Duration duration;
}

/// 下一首播放地址预解析缓存（对应 iOS `PlayerManager.prefetchedPlayback`）。
///
/// - 按 `identityKey + quality` 缓存；切歌时用 [take] 命中即直接起播，不再走解析；
/// - TTL 10 分钟（iOS `prefetchTTL`），最多保留 3 条；
/// - [invalidate] 用于队列 / 播放模式 / 音质变化；之后旧的在途解析结果会被丢弃；
/// - 解析失败静默忽略，切歌时仍走正常解析（失败则自动跳过）。
class NextTrackPrefetchCache {
  NextTrackPrefetchCache({
    required this.resolver,
    this.ttl = const Duration(minutes: 10),
    this.maxEntries = 3,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final SongUrlResolver resolver;
  final Duration ttl;
  final int maxEntries;
  final DateTime Function() _now;

  final Map<String, _PrefetchedAudio> _entries = {};
  final Map<String, Future<void>> _inFlight = {};
  int _generation = 0;

  static String keyFor(Song song, AudioQuality quality) =>
      '${song.identityKey}@${quality.name}';

  int get length {
    _prune();
    return _entries.length;
  }

  bool hasFresh(Song song, AudioQuality quality) {
    final entry = _entries[keyFor(song, quality)];
    if (entry == null) return false;
    if (_isFresh(entry)) return true;
    _entries.remove(keyFor(song, quality));
    return false;
  }

  bool _isFresh(_PrefetchedAudio entry) {
    final age = _now().difference(entry.createdAt);
    return age < ttl;
  }

  /// 开始（或复用进行中的）下一首解析；正在进行中的同 key 请求不会重复发起。
  Future<void> prefetch(Song song, AudioQuality quality) {
    final key = keyFor(song, quality);
    final existing = _entries[key];
    if (existing != null) {
      if (_isFresh(existing)) return Future<void>.value();
      _entries.remove(key);
    }
    final pending = _inFlight[key];
    if (pending != null) return pending;
    final generation = _generation;
    final future = _resolveAndStore(key, song, quality, generation);
    _inFlight[key] = future;
    future.whenComplete(() {
      if (identical(_inFlight[key], future)) _inFlight.remove(key);
    });
    return future;
  }

  Future<void> _resolveAndStore(
    String key,
    Song song,
    AudioQuality quality,
    int generation,
  ) async {
    try {
      final resolved = await resolver(song, quality);
      if (generation != _generation) return;
      _entries[key] = _PrefetchedAudio(resolved: resolved, createdAt: _now());
      _prune();
      while (_entries.length > maxEntries) {
        var oldestKey = _entries.keys.first;
        var oldest = _entries[oldestKey]!;
        for (final item in _entries.entries) {
          if (item.value.createdAt.isBefore(oldest.createdAt)) {
            oldestKey = item.key;
            oldest = item.value;
          }
        }
        _entries.remove(oldestKey);
      }
    } catch (_) {
      // 预解析失败不提示；真正切到该曲目时会走正常解析 / 自动跳过。
    }
  }

  /// 取出并消费匹配 quality 的缓存；过期或音质不匹配时丢弃。
  ResolvedAudio? take(Song song, AudioQuality quality) {
    final key = keyFor(song, quality);
    final entry = _entries.remove(key);
    if (entry == null) return null;
    if (!_isFresh(entry)) return null;
    return entry.resolved;
  }

  /// 音质设置变化：丢弃其他音质的缓存条目与在途请求（同音质条目保留）。
  void retainQuality(AudioQuality quality) {
    final suffix = '@${quality.name}';
    _entries.removeWhere((key, entry) => !key.endsWith(suffix));
    final staleKeys = _inFlight.keys
        .where((key) => !key.endsWith(suffix))
        .toList();
    if (staleKeys.isEmpty) return;
    _generation += 1;
    for (final key in staleKeys) {
      _inFlight.remove(key);
    }
  }

  /// 作废全部缓存并忽略所有在途解析结果（队列 / 模式 / 音质变更时调用）。
  void invalidate() {
    _generation += 1;
    _entries.clear();
    _inFlight.clear();
  }

  void _prune() {
    _entries.removeWhere((key, entry) => !_isFresh(entry));
  }
}

class _PrefetchedAudio {
  const _PrefetchedAudio({required this.resolved, required this.createdAt});

  final ResolvedAudio resolved;
  final DateTime createdAt;
}

/// 后台播放服务：audio_service handler + just_audio 播放器 + 队列/模式/倍速/睡眠定时/失败跳过。
class GlassAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  GlassAudioHandler({
    required this.resolver,
    required this.prefs,
    required this.onListening,
    required this.onPlayed,
  }) : androidEqualizer = Platform.isAndroid ? AndroidEqualizer() : null,
       _loudnessEnhancer = Platform.isAndroid
           ? AndroidLoudnessEnhancer()
           : null {
    _volume = _loadVolume();
    _playerStateSub = _player.playerStateStream.listen(_onPlayerState);
    _positionSub = _player.positionStream.listen(_onPlayerPosition);
    _durationSub = _player.durationStream.listen(_onPlayerDuration);
    _eventSub = _player.playbackEventStream.listen(
      (_) {},
      onError: (Object error, StackTrace stackTrace) =>
          _handlePlaybackError(error),
    );
    unawaited(_restoreState());
    unawaited(_setupAudioSession());
    _persistTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _savePosition(),
    );
    _listenFlushTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _flushListening(),
    );
  }

  static const _playModeKey = 'glass.player.playMode';
  static const _snapshotKey = 'glass.player.playbackState.v1';
  static const _positionKey = 'glass.player.playbackPosition.v1';
  static const _autoSkipKey = 'glass.playback.autoSkipOnFailure';
  static const _preloadNextKey = 'glass.playback.preloadNext';
  static const _volumeKey = 'glass.playback.volume';
  static const _mixOthersKey = 'glass.audio.mixothers.v1';

  final SongUrlResolver resolver;
  final SharedPreferences prefs;
  final ListeningCallback onListening;
  final PlayedCallback onPlayed;

  /// 本地已下载文件解析（由下载服务注入）；返回存在的文件路径时优先离线播放。
  Future<String?> Function(Song song)? localFileResolver;

  /// 每次新音源交给播放器后触发（均衡器等服务重新下发参数）。
  final List<Future<void> Function()> onAudioSourceAttached = [];

  /// 设备均衡器（仅 Android；由 just_audio 音频管线挂载）。
  final AndroidEqualizer? androidEqualizer;

  /// 响度增强（仅 Android；用于近似正前级增益）。
  final AndroidLoudnessEnhancer? _loudnessEnhancer;
  AndroidLoudnessEnhancer? get androidLoudnessEnhancer => _loudnessEnhancer;

  /// 播放器；均衡器 / 响度增强通过音频管线挂载（非 Android 平台不挂载）。
  late final AudioPlayer _player = AudioPlayer(
    audioPipeline: AudioPipeline(
      androidAudioEffects: [?androidEqualizer, ?_loudnessEnhancer],
    ),
  );

  final StreamController<PlaybackSnapshot> _stateController =
      StreamController<PlaybackSnapshot>.broadcast();
  final StreamController<PlayerPosition> _positionController =
      StreamController<PlayerPosition>.broadcast();

  Stream<PlaybackSnapshot> get states => _stateController.stream;
  Stream<PlayerPosition> get positions => _positionController.stream;

  PlaybackSnapshot _state = const PlaybackSnapshot();
  PlaybackSnapshot get currentState => _state;

  PlayerPosition get currentPosition =>
      PlayerPosition(position: _position, duration: _duration);

  List<Song> _queue = [];
  int _index = -1;
  PlayMode _mode = PlayMode.sequential;
  double _speed = 1.0;
  bool _loading = false;
  bool _playing = false;
  AudioProcessingState _processing = AudioProcessingState.idle;
  String? _error;
  String? _loadedSongKey;
  String? _snapshotId;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  int _loadGeneration = 0;
  int _consecutiveFailures = 0;
  double _volume = 1.0;

  /// 下一首解析缓存（自动跳过 / 手动切歌都会优先命中）。
  late final NextTrackPrefetchCache _prefetch = NextTrackPrefetchCache(
    resolver: resolver,
  );

  /// 当前预解析缓存条数（供诊断 / 测试）。
  int get prefetchedCount => _prefetch.length;
  DateTime? _listenStart;
  bool _resumeAfterInterruption = false;
  Timer? _sleepTimer;
  DateTime? _sleepEndsAt;
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<PlaybackEvent>? _eventSub;
  Timer? _persistTimer;
  Timer? _listenFlushTimer;

  Song? get currentSong =>
      (_index >= 0 && _index < _queue.length) ? _queue[_index] : null;

  bool get _hasLoadedCurrent =>
      _loadedSongKey != null && _loadedSongKey == currentSong?.identityKey;

  // MARK: - 初始化 / 恢复

  double _loadVolume() {
    final raw = prefs.get(_volumeKey);
    if (raw is num) return raw.toDouble().clamp(0.0, 1.0);
    return 1.0;
  }

  /// 用户切换「与其他音频同时播放」后重新下发音频会话配置（设置面板调用）。
  Future<void> refreshAudioSession() async {
    try {
      final session = await AudioSession.instance;
      await _applyAudioConfiguration(session);
    } catch (_) {
      // 音频会话配置失败不阻塞播放。
    }
  }

  Future<void> _applyAudioConfiguration(AudioSession session) async {
    final mixOthers = prefs.getBool(_mixOthersKey) ?? false;
    // 同时播放：Android 没有 iOS 的 mixWithOthers 类别选项，用
    // gainTransientMayDuck 近似——其他音频被压低音量但不会被暂停；
    // iOS 上使用 playback 类别 + mixWithOthers。
    late final AudioSessionConfiguration configuration;
    if (mixOthers) {
      configuration = AudioSessionConfiguration(
        avAudioSessionCategory: AVAudioSessionCategory.playback,
        avAudioSessionCategoryOptions:
            AVAudioSessionCategoryOptions.mixWithOthers,
        avAudioSessionMode: AVAudioSessionMode.defaultMode,
        androidAudioAttributes: const AndroidAudioAttributes(
          contentType: AndroidAudioContentType.music,
          usage: AndroidAudioUsage.media,
        ),
        androidAudioFocusGainType:
            AndroidAudioFocusGainType.gainTransientMayDuck,
        androidWillPauseWhenDucked: false,
      );
    } else {
      configuration = const AudioSessionConfiguration.music();
    }
    await session.configure(configuration);
  }

  Future<void> _setupAudioSession() async {
    try {
      final session = await AudioSession.instance;
      await _applyAudioConfiguration(session);
      session.interruptionEventStream.listen((event) {
        if (event.begin) {
          if (_player.playing) {
            _resumeAfterInterruption = true;
            unawaited(_player.pause());
          }
        } else if (_resumeAfterInterruption) {
          _resumeAfterInterruption = false;
          if (!_player.playing) unawaited(_safePlay());
        }
      });
      session.becomingNoisyEventStream.listen((_) {
        _resumeAfterInterruption = false;
        unawaited(_player.pause());
      });
    } catch (_) {
      // 音频会话配置失败不阻塞播放器初始化。
    }
  }

  Future<void> _restoreState() async {
    try {
      final modeRaw = prefs.getString(_playModeKey);
      _mode = PlayMode.values.firstWhere(
        (mode) => mode.name == modeRaw,
        orElse: () => PlayMode.sequential,
      );
      if (!(prefs.getBool('glass.playback.autoResumeLast') ?? true)) {
        _emitState();
        return;
      }
      final rawSnapshot = prefs.getString(_snapshotKey);
      if (rawSnapshot == null || rawSnapshot.trim().isEmpty) {
        _emitState();
        return;
      }
      final snapshot = asJsonMap(jsonDecode(rawSnapshot));
      final queue = asJsonMapList(snapshot['queue'])
          .map(Song.fromJson)
          .where((song) => song.name.isNotEmpty)
          .toList();
      if (queue.isEmpty) {
        _emitState();
        return;
      }
      var index = jsonInt(snapshot['currentIndex']);
      var position = jsonDouble(snapshot['progress']);
      var duration = jsonDouble(snapshot['duration']);
      _snapshotId = jsonTextOrNull(snapshot['id']);
      final rawPosition = prefs.getString(_positionKey);
      if (rawPosition != null &&
          rawPosition.isNotEmpty &&
          _snapshotId != null) {
        final savedPosition = asJsonMap(jsonDecode(rawPosition));
        if (jsonText(savedPosition['snapshotID']) == _snapshotId) {
          final savedIndex = jsonInt(savedPosition['currentIndex'], index);
          if (savedIndex >= 0 && savedIndex < queue.length) {
            index = savedIndex;
            position = jsonDouble(savedPosition['progress'], position);
            duration = jsonDouble(savedPosition['duration'], duration);
          }
        }
      }
      if (index < 0 || index >= queue.length) index = 0;
      _queue = queue;
      _index = index;
      _position = _durationFromSeconds(position);
      _duration = _durationFromSeconds(
        duration > 0 ? duration : queue[index].duration,
      );
      _syncQueueAndMediaItem();
      _emitState();
    } catch (_) {
      _emitState();
    }
  }

  // MARK: - 单曲加载

  Duration _durationFromSeconds(double seconds) {
    if (!seconds.isFinite || seconds <= 0) return Duration.zero;
    return Duration(milliseconds: (seconds * 1000).round());
  }

  MediaItem _mediaItemFor(Song song) {
    return MediaItem(
      id: song.identityKey,
      title: song.name,
      artist: song.artists,
      album: song.album,
      duration: _durationFromSeconds(song.duration),
      artUri: song.coverUrl == null ? null : Uri.tryParse(song.coverUrl!),
    );
  }

  void _syncQueueAndMediaItem() {
    queue.add(_queue.map(_mediaItemFor).toList(growable: false));
    final song = currentSong;
    if (song != null) mediaItem.add(_mediaItemFor(song));
  }

  Future<void> _loadCurrent({
    bool autoPlay = true,
    Duration initialPosition = Duration.zero,
  }) async {
    final song = currentSong;
    if (song == null) return;
    final generation = ++_loadGeneration;
    _loading = true;
    _error = null;
    _loadedSongKey = null;
    _position = initialPosition;
    _duration = _durationFromSeconds(song.duration);
    _syncQueueAndMediaItem();
    _emitState();
    _emitPosition();

    try {
      final quality = AudioQuality.fromStorage(
        prefs.getString(AudioQuality.storageKey),
      );
      // 音质设置变化时先作废旧音质的预解析结果。
      _prefetch.retainQuality(quality);
      // 已下载 / 本地导入的文件优先，命中时完全不触发网络解析（离线也能起播）。
      String? localPath;
      try {
        localPath = await localFileResolver?.call(song);
      } catch (_) {
        localPath = null;
      }
      final hasLocalFile = localPath != null && await File(localPath).exists();
      ResolvedAudio? resolved;
      if (!hasLocalFile) {
        // 下一首预解析命中：直接使用缓存的地址，不再走网络解析。
        final prefetched = _prefetch.take(song, quality);
        resolved = prefetched ?? await resolver(song, quality);
        if (generation != _loadGeneration ||
            currentSong?.identityKey != song.identityKey) {
          return;
        }
      }
      final mediaItem = _mediaItemFor(song);
      final AudioSource source;
      if (hasLocalFile) {
        source = AudioSource.file(localPath, tag: mediaItem);
      } else {
        // 第三方音源 / 插件可能要求特定请求头（UA / Referer / Cookie）
        final headers = resolved is ResolvedAudioWithHeaders
            ? resolved.headers
            : null;
        source = AudioSource.uri(
          Uri.parse(resolved!.url),
          headers: (headers == null || headers.isEmpty) ? null : headers,
          tag: mediaItem,
        );
      }
      await _player.setAudioSource(source, initialPosition: initialPosition);
      for (final hook in onAudioSourceAttached.toList()) {
        unawaited(hook());
      }
      await _player.setSpeed(_speed);
      try {
        await _player.setVolume(_volume);
      } catch (_) {
        // 音量下发失败不影响起播。
      }
      if (generation != _loadGeneration ||
          currentSong?.identityKey != song.identityKey) {
        return;
      }
      _loadedSongKey = song.identityKey;
      _loading = false;
      _position = _player.position;
      final playerDuration = _player.duration;
      if (playerDuration != null && playerDuration > Duration.zero) {
        _duration = playerDuration;
      }
      _consecutiveFailures = 0;
      _error = null;
      unawaited(onPlayed(song));
      _emitState();
      _emitPosition();
      if (autoPlay) unawaited(_safePlay());
      // 当前歌已就绪：后台解析下一首地址，供手动切歌 / 自动跳过直接使用。
      _schedulePrefetchUpcoming();
    } catch (error) {
      if (generation != _loadGeneration) return;
      _loading = false;
      _handleFailure(_friendlyError(error));
    }
  }

  String _friendlyError(Object error) {
    final text = error.toString();
    if (error is ApiException) return error.message;
    if (error is PluginException) return error.message;
    if (text.contains('SocketException') ||
        text.contains('Failed host lookup')) {
      return '网络连接失败，请检查网络';
    }
    return text.replaceFirst(RegExp(r'^(Exception|Error):\s*'), '');
  }

  Future<void> _safePlay() async {
    try {
      await _player.play();
    } catch (error) {
      _handlePlaybackError(error);
    }
  }

  void _handleFailure(String message) {
    _error = message;
    _loading = false;
    _emitState();
    if (!(prefs.getBool(_autoSkipKey) ?? true)) return;
    if (_queue.length <= 1) return;
    _consecutiveFailures += 1;
    if (_consecutiveFailures >= 3) {
      _consecutiveFailures = 0;
      _error = '连续 3 首歌曲无法播放，请检查登录状态 / 音质设置或更换音源';
      _emitState();
      unawaited(_player.pause());
      return;
    }
    final next = _nextIndex();
    if (next == null || next == _index) return;
    _index = next;
    _loadedSongKey = null;
    _position = Duration.zero;
    _duration = _durationFromSeconds(currentSong?.duration ?? 0);
    _emitState();
    unawaited(_loadCurrent(autoPlay: true));
  }

  void _handlePlaybackError(Object error) {
    _handleFailure(_friendlyError(error));
  }

  // MARK: - 播放器事件

  void _onPlayerState(PlayerState playerState) {
    _playing = playerState.playing;
    _processing = switch (playerState.processingState) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };
    _updateListening(playerState);
    _emitState();
    _broadcastPlaybackState();
    if (playerState.processingState == ProcessingState.completed) {
      _onCompleted();
    }
  }

  void _onPlayerPosition(Duration position) {
    if (!_hasLoadedCurrent) return;
    _position = position;
    _emitPosition();
    _broadcastPlaybackState();
  }

  void _onPlayerDuration(Duration? duration) {
    if (!_hasLoadedCurrent || duration == null) return;
    if (duration > Duration.zero) {
      _duration = duration;
      _emitState();
      _emitPosition();
    }
  }

  void _onCompleted() {
    if (_queue.isEmpty) return;
    if (_mode == PlayMode.repeatOne) {
      unawaited(_player.seek(Duration.zero));
      unawaited(_safePlay());
      return;
    }
    final next = _nextIndex();
    if (next == null) return;
    _index = next;
    _position = Duration.zero;
    _duration = _durationFromSeconds(currentSong?.duration ?? 0);
    _loadedSongKey = null;
    _emitState();
    unawaited(_loadCurrent(autoPlay: true));
  }

  /// 当前歌就绪后预解析「下一首」（iOS `schedulePrefetchUpcoming`）。
  /// 随机模式没有确定的下一首，不预解析；单曲循环 / 队列只有一首时也不预解析。
  void _schedulePrefetchUpcoming() {
    if (!(prefs.getBool(_preloadNextKey) ?? true)) return;
    if (_mode == PlayMode.shuffle) return;
    final nextIndex = _nextIndex();
    if (nextIndex == null) return;
    final next = _queue[nextIndex];
    if (next.identityKey == currentSong?.identityKey) return;
    final quality = AudioQuality.fromStorage(
      prefs.getString(AudioQuality.storageKey),
    );
    unawaited(_prefetch.prefetch(next, quality));
  }

  int? _nextIndex() {
    if (_queue.isEmpty) return null;
    if (_queue.length == 1) return 0;
    if (_mode == PlayMode.shuffle) {
      var next = _index;
      for (var attempt = 0; attempt < 8 && next == _index; attempt++) {
        next = Random().nextInt(_queue.length);
      }
      if (next == _index) next = (_index + 1) % _queue.length;
      return next;
    }
    return (_index + 1) % _queue.length;
  }

  int? _previousIndex() {
    if (_queue.isEmpty) return null;
    if (_queue.length == 1) return 0;
    return (_index - 1 + _queue.length) % _queue.length;
  }

  // MARK: - 状态输出 / 通知栏

  void _emitState() {
    _state = PlaybackSnapshot(
      queue: List.unmodifiable(_queue),
      index: _index,
      playing: _playing,
      loading: _loading,
      mode: _mode,
      speed: _speed,
      errorMessage: _error,
      duration: _duration,
      sleepRemaining: _sleepRemaining(),
      processing: _processing,
      volume: _volume,
    );
    if (!_stateController.isClosed) _stateController.add(_state);
    _broadcastPlaybackState();
  }

  void _emitPosition() {
    if (_positionController.isClosed) return;
    _positionController.add(
      PlayerPosition(position: _position, duration: _duration),
    );
  }

  void _broadcastPlaybackState() {
    final controls = <MediaControl>[
      MediaControl.skipToPrevious,
      if (_playing) MediaControl.pause else MediaControl.play,
      MediaControl.skipToNext,
    ];
    playbackState.add(
      PlaybackState(
        controls: controls,
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: _processing,
        playing: _playing,
        updatePosition: _position,
        speed: _speed,
        queueIndex: _index >= 0 ? _index : null,
        repeatMode: switch (_mode) {
          PlayMode.repeatOne => AudioServiceRepeatMode.one,
          PlayMode.shuffle => AudioServiceRepeatMode.none,
          PlayMode.sequential => AudioServiceRepeatMode.all,
        },
        shuffleMode: _mode == PlayMode.shuffle
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
        errorMessage: _error,
      ),
    );
  }

  // MARK: - 持久化

  Future<void> _saveSnapshot() async {
    if (_queue.isEmpty || _index < 0 || _index >= _queue.length) return;
    try {
      final id = _snapshotId ?? _newId();
      _snapshotId = id;
      await prefs.setString(
        _snapshotKey,
        jsonEncode({
          'queue': _queue.map((song) => song.toJson()).toList(),
          'currentIndex': _index,
          'progress': _position.inMilliseconds / 1000.0,
          'duration': _duration.inMilliseconds / 1000.0,
          'savedAt':
              DateTime.now().millisecondsSinceEpoch / 1000.0 - 978307200.0,
          'id': id,
        }),
      );
      await _savePosition();
    } catch (_) {
      // ignore persistence errors
    }
  }

  Future<void> _savePosition() async {
    if (_snapshotId == null || _queue.isEmpty) return;
    try {
      await prefs.setString(
        _positionKey,
        jsonEncode({
          'snapshotID': _snapshotId,
          'currentIndex': _index,
          'progress': _position.inMilliseconds / 1000.0,
          'duration': _duration.inMilliseconds / 1000.0,
        }),
      );
    } catch (_) {
      // ignore persistence errors
    }
  }

  static String _newId() {
    final random = Random();
    return List.generate(
      16,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
  }

  // MARK: - 听歌时长

  void _updateListening(PlayerState state) {
    final counting =
        state.playing && state.processingState == ProcessingState.ready;
    if (counting) {
      _listenStart ??= DateTime.now();
    } else {
      _flushListening();
    }
  }

  void _flushListening() {
    final start = _listenStart;
    if (start == null) return;
    _listenStart = null;
    final seconds = DateTime.now().difference(start).inMilliseconds / 1000.0;
    if (seconds > 0.2) unawaited(onListening(seconds));
    if (_playing && _processing == AudioProcessingState.ready) {
      _listenStart = DateTime.now();
    }
  }

  // MARK: - 对外控制

  Future<void> playQueue(
    List<Song> songs, {
    int startIndex = 0,
    bool autoPlay = true,
  }) async {
    final queue = songs.where((song) => song.name.isNotEmpty).toList();
    if (queue.isEmpty) return;
    _queue = queue;
    _prefetch.invalidate();
    _index = startIndex.clamp(0, queue.length - 1);
    _position = Duration.zero;
    _duration = _durationFromSeconds(queue[_index].duration);
    _loadedSongKey = null;
    _error = null;
    _consecutiveFailures = 0;
    _snapshotId = null;
    _syncQueueAndMediaItem();
    _emitState();
    _emitPosition();
    await _saveSnapshot();
    await _loadCurrent(autoPlay: autoPlay);
  }

  Future<void> playNow(Song song) async {
    _prefetch.invalidate();
    final existing = _queue.indexWhere(
      (item) => item.identityKey == song.identityKey,
    );
    if (existing >= 0) {
      _index = existing;
    } else {
      _queue = [..._queue, song];
      _index = _queue.length - 1;
    }
    _position = Duration.zero;
    _duration = _durationFromSeconds(song.duration);
    _loadedSongKey = null;
    _error = null;
    _consecutiveFailures = 0;
    _snapshotId = null;
    _syncQueueAndMediaItem();
    _emitState();
    _emitPosition();
    await _saveSnapshot();
    await _loadCurrent(autoPlay: true);
  }

  Future<void> enqueue(List<Song> songs, {bool next = false}) async {
    if (songs.isEmpty) return;
    final items = songs.where((song) => song.name.isNotEmpty).toList();
    if (items.isEmpty) return;
    _prefetch.invalidate();
    if (next && _index >= 0) {
      _queue = [..._queue]..insertAll(_index + 1, items);
    } else {
      _queue = [..._queue, ...items];
    }
    _syncQueueAndMediaItem();
    _emitState();
    await _saveSnapshot();
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _prefetch.invalidate();
    final removingCurrent = index == _index;
    _queue = [..._queue]..removeAt(index);
    if (_queue.isEmpty) {
      _index = -1;
      _loadedSongKey = null;
      await _player.stop();
      _emitState();
      _emitPosition();
      return;
    }
    if (index < _index) {
      _index -= 1;
    } else if (removingCurrent) {
      _index = _index.clamp(0, _queue.length - 1);
      _loadedSongKey = null;
      _position = Duration.zero;
      _duration = _durationFromSeconds(currentSong?.duration ?? 0);
      _syncQueueAndMediaItem();
      _emitState();
      _emitPosition();
      await _saveSnapshot();
      await _loadCurrent(autoPlay: _playing);
      return;
    }
    _syncQueueAndMediaItem();
    _emitState();
    await _saveSnapshot();
  }

  Future<void> clearQueue() async {
    _prefetch.invalidate();
    _queue = [];
    _index = -1;
    _loadedSongKey = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    await _player.stop();
    queue.add(const []);
    await prefs.remove(_snapshotKey);
    await prefs.remove(_positionKey);
    _snapshotId = null;
    _emitState();
    _emitPosition();
  }

  Future<void> setMode(PlayMode mode) async {
    _mode = mode;
    // 播放模式变化会改变「下一首」，预解析结果作废。
    _prefetch.invalidate();
    await prefs.setString(_playModeKey, mode.name);
    _emitState();
  }

  /// 设置应用内播放音量（0~1，持久化到 `glass.playback.volume`）。
  Future<void> setVolume(double value) async {
    if (!value.isFinite) return;
    _volume = value.clamp(0.0, 1.0).toDouble();
    try {
      await _player.setVolume(_volume);
    } catch (_) {
      // 没有加载音源时只记住音量，加载后会重新下发。
    }
    try {
      await prefs.setDouble(_volumeKey, _volume);
    } catch (_) {
      // ignore persistence errors
    }
    _emitState();
  }

  /// 作废下一首预解析缓存（音质设置在设置页变更后可调用；取用时也会校验音质）。
  void invalidatePrefetchCache() => _prefetch.invalidate();

  Future<void> cycleMode() async {
    switch (_mode) {
      case PlayMode.sequential:
        await setMode(PlayMode.repeatOne);
      case PlayMode.repeatOne:
        await setMode(PlayMode.shuffle);
      case PlayMode.shuffle:
        await setMode(PlayMode.sequential);
    }
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (!speed.isFinite || speed <= 0) return;
    _speed = speed;
    try {
      await _player.setSpeed(speed);
    } catch (_) {
      // 没有加载音源时只需记住倍速，加载后会重新下发
    }
    _emitState();
  }

  void setSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndsAt = duration == null ? null : DateTime.now().add(duration);
    if (_sleepEndsAt == null) {
      _emitState();
      return;
    }
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final endsAt = _sleepEndsAt;
      if (endsAt == null) return;
      final remaining = endsAt.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        _sleepTimer?.cancel();
        _sleepTimer = null;
        _sleepEndsAt = null;
        unawaited(_player.pause());
        _emitState();
      } else {
        _emitState();
      }
    });
    _emitState();
  }

  Duration? _sleepRemaining() {
    final endsAt = _sleepEndsAt;
    if (endsAt == null) return null;
    final remaining = endsAt.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  @override
  Future<void> play() async {
    if (currentSong == null) return;
    if (!_hasLoadedCurrent) {
      await _loadCurrent(autoPlay: true, initialPosition: _position);
    } else {
      await _safePlay();
    }
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    _flushListening();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_hasLoadedCurrent) {
      await _player.seek(position);
    } else {
      _position = position;
      _emitPosition();
    }
  }

  @override
  Future<void> skipToNext() async {
    final next = _nextIndex();
    if (next == null) return;
    _index = next;
    _position = Duration.zero;
    _duration = _durationFromSeconds(currentSong?.duration ?? 0);
    _loadedSongKey = null;
    _error = null;
    _syncQueueAndMediaItem();
    _emitState();
    _emitPosition();
    await _saveSnapshot();
    await _loadCurrent(autoPlay: true);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    final previous = _previousIndex();
    if (previous == null) return;
    _index = previous;
    _position = Duration.zero;
    _duration = _durationFromSeconds(currentSong?.duration ?? 0);
    _loadedSongKey = null;
    _error = null;
    _syncQueueAndMediaItem();
    _emitState();
    _emitPosition();
    await _saveSnapshot();
    await _loadCurrent(autoPlay: true);
  }

  /// 释放播放器资源（当前仅供测试 / 退出时显式调用，audio_service 不会自动调用）。
  Future<void> shutdown() async {
    await _playerStateSub?.cancel();
    await _positionSub?.cancel();
    await _durationSub?.cancel();
    await _eventSub?.cancel();
    _persistTimer?.cancel();
    _listenFlushTimer?.cancel();
    _sleepTimer?.cancel();
    await _player.stop();
    await _stateController.close();
    await _positionController.close();
  }

  @override
  Future<void> stop() async {
    _flushListening();
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndsAt = null;
    await _player.stop();
    _playing = false;
    _processing = AudioProcessingState.idle;
    _loadedSongKey = null;
    _emitState();
    await _savePosition();
    await super.stop();
  }
}
