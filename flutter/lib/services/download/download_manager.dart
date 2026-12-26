import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/settings_controller.dart';
import '../../data/api/api_exception.dart';
import '../../data/api/api_providers.dart';
import '../../data/models/models.dart';
import '../plugin/plugin_models.dart';
import '../plugin/plugin_providers.dart';

/// 下载状态。
enum DownloadStatus { queued, downloading, paused, failed, done }

/// 一个下载项（进行中 / 已完成 / 暂停 / 失败），同时是持久化索引里的一条记录。
class DownloadItem {
  const DownloadItem({
    required this.id,
    required this.song,
    required this.quality,
    required this.createdAt,
    this.status = DownloadStatus.queued,
    this.path,
    this.partialPath,
    this.size = 0,
    this.received = 0,
    this.total = 0,
    this.actualQuality,
    this.sourceName,
    this.error,
  });

  /// `<platform>-<id>` 经文件名安全化后的标识，也是文件名主体。
  final String id;
  final Song song;

  /// 请求音质（官方档位）。
  final AudioQuality quality;

  /// 实际拿到的第三方档位（来源可能自动降级）。
  final ThirdPartyAudioQuality? actualQuality;
  final String? sourceName;
  final DateTime createdAt;
  final DownloadStatus status;

  /// 完成后的绝对路径。
  final String? path;

  /// 未完成时的 `.part` 临时文件路径（暂停后保留以便续传）。
  final String? partialPath;
  final int size;
  final int received;

  /// <= 0 表示服务器没给总长度。
  final int total;
  final String? error;

  String get title => song.name;
  String get artist => song.artists;

  double? get fraction {
    if (total <= 0) return null;
    return (received / total).clamp(0.0, 1.0);
  }

  /// 目标音质不可用，已自动降级。
  bool get downgraded =>
      actualQuality != null &&
      actualQuality != ThirdPartyAudioQuality.fromAudioQuality(quality);

  bool get isActive =>
      status == DownloadStatus.queued || status == DownloadStatus.downloading;

  String get fileName {
    final target = path ?? partialPath;
    if (target == null) return id;
    final separator = target.lastIndexOf(Platform.pathSeparator);
    return separator < 0 ? target : target.substring(separator + 1);
  }

  DownloadItem copyWith({
    Song? song,
    AudioQuality? quality,
    ThirdPartyAudioQuality? actualQuality,
    String? sourceName,
    DownloadStatus? status,
    String? path,
    String? partialPath,
    int? size,
    int? received,
    int? total,
    String? error,
    bool clearError = false,
    bool clearPartial = false,
  }) {
    return DownloadItem(
      id: id,
      song: song ?? this.song,
      quality: quality ?? this.quality,
      actualQuality: actualQuality ?? this.actualQuality,
      sourceName: sourceName ?? this.sourceName,
      createdAt: createdAt,
      status: status ?? this.status,
      path: path ?? this.path,
      partialPath: clearPartial ? null : (partialPath ?? this.partialPath),
      size: size ?? this.size,
      received: received ?? this.received,
      total: total ?? this.total,
      error: clearError ? null : (error ?? this.error),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'song': song.toJson(),
    'quality': quality.name,
    if (actualQuality != null) 'actualQuality': actualQuality!.rawValue,
    if (sourceName != null) 'sourceName': sourceName,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'status': status.name,
    if (path != null) 'path': path,
    if (partialPath != null) 'partialPath': partialPath,
    'size': size,
    'received': received,
    'total': total,
    if (error != null) 'error': error,
  };

  factory DownloadItem.fromJson(Map<String, dynamic> json) {
    final song = Song.fromJson(asJsonMap(json['song']));
    final status = DownloadStatus.values.firstWhere(
      (value) => value.name == jsonText(json['status']),
      orElse: () => DownloadStatus.failed,
    );
    return DownloadItem(
      id: jsonText(json['id']).isEmpty
          ? DownloadManager.safeFileId(song)
          : jsonText(json['id']),
      song: song,
      quality: AudioQuality.fromStorage(jsonTextOrNull(json['quality'])),
      actualQuality: ThirdPartyAudioQuality.fromSourceValue(
        jsonTextOrNull(json['actualQuality']),
      ),
      sourceName: jsonTextOrNull(json['sourceName']),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        jsonInt(json['createdAt'], DateTime.now().millisecondsSinceEpoch),
      ),
      // App 重启后进行中的任务已丢失：有临时文件则视为暂停可续传，否则失败
      status:
          (status == DownloadStatus.queued ||
              status == DownloadStatus.downloading)
          ? (jsonTextOrNull(json['partialPath']) != null
                ? DownloadStatus.paused
                : DownloadStatus.failed)
          : status,
      path: jsonTextOrNull(json['path']),
      partialPath: jsonTextOrNull(json['partialPath']),
      size: jsonInt(json['size']),
      received: jsonInt(json['received']),
      total: jsonInt(json['total']),
      error: jsonTextOrNull(json['error']),
    );
  }

