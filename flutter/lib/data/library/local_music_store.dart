import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/plugin/plugin_providers.dart';
import '../models/models.dart';

/// 本地音乐支持的音频扩展名（与 iOS 导入 / 下载识别的格式一致）。
const List<String> supportedLocalAudioExtensions = [
  'mp3',
  'flac',
  'm4a',
  'wav',
  'ape',
  'ogg',
];

/// 一个待导入的本地文件（测试与 `PlatformFile` 共用同一套落盘逻辑）。
class LocalMusicSource {
  const LocalMusicSource({required this.name, required this.path});

  final String name;
  final String path;
}

/// 从文件名解析「歌手 - 歌名」；没有分隔符时整段作为歌名、歌手留空。
({String artists, String name}) parseLocalSongFileName(String fileName) {
  var base = fileName.split(RegExp(r'[/\\]')).last.trim();
  base = base.replaceFirst(RegExp(r'\.[A-Za-z0-9]{1,8}$'), '').trim();
  if (base.isEmpty) return (artists: '', name: '本地音乐');
  for (final separator in const [' - ', ' – ', ' — ', ' － ']) {
    final index = base.indexOf(separator);
    if (index <= 0) continue;
    final artists = base.substring(0, index).trim();
    final name = base.substring(index + separator.length).trim();
    if (artists.isNotEmpty && name.isNotEmpty) {
      return (artists: artists, name: name);
    }
  }
  return (artists: '', name: base);
}

/// 本地歌曲 id：由资源相对路径的稳定哈希得到，保证为正且跨进程一致。
int localMusicSongId(String relativePath) => stableHash('local:$relativePath');

final localMusicProvider = AsyncNotifierProvider<LocalMusicStore, List<Song>>(
  LocalMusicStore.new,
  // 目录读取失败（例如测试 / 无插件环境）不自动重试，避免残留定时器。
  retry: (retryCount, error) => null,
);

/// 本地导入音乐：文件复制到 `Documents/LocalMusic/`，索引保存到
/// 应用支持目录的 `local_music.json`（`{"version":1,"songs":[...]}`）。
class LocalMusicStore extends AsyncNotifier<List<Song>> {
  static const String indexFileName = 'local_music.json';
  static const String folderName = 'LocalMusic';

  @override
  Future<List<Song>> build() async {
    try {
      final support = await ref.read(appSupportDirectoryProvider);
      final file = File(_join(support.path, indexFileName));
      if (!await file.exists()) return const [];
      final decoded = jsonDecode(await file.readAsString());
      return asJsonMapList(asJsonMap(decoded)['songs'])
          .map(Song.fromJson)
          .where((song) => song.name.isNotEmpty && song.isLocal)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// 调起系统文件选择器导入音频文件；取消返回 0。
  Future<int> importFromPicker() async {
    // file_picker v13：FilePicker.pickFiles 为静态方法，返回 List<PlatformFile>，
    // 默认支持多选（allowMultiple / withData 等旧参数已移除）。
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: List<String>.from(supportedLocalAudioExtensions),
    );
    if (files.isEmpty) return 0;
    return importPickedFiles(files);
  }

  /// 导入 file_picker 选中的文件（优先按路径复制，content:// 时按字节流写入）。
  Future<int> importPickedFiles(List<PlatformFile> files) async {
    final musicDir = await _musicDirectory();
    final added = <Song>[];
    for (final file in files) {
      final name = file.name.trim();
      if (!_isSupportedFileName(name)) continue;
      File? target;
      try {
        target = await _uniqueTarget(musicDir, name);
        final sourcePath = file.path;
        if (sourcePath != null && sourcePath.isNotEmpty) {
          await File(sourcePath).copy(target.path);
        } else {
          final sink = target.openWrite();
          try {
            await sink.addStream(file.readAsByteStream());
          } finally {
            await sink.close();
          }
        }
        added.add(_songForTarget(target, name));
      } catch (_) {
        await _deleteQuietly(target);
      }
    }
    return _appendImported(added);
  }

  /// 从已知路径导入（测试 / 其他入口）；失败的文件跳过。
  Future<int> importLocalSources(List<LocalMusicSource> sources) async {
    final musicDir = await _musicDirectory();
    final added = <Song>[];
    for (final source in sources) {
      final name = source.name.trim();
      if (!_isSupportedFileName(name)) continue;
      File? target;
      try {
        target = await _uniqueTarget(musicDir, name);
        await File(source.path).copy(target.path);
        added.add(_songForTarget(target, name));
      } catch (_) {
        await _deleteQuietly(target);
      }
    }
    return _appendImported(added);
  }

  /// 移除歌曲：更新索引并删除音频文件。
  Future<void> removeSong(Song song) async {
    final current = state.asData?.value ?? const <Song>[];
    final next = current
        .where((item) => item.identityKey != song.identityKey)
        .toList();
    if (next.length == current.length) return;
    await _persist(next);
    state = AsyncData(next);
    final path = song.localPath;
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 文件已不存在或无权限时忽略，索引已移除
    }
  }