  /// 文件名安全化：保留 Unicode 字母 / 数字 / 下划线 / 连字符，其余替换为 `_`。
  static String safeName(String value) =>
      value.replaceAll(RegExp(r'[^\p{L}\p{N}_\-]', unicode: true), '_');
}

/// 下载地址解析结果（iOS `ResolvedDownloadURL`）。
class ResolvedDownloadUrl {
  const ResolvedDownloadUrl({
    required this.url,
    required this.actualQuality,
    this.sourceName,
    this.headers = const {},
  });

  final Uri url;
  final ThirdPartyAudioQuality actualQuality;
  final String? sourceName;
  final Map<String, String> headers;
}

/// 下载地址解析器：优先第三方音源，其次官方接口（iOS `DownloadManager.resolveURL`）。
typedef DownloadUrlResolver = Future<ResolvedDownloadUrl?> Function(
  Song song,
  ThirdPartyAudioQuality quality,
);

class DownloadState {
  const DownloadState({
    this.items = const [],
    this.downloadQuality = AudioQuality.exhigh,
    this.batchTotal = 0,
    this.batchDone = 0,
  });

  /// 按创建时间倒序（最新在前）。
  final List<DownloadItem> items;

  /// 下载音质（独立于播放音质；存储值与 iOS `glass.downloadAudioQuality` 一致，默认 320k）。
  final AudioQuality downloadQuality;
  final int batchTotal;
  final int batchDone;

  List<DownloadItem> get active =>
      items.where((item) => item.isActive).toList();

  List<DownloadItem> get completed =>
      items.where((item) => item.status == DownloadStatus.done).toList();

  DownloadItem? byId(String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  DownloadItem? bySong(Song song) => byId(DownloadManager.safeFileId(song));

  DownloadState copyWith({
    List<DownloadItem>? items,
    AudioQuality? downloadQuality,
    int? batchTotal,
    int? batchDone,
  }) {
    return DownloadState(
      items: items ?? this.items,
      downloadQuality: downloadQuality ?? this.downloadQuality,
      batchTotal: batchTotal ?? this.batchTotal,
      batchDone: batchDone ?? this.batchDone,
    );
  }
}

/// 顶部横幅数据：进行中的下载 + 批量进度。
class DownloadBanner {
  const DownloadBanner({
    required this.active,
    required this.batchTotal,
    required this.batchDone,
  });

  final List<DownloadItem> active;
  final int batchTotal;
  final int batchDone;

  /// 所有活动任务的总进度（服务器未给长度时按 0 计）。
  double get fraction {
    if (active.isEmpty) return 0;
    final fractions = active.map((item) => item.fraction ?? 0).toList();
    return fractions.reduce((a, b) => a + b) / fractions.length;
  }

  DownloadItem? get current => active.isEmpty ? null : active.first;
}

/// 下载目录：`<应用文档目录>/Downloads`，文件放在 `<Downloads>/<platform>/<safe id>.<ext>`。
final downloadsDirectoryProvider = Provider<Future<Directory>>((ref) async {
  final docs = await ref.watch(appDocumentsDirectoryProvider);
  return Directory('${docs.path}${Platform.pathSeparator}Downloads');
});

/// 下载地址解析器（测试可 override 以避免真实网络请求）。
///
/// 与播放共用同一套优先级（iOS `PlayerManager` + `UnblockService`）：
/// - 第三方音源：官方地址失败（或源模式为「优先第三方」）时按名称 + 歌手匹配解锁；
/// - 官方音源：默认先解析官方地址，失败且解锁开启时再尝试第三方。
/// 之前这里无条件先走 `unblock`，导致普通免费歌曲也被第三方慢速地址接管而超时。
final downloadUrlResolverProvider = Provider<DownloadUrlResolver>((ref) {
  final pluginManager = ref.read(pluginManagerProvider.notifier);

  Future<ResolvedDownloadUrl?> official(
    Song song,
    ThirdPartyAudioQuality quality,
  ) async {
    final ResolvedAudio audio;
    switch (song.source) {
      case SongSource.qq:
        audio = await ref
            .read(qqMusicApiProvider)
            .resolveSongUrl(song, quality.glassQuality);
      case SongSource.kugou:
        audio = await ref
            .read(kugouMusicApiProvider)
            .resolveSongUrl(song, quality.glassQuality);
      case SongSource.netease:
        audio = await ref
            .read(netEaseApiProvider)
            .resolveSongUrl(song, quality.glassQuality);
      case SongSource.plugin:
        return null;
    }
    final url = Uri.tryParse(audio.url);
    if (url == null || url.host.isEmpty) return null;
    var actual = quality;
    if (audio.quality != null) {
      actual = ThirdPartyAudioQuality.fromAudioQuality(audio.quality!);
    }
    return ResolvedDownloadUrl(url: url, actualQuality: actual);
  }

  Future<ResolvedDownloadUrl?> thirdParty(
    Song song,
    ThirdPartyAudioQuality quality, {
    Set<String> excludedHosts = const {},
  }) async {
    if (song.source == SongSource.plugin) {
      final audio = await pluginManager.mediaSource(song, quality.glassQuality);
      if (audio == null) return null;
      final url = Uri.tryParse(audio.url);
      if (url == null || url.host.isEmpty) return null;
      return ResolvedDownloadUrl(
        url: url,
        actualQuality: quality,
        sourceName: audio.sourceName,
        headers: audio.headers,
      );
    }
    final resolved = await pluginManager.unblock(
      song,
      quality,
      excludedHosts: excludedHosts,
    );
    if (resolved == null) return null;
    final url = Uri.tryParse(resolved.url.toString());
    if (url == null || url.host.isEmpty) return null;
    return ResolvedDownloadUrl(
      url: url,
      actualQuality: resolved.quality,
      sourceName: resolved.source,
      headers: resolved.headers,
    );
  }

  return (Song song, ThirdPartyAudioQuality quality) async {
    final status = ref.read(unblockStatusProvider);
    final hasSources = status.runtimeAvailable && status.hasEnabledSources;

    if (song.source == SongSource.plugin) {
      return thirdParty(song, quality);
    }
    if (hasSources && status.preferThirdParty) {
      try {
        final resolved = await thirdParty(song, quality);
        if (resolved != null) return resolved;
      } catch (_) {
        // 第三方不可用时回退官方地址
      }
    }
    try {
      final resolved = await official(song, quality);
      if (resolved != null) return resolved;
    } catch (_) {
      if (!hasSources || !status.unblockEnabled) rethrow;
    }
    if (hasSources && status.unblockEnabled) {
      try {
        return await thirdParty(song, quality);
      } catch (_) {
        return null;
      }
    }
    return null;
  };
});

/// 歌曲下载管理：排队 / 下载 / 暂停 / 续传 / 重试 / 删除，索引持久化到 `Downloads/index.json`。
final downloadManagerProvider =
    NotifierProvider<DownloadManager, DownloadState>(DownloadManager.new);

/// 顶部进度横幅（没有进行中的下载时为 null）。
final downloadBannerProvider = Provider<DownloadBanner?>((ref) {
  final state = ref.watch(downloadManagerProvider);
  if (state.active.isEmpty && state.batchTotal <= 0) return null;
  return DownloadBanner(
    active: state.active,
    batchTotal: state.batchTotal,
    batchDone: state.batchDone,
  );
});

class DownloadManager extends Notifier<DownloadState> {
  /// 下载音质存储键（与 iOS 相同；值为第三方档位 rawValue，如 `320k`）。
  static const qualityStorageKey = ThirdPartyAudioQuality.downloadStorageKey;
  static const indexFileName = 'index.json';