  Future<int> _appendImported(List<Song> added) async {
    if (added.isEmpty) return 0;
    final current = state.asData?.value ?? const <Song>[];
    final known = {for (final song in current) song.identityKey};
    final fresh = added
        .where((song) => known.add(song.identityKey))
        .toList(growable: false);
    if (fresh.isEmpty) return 0;
    final next = [...current, ...fresh];
    await _persist(next);
    state = AsyncData(next);
    return fresh.length;
  }

  Song _songForTarget(File target, String originalName) {
    final parsed = parseLocalSongFileName(originalName);
    final targetName = _baseName(target.path);
    return Song(
      id: localMusicSongId('$folderName/$targetName'),
      name: parsed.name,
      artists: parsed.artists,
      album: '',
      duration: 0,
      source: SongSource.netease,
      fee: 0,
      localPath: target.path,
    );
  }

  Future<Directory> _musicDirectory() async {
    final documents = await ref.read(appDocumentsDirectoryProvider);
    final dir = Directory(_join(documents.path, folderName));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> _persist(List<Song> songs) async {
    final support = await ref.read(appSupportDirectoryProvider);
    if (!await support.exists()) await support.create(recursive: true);
    final file = File(_join(support.path, indexFileName));
    await file.writeAsString(
      jsonEncode({
        'version': 1,
        'songs': songs.map((song) => song.toJson()).toList(),
      }),
      flush: true,
    );
  }

  Future<File> _uniqueTarget(Directory dir, String originalName) async {
    final safe = _safeFileName(originalName);
    final dot = safe.lastIndexOf('.');
    final extension = dot > 0 ? safe.substring(dot) : '';
    final base = dot > 0 ? safe.substring(0, dot) : safe;
    var candidate = File(_join(dir.path, safe));
    var index = 2;
    while (await candidate.exists()) {
      candidate = File(_join(dir.path, '$base ($index)$extension'));
      index += 1;
    }
    return candidate;
  }

  static bool _isSupportedFileName(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return false;
    return supportedLocalAudioExtensions.contains(
      name.substring(dot + 1).toLowerCase(),
    );
  }

  static String _safeFileName(String name) {
    var base = name.split(RegExp(r'[/\\]')).last.trim();
    base = base.replaceAll(RegExp(r'[\x00-\x1f<>:"|?*]'), '_').trim();
    if (base.isEmpty || base == '.' || base == '..') {
      base = 'local_${DateTime.now().microsecondsSinceEpoch}';
    }
    return base;
  }

  static Future<void> _deleteQuietly(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // ignore
    }
  }

  static String _baseName(String path) => path.split(RegExp(r'[/\\]')).last;

  static String _join(String directory, String name) =>
      directory.endsWith(Platform.pathSeparator)
      ? '$directory$name'
      : '$directory${Platform.pathSeparator}$name';
}