  static const int maxConcurrent = 2;

  final Map<String, CancelToken> _tokens = {};
  final List<String> _queue = [];
  int _running = 0;
  Future<Directory>? _directory;
  Future<void>? _persisting;
  Timer? _batchTimer;

  @override
  DownloadState build() {
    ref.onDispose(() {
      for (final token in _tokens.values) {
        token.cancel('disposed');
      }
      _batchTimer?.cancel();
    });
    unawaited(_restore());
    final prefs = ref.watch(sharedPreferencesProvider);
    return DownloadState(
      downloadQuality: _qualityFromStorage(prefs.getString(qualityStorageKey)),
    );
  }

  static AudioQuality _qualityFromStorage(String? raw) {
    final thirdParty = ThirdPartyAudioQuality.fromSourceValue(raw);
    if (thirdParty == null) return AudioQuality.exhigh;
    return thirdParty.glassQuality;
  }

  Future<Directory> _dir() {
    final existing = _directory;
    if (existing != null) return existing;
    final created = ref.read(downloadsDirectoryProvider);
    _directory = created;
    return created;
  }

  File _indexFile(Directory dir) =>
      File('${dir.path}${Platform.pathSeparator}$indexFileName');

  /// 平台子目录名（与 identityKey 的平台前缀一致）。
  static String platformFolder(Song song) => song.source.name;

  /// 文件名主体：`<platform>-<id>` 安全化。
  static String safeFileId(Song song) =>
      DownloadItem.safeName(song.identityKey);

  /// 已下载文件应所在的绝对路径（不一定存在）。
  Future<String?> localFilePathFor(Song song) async {
    final item = state.bySong(song);
    if (item != null &&
        item.status == DownloadStatus.done &&
        item.path != null) {
      return item.path;
    }
    // 索引丢失时按命名规则兜底查找
    try {
      final dir = await _dir();
      final folder = Directory(
        '${dir.path}${Platform.pathSeparator}${platformFolder(song)}',
      );
      if (!await folder.exists()) return null;
      final prefix = safeFileId(song);
      await for (final entity in folder.list()) {
        if (entity is File) {
          final name = entity.uri.pathSegments.last;
          final dot = name.lastIndexOf('.');
          if (dot > 0 &&
              name.substring(0, dot) == prefix &&
              !name.endsWith('.part')) {
            return entity.path;
          }
        }
      }
    } catch (_) {
      // 目录不可读视为无本地文件
    }
    return null;
  }

  /// 本地文件存在时返回文件，否则 null（播放器用它决定走本地还是网络）。
  Future<File?> localFileFor(Song song) async {
    final path = await localFilePathFor(song);
    if (path == null) return null;
    final file = File(path);
    return await file.exists() ? file : null;
  }

  // MARK: - 持久化

  Future<void> _restore() async {
    try {
      final dir = await _dir();
      final file = _indexFile(dir);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      final items = asJsonList(asJsonMap(decoded)['items'])
          .map((item) => DownloadItem.fromJson(asJsonMap(item)))
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (!ref.mounted) return;
      state = state.copyWith(items: items);
    } catch (_) {
      // 索引损坏则视为空
    }
  }

  void _persistSoon() {
    _persisting = _persistAfter(_persisting);
  }

  /// 等待待写入的索引落盘（退出前 / 测试用）。
  Future<void> flushPersistence() async {
    final pending = _persisting;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {
        // 忽略写入失败
      }
    }
  }

  Future<void> _persistAfter(Future<void>? previous) async {
    if (previous != null) {
      try {
        await previous;
      } catch (_) {
        // 上一轮写入失败不影响本次
      }
    }
    try {
      final dir = await _dir();
      await dir.create(recursive: true);
      final items = state.items
          .where(
            (item) =>
                item.status == DownloadStatus.done ||
                item.status == DownloadStatus.paused ||
                item.status == DownloadStatus.failed,
          )
          .map((item) => item.toJson())
          .toList();
      await _indexFile(
        dir,
      ).writeAsString(jsonEncode({'version': 1, 'items': items}), flush: true);
    } catch (_) {
      // 持久化失败不影响内存状态
    }
  }

  // MARK: - 设置

  Future<void> setDownloadQuality(AudioQuality quality) async {
    state = state.copyWith(downloadQuality: quality);
    await ref
        .read(sharedPreferencesProvider)
        .setString(
          qualityStorageKey,
          ThirdPartyAudioQuality.fromAudioQuality(quality).rawValue,
        );
  }

  // MARK: - 操作

  /// 下载一首歌（同曲已在队列 / 已完成时直接返回现有记录）。
  Future<DownloadItem> download(Song song, {AudioQuality? quality}) async {
    final id = safeFileId(song);
    final existing = state.byId(id);
    if (existing != null) {
      if (existing.status == DownloadStatus.done) return existing;
      if (existing.isActive) return existing;
    }
    final item = DownloadItem(
      id: id,
      song: song,
      quality: quality ?? state.downloadQuality,
      createdAt: DateTime.now(),
    );
    _replace(item);
    _enqueue(item.id);
    return item;
  }

  /// 批量下载（榜单 / 歌单「下载全部」）：横幅显示 总数 / 已完成数。
  Future<List<DownloadItem>> downloadAll(
    List<Song> songs, {
    AudioQuality? quality,
  }) async {
    final items = <DownloadItem>[];
    for (final song in songs) {
      items.add(await download(song, quality: quality));
    }
    final batch = items
        .where((item) => item.status != DownloadStatus.done)
        .length;
    if (batch > 0) {
      state = state.copyWith(
        batchTotal: state.batchTotal + batch,
        batchDone: 0,
      );
    }
    return items;
  }

  Future<void> pause(String id) async {
    final item = state.byId(id);
    if (item == null || !item.isActive) return;
    _queue.remove(id);
    _tokens[id]?.cancel('paused');
    if (item.status == DownloadStatus.queued) {
      _replace(
        item.copyWith(
          status: DownloadStatus.paused,
          error: '已暂停',
          clearError: true,
        ),
      );
    }
  }

  Future<void> resume(String id) async {
    final item = state.byId(id);
    if (item == null || item.isActive) return;
    _replace(
      item.copyWith(
        status: DownloadStatus.queued,
        received: 0,
        total: 0,
        clearError: true,
      ),
    );
    _enqueue(id);
  }

  /// 取消并移除记录（删除临时文件）。
  Future<void> cancel(String id) async {
    _queue.remove(id);
    _tokens[id]?.cancel('cancelled');
    final item = state.byId(id);
    if (item != null) {
      await _deletePartial(item);
    }
    state = state.copyWith(
      items: state.items.where((item) => item.id != id).toList(),
    );
    _persistSoon();
  }

  Future<void> retry(String id) => resume(id);

  /// 删除已下载文件与记录。
  Future<void> delete(String id) async {
    _queue.remove(id);
    _tokens[id]?.cancel('deleted');
    final item = state.byId(id);
    if (item != null) {
      await _deletePartial(item);
      final path = item.path;
      if (path != null) {
        try {
          final file = File(path);
          if (await file.exists()) await file.delete();
        } catch (_) {
          // 文件已被移走
        }
      }
    }
    state = state.copyWith(
      items: state.items.where((item) => item.id != id).toList(),
    );
    _persistSoon();
  }

  Future<void> _deletePartial(DownloadItem item) async {
    final partial = item.partialPath;
    if (partial == null) return;
    try {
      final file = File(partial);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // ignore
    }
  }

  /// 取消后：有临时文件则标记为暂停（可续传），否则回到失败 / 保持原状态。
  Future<void> _markPaused(DownloadItem item) async {
    if (!ref.mounted) return;
    String? partialPath;
    try {
      final dir = await _dir();
      final partial = File(
        '${dir.path}${Platform.pathSeparator}${platformFolder(item.song)}'
        '${Platform.pathSeparator}${item.id}.part',
      );
      if (await partial.exists() && await partial.length() > 0) {
        partialPath = partial.path;
      }
    } catch (_) {
      partialPath = null;
    }
    if (partialPath == null) {
      _update(item.id, (current) {
        return current.copyWith(
          status: DownloadStatus.paused,
          received: 0,
          total: 0,
          clearPartial: true,
          error: '已暂停，续传时将重新下载',
        );
      });
    } else {
      _update(item.id, (current) {
        return current.copyWith(
          status: DownloadStatus.paused,
          received: 0,
          total: 0,
          partialPath: partialPath,
          clearError: true,
        );
      });
    }
    _persistSoon();
  }

  // MARK: - 队列

  void _replace(DownloadItem item) {
    final items = state.items
        .where((existing) => existing.id != item.id)
        .toList();
    items.insert(0, item);
    state = state.copyWith(items: items);
  }

  void _update(String id, DownloadItem Function(DownloadItem) transform) {
    final item = state.byId(id);
    if (item == null) return;
    _replace(transform(item));
  }

  void _enqueue(String id) {
    if (!_queue.contains(id)) _queue.add(id);
    unawaited(_drain());
  }

  Future<void> _drain() async {
    while (_running < maxConcurrent && _queue.isNotEmpty) {
      final id = _queue.removeAt(0);
      final item = state.byId(id);
      if (item == null || item.status != DownloadStatus.queued) continue;
      _running += 1;
      unawaited(
        _run(item).whenComplete(() {
          _running -= 1;
          unawaited(_drain());
        }),
      );
    }
  }

  void _finishBatchOne() {
    if (state.batchTotal <= 0) return;
    state = state.copyWith(
      batchDone: (state.batchDone + 1).clamp(0, state.batchTotal),
    );
    if (state.batchDone >= state.batchTotal) {
      // 批量结束后保留几秒「已完成」再清零，让横幅显示一下收尾
      _batchTimer?.cancel();
      _batchTimer = Timer(const Duration(milliseconds: 2500), () {
        state = state.copyWith(batchTotal: 0, batchDone: 0);
      });
    }
  }

  // MARK: - 下载执行

  Future<void> _run(DownloadItem initial, {bool resuming = false}) async {
    final id = initial.id;
    final token = CancelToken();
    _tokens[id] = token;
    _update(
      id,
      (item) =>
          item.copyWith(status: DownloadStatus.downloading, clearError: true),
    );
    final chain = ThirdPartyAudioQuality.fromAudioQuality(initial.quality)
        .fallbackChain;
    var lastError = '下载失败';
    try {
      for (var index = 0; index < chain.length; index++) {
        final quality = chain[index];
        final resolved = await ref.read(downloadUrlResolverProvider)(
          initial.song,
          quality,
        );
        if (resolved == null) {
          lastError = '无法解析播放地址（可能为 VIP 歌曲或音源不可用）';
          continue;
        }
        if (token.isCancelled) return;
        try {
          final item = await _downloadToFile(
            initial,
            resolved,
            token,
            resuming: resuming && index == 0,
          );
          if (item != null) {
            _replace(item);
            _persistSoon();
            _finishBatchOne();
            return;
          }
          return; // 已取消（暂停）
        } on DownloadValidationException catch (error) {
          lastError = error.message;
          continue;
        } on DioException catch (error) {
          if (token.isCancelled) {
            await _markPaused(initial);
            return;
          }
          lastError =
              '下载失败：${error.type == DioExceptionType.badResponse ? 'HTTP ${error.response?.statusCode ?? -1}' : describeDownloadError(error)}';
          continue;
        }
      }
      _update(
        id,
        (item) => item.copyWith(
          status: DownloadStatus.failed,
          error: lastError,
          clearPartial: true,
        ),
      );
      _persistSoon();
      _finishBatchOne();
    } catch (error) {
      // 解析地址时抛错（VIP / 无版权 / 音源异常）也必须落到失败态，否则条目会卡在「下载中」。
      if (token.isCancelled) {
        await _markPaused(initial);
      } else {
        final message = error is ApiException ? error.message : '下载失败：$error';
        _update(
          id,
          (item) => item.copyWith(
            status: DownloadStatus.failed,
            error: message,
            clearPartial: true,
          ),
        );
        _persistSoon();
        _finishBatchOne();
      }
    } finally {
      _tokens.remove(id);
    }
  }

  /// 流式下载到 `<safe id>.part`，校验为有效音频后改名为 `<safe id>.<ext>`。
  /// 返回完成后的记录；被取消时返回 null（调用方根据 token 决定状态）。
  Future<DownloadItem?> _downloadToFile(
    DownloadItem item,
    ResolvedDownloadUrl resolved,
    CancelToken token, {
    required bool resuming,
  }) async {
    final dir = await _dir();
    final folder = Directory(
      '${dir.path}${Platform.pathSeparator}${platformFolder(item.song)}',
    );
    await folder.create(recursive: true);
    final partial = File(
      '${folder.path}${Platform.pathSeparator}${item.id}.part',
    );
    var existing = 0;
    if (resuming && await partial.exists()) {
      existing = await partial.length();
    } else if (await partial.exists()) {
      await partial.delete();
    }
    final headers = <String, String>{
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:80.0) Gecko/20100101 Firefox/80.0',
      ...resolved.headers,
    };
    _applyPlatformHeaders(headers, resolved.url);
    if (existing > 0) headers['Range'] = 'bytes=$existing-';
    final dio = ref.read(pluginDioProvider);
    final response = await dio.getUri<ResponseBody>(
      resolved.url,
      cancelToken: token,
      options: Options(
        headers: headers,
        responseType: ResponseType.stream,
        sendTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        validateStatus: (status) =>
            status != null && (status == 200 || status == 206),
      ),
    );
    final status = response.statusCode ?? 0;
    if (status == 200) existing = 0; // 服务器不支持续传，从头写入
    final contentType = response.headers.value(Headers.contentTypeHeader) ?? '';
    if (_isTextContent(contentType)) {
      throw const DownloadValidationException('返回内容不是有效音频');
    }
    final total =
        int.tryParse(
          response.headers.value(Headers.contentLengthHeader) ?? '',
        ) ??
        0;
    final raf = await partial.open(
      mode: existing > 0 ? FileMode.append : FileMode.write,
    );
    var received = existing;
    var lastEmit = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      final stream = response.data?.stream;
      if (stream == null) throw const DownloadValidationException('返回内容不是有效音频');
      await for (final chunk in stream) {
        await raf.writeFrom(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastEmit).inMilliseconds >= 250) {
          lastEmit = now;
          final snapshot = received;
          _update(
            item.id,
            (current) => current.copyWith(received: snapshot, total: total),
          );
        }
      }
    } finally {
      await raf.close();
    }
    if (token.isCancelled) {
      await _markPaused(item);
      return null;
    }
    final size = await partial.length();
    await _validateAudioFile(partial, size, contentType);
    final ext = fileExtensionFor(
      contentType: contentType,
      url: resolved.url,
      quality: resolved.actualQuality,
    );
    final target = File(
      '${folder.path}${Platform.pathSeparator}${item.id}.$ext',
    );
    if (await target.exists()) await target.delete();
    await partial.rename(target.path);
    return item.copyWith(
      status: DownloadStatus.done,
      path: target.path,
      partialPath: null,
      clearPartial: true,
      size: size,
      received: size,
      total: size > 0 ? size : total,
      actualQuality: resolved.actualQuality,
      sourceName: resolved.sourceName,
      clearError: true,
    );
  }

  /// QQ / 酷狗 CDN 需要 Referer 与登录 Cookie（不记录日志）。
  void _applyPlatformHeaders(Map<String, String> headers, Uri url) {
    final host = url.host.toLowerCase();
    final isQQ =
        host.contains('qq.com') ||
        host.contains('qqmusic') ||
        host.contains('ptqqmusic') ||
        host.contains('gitv.tv');
    final isKugou = host.contains('kugou') || host.contains('kgimg.com');
    try {
      if (isQQ) {
        headers['Referer'] = 'https://y.qq.com/';
        final cookie = ref.read(qqMusicApiProvider).cookieHeader;
        if (cookie.isNotEmpty) headers['Cookie'] = cookie;
      } else if (isKugou) {
        headers['Referer'] = 'https://www.kugou.com/';
        final cookie = ref.read(kugouMusicApiProvider).cookieHeader;
        if (cookie.isNotEmpty) headers['Cookie'] = cookie;
      }
    } catch (_) {
      // API Provider 不可用（测试 / 未登录）时仅带 Referer
    }
  }

  static bool _isTextContent(String contentType) {
    final lower = contentType.toLowerCase();
    return lower.contains('text/') ||
        lower.contains('json') ||
        lower.contains('html');
  }

  /// 防止接口返回 HTTP 200 的 JSON/HTML 错误页被保存为歌曲（iOS `isUsableAudioFile`）。
  static Future<void> _validateAudioFile(
    File file,
    int size,
    String contentType,
  ) async {
    if (_isTextContent(contentType) || size <= 1024) {
      throw const DownloadValidationException('返回内容不是有效音频');
    }
    final raf = await file.open();
    try {
      final prefix = await raf.read(64);
      final text = utf8
          .decode(prefix, allowMalformed: true)
          .trim()
          .toLowerCase();
      if (text.startsWith('{') ||
          text.startsWith('[') ||
          text.startsWith('<html') ||
          text.startsWith('<!doctype')) {
        throw const DownloadValidationException('返回内容不是有效音频');
      }
    } finally {
      await raf.close();
    }
  }

  /// 扩展名：响应 MIME → URL 路径 → 音质默认值（iOS `fileExtension(for:response:quality:)`）。
  static String fileExtensionFor({
    String contentType = '',
    Uri? url,
    ThirdPartyAudioQuality quality = ThirdPartyAudioQuality.kb320,
  }) {
    final mime = contentType.toLowerCase();
    if (mime.contains('flac')) return 'flac';
    if (mime.contains('mpeg') || mime.contains('mp3')) return 'mp3';
    if (mime.contains('mp4') || mime.contains('m4a')) return 'm4a';
    if (mime.contains('aac')) return 'aac';
    if (mime.contains('ogg')) return 'ogg';
    if (mime.contains('wav')) return 'wav';
    const known = {'mp3', 'm4a', 'flac', 'aac', 'ogg', 'wav'};
    if (url != null && url.pathSegments.isNotEmpty) {
      final segment = url.pathSegments.last;
      final dot = segment.lastIndexOf('.');
      if (dot >= 0) {
        final ext = segment.substring(dot + 1).toLowerCase();
        if (known.contains(ext)) return ext;
      }
    }
    return quality.defaultFileExtension;
  }
}

class DownloadValidationException implements Exception {
  const DownloadValidationException(this.message);
  final String message;
  @override
  String toString() => message;
}

String describeDownloadError(Object error) {
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
        return '连接超时';
      case DioExceptionType.sendTimeout:
        return '请求超时';
      case DioExceptionType.receiveTimeout:
        return '响应超时';
      case DioExceptionType.connectionError:
        return '网络连接失败';
      case DioExceptionType.badCertificate:
        return '证书校验失败';
      case DioExceptionType.badResponse:
        return 'HTTP ${error.response?.statusCode ?? -1}';
      case DioExceptionType.cancel:
        return '已取消';
      case DioExceptionType.transformTimeout:
        return '转换超时';
      case DioExceptionType.unknown:
        break;
    }
    return error.error?.toString() ?? '网络请求失败';
  }
  if (error is ApiException) return error.message;
  final text = error.toString();
  return text.replaceFirst(RegExp(r'^(Exception|Error):\s*'), '');
}
