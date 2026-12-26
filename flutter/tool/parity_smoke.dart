// Phase-1 parity 数据层手工冒烟：评论 / 歌手主页 / 专辑详情 / 云歌单（未登录）。
//
// 运行（flutter/ 目录下）：
//   dart run tool/parity_smoke.dart            # 全部平台
//   dart run tool/parity_smoke.dart netease    # 单平台：netease | qq | kugou
//
// 不登录、不打印任何 Cookie / 凭证。QQ 音乐在本机被风控（musicu 返回 2001/500003）属预期，
// 非 200 / 空结果不代表解析错误；酷狗 mobilecdn 域名在本机 TLS 证书不匹配，相关回退路径会被跳过。
import 'dart:io';

import 'package:glass_music/data/api/api_exception.dart';
import 'package:glass_music/data/api/kugou_api.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/api/qq_api.dart';
import 'package:glass_music/data/models/models.dart';

Future<void> main(List<String> args) async {
  final platform = args.isEmpty ? 'all' : args.first.toLowerCase();
  if (platform == 'all' || platform == 'netease') await _netease();
  if (platform == 'all' || platform == 'qq') await _qq();
  if (platform == 'all' || platform == 'kugou') await _kugou();
}

void _line(String text) => stdout.writeln(text);

Future<T?> _step<T>(String name, Future<T> Function() body) async {
  try {
    final result = await body();
    _line('  ✓ $name');
    return result;
  } on ApiException catch (error) {
    _line('  ✗ $name → ApiException(${error.code}): ${error.message}');
    return null;
  } catch (error) {
    _line('  ✗ $name → $error');
    return null;
  }
}

String _ids(Song song) => [
  if (song.neteaseArtistId != null) 'artistId=${song.neteaseArtistId}',
  if (song.neteaseAlbumId != null) 'albumId=${song.neteaseAlbumId}',
  if (song.qqSingerMid != null) 'singerMid=${song.qqSingerMid}',
  if (song.qqAlbumMid != null) 'albumMid=${song.qqAlbumMid}',
  if (song.kugouSingerId != null) 'singerId=${song.kugouSingerId}',
  if (song.kugouAudioId != null) 'audioId=${song.kugouAudioId}',
  if (song.kugouAlbumId != null) 'kugouAlbumId=${song.kugouAlbumId}',
].join(' ');

void _songs(String label, List<Song>? songs) {
  if (songs == null) return;
  final first = songs.firstOrNull;
  _line(
    '    $label: ${songs.length} 首${first == null ? '' : '，首曲《${first.name}》${_ids(first)}'}',
  );
}

void _printComments(SongCommentPage? page) {
  if (page == null) return;
  _line(
    '    total=${page.total} hot=${page.hot.length} comments=${page.comments.length} hasMore=${page.hasMore}',
  );
  final first = page.all.firstOrNull;
  if (first != null) {
    final text = first.content.length > 40
        ? '${first.content.substring(0, 40)}…'
        : first.content;
    _line(
      '    first: [${first.isHot ? 'hot' : 'new'}] ${first.nickname}: $text '
      '(likes=${first.likedCount}, time=${first.dateTime?.toIso8601String() ?? '-'}, replies=${first.replies.length})',
    );
  }
}

void _artists(List<ArtistBrief>? artists) {
  if (artists == null) return;
  _line(
    '    ${artists.length} 位：${artists.take(3).map((a) => '${a.name}#${a.id}').join(', ')}',
  );
}

void _artist(ArtistDetail? info) {
  if (info == null) return;
  _line(
    '    ${info.name} avatar=${info.avatarUrl != null} songs=${info.songCount} albums=${info.albumCount} mvs=${info.mvCount} desc=${info.description.length}字 alias=${info.alias}',
  );
}

void _albums(List<AlbumBrief>? albums) {
  if (albums == null) return;
  final first = albums.firstOrNull;
  _line(
    '    ${albums.length} 张${first == null ? '' : '，首张《${first.name}》 ${first.artistName} tracks=${first.trackCount} publish=${first.publishTime}'}',
  );
}

void _album(AlbumDetail? album) {
  if (album == null) return;
  final covers = album.songs.where((s) => s.coverUrl != null).length;
  _line(
    '    《${album.name}》 ${album.artistName} company=${album.company} songs=${album.songs.length} covers=$covers desc=${album.description.length}字',
  );
}

Future<void> _expectUnauthorized(
  String name,
  Future<Object?> Function() body,
) async {
  try {
    final result = await body();
    _line(
      '  ✗ $name → 期望 ApiException.unauthorized，实际返回 ${result.runtimeType}',
    );
  } on ApiException catch (error) {
    if (error.isUnauthorized) {
      _line('  ✓ $name → unauthorized（${error.message}）');
    } else {
      _line('  ✗ $name → ApiException(${error.code}): ${error.message}');
    }
  } catch (error) {
    _line('  ✗ $name → $error');
  }
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

Future<void> _netease() async {
  _line('\n== NetEase ==');
  final api = NetEaseApi();
  final songs = await _step(
    'searchSongs 周杰伦',
    () => api.searchSongs('周杰伦', limit: 5),
  );
  if (songs == null) return;
  _songs('搜索结果', songs);
  final song = songs.firstOrNull;
  if (song == null) return;

  _line('  comments(limit=20):');
  _printComments(
    await _step('commentPage offset=0', () => api.commentPage(song, limit: 20)),
  );
  _printComments(
    await _step(
      'commentPage offset=20',
      () => api.commentPage(song, limit: 20, offset: 20),
    ),
  );

  final artistId = song.neteaseArtistId;
  if (artistId != null) {
    _artist(
      await _step('artistInfo($artistId)', () => api.artistInfo(artistId)),
    );
    _songs(
      'artistSongs',
      await _step(
        'artistSongs($artistId, limit=120)',
        () => api.artistSongs(artistId, limit: 120, name: song.artists),
      ),
    );
    final albums = await _step(
      'artistAlbums($artistId)',
      () => api.artistAlbums(artistId),
    );
    _albums(albums);
    final firstAlbum = albums?.firstOrNull;
    if (firstAlbum != null) {
      _album(
        await _step(
          'albumDetail(${firstAlbum.id})',
          () => api.albumDetail(int.parse(firstAlbum.id)),
        ),
      );
    }
  }
  _artists(
    await _step('searchArtists 周杰伦', () => api.searchArtists('周杰伦', limit: 5)),
  );
  final albumId = song.neteaseAlbumId;
  if (albumId != null) {
    _album(
      await _step(
        'albumDetail($albumId)（搜索结果专辑）',
        () => api.albumDetail(albumId),
      ),
    );
  }

  final playlists = await _step(
    'searchPlaylists 华语',
    () => api.searchPlaylists('华语', limit: 2),
  );
  final playlist = playlists?.firstOrNull;
  if (playlist != null) {
    final detail = await _step(
      'playlistDetail(${playlist.id})',
      () => api.playlistDetail(playlist.id),
    );
    if (detail != null) {
      _line(
        '    《${detail.name}》by ${detail.creatorName} tracks=${detail.trackCount} songs=${detail.songs.length} tags=${detail.tags} desc=${detail.description.length}字 playCount=${detail.playCount}',
      );
    }
  }
  await _expectUnauthorized('userPlaylists（未登录）', () => api.userPlaylists());
  await _expectUnauthorized(
    'createPlaylist（未登录）',
    () => api.createPlaylist('smoke'),
  );
  await _expectUnauthorized('deletePlaylist（未登录）', () => api.deletePlaylist(1));
}

Future<void> _qq() async {
  _line('\n== QQ Music ==（本机 musicu 被风控，2001/500003 属预期）');
  final api = QQMusicApi();
  final songs = await _step(
    'searchSongs 周杰伦',
    () => api.searchSongs('周杰伦', limit: 5),
  );
  if (songs == null) return;
  _songs('搜索结果', songs);
  final song = songs.firstOrNull;
  if (song == null) return;

  _line('  comments(limit=20):');
  _printComments(
    await _step('commentPage offset=0', () => api.commentPage(song, limit: 20)),
  );
  _printComments(
    await _step(
      'commentPage offset=20',
      () => api.commentPage(song, limit: 20, offset: 20),
    ),
  );

  final artists = await _step(
    'searchArtists 周杰伦',
    () => api.searchArtists('周杰伦', limit: 5),
  );
  _artists(artists);
  final singerMid = song.qqSingerMid ?? artists?.firstOrNull?.id;
  if (singerMid != null && !singerMid.startsWith('qq-')) {
    _artist(
      await _step(
        'artistInfo($singerMid)',
        () => api.artistInfo(singerMid, name: song.artists),
      ),
    );
    _songs(
      'artistSongs（专辑聚合）',
      await _step(
        'artistSongs($singerMid, limit=60)',
        () => api.artistSongs(singerMid, name: song.artists, limit: 60),
      ),
    );
    _albums(
      await _step(
        'artistAlbums($singerMid)',
        () => api.artistAlbums(singerMid, name: song.artists),
      ),
    );
  }
  final albumMid = song.qqAlbumMid;
  if (albumMid != null) {
    final album = await _step(
      'albumDetail($albumMid)',
      () => api.albumDetail(albumMid),
    );
    if (album != null) {
      _line(
        '    《${album.name}》 ${album.artistName} company=${album.company} songs=${album.songs.length} desc=${album.description.length}字 singerMids=${album.songs.where((s) => s.qqSingerMid != null).length} publish=${album.publishTime}',
      );
    }
  }
  await _expectUnauthorized('userPlaylists（未登录）', () => api.userPlaylists());
  await _expectUnauthorized(
    'createPlaylist（未登录）',
    () => api.createPlaylist('smoke'),
  );
  await _expectUnauthorized('deletePlaylist（未登录）', () => api.deletePlaylist(1));
}

Future<void> _kugou() async {
  _line('\n== Kugou ==（本机 mobilecdn TLS 不匹配、mcomment 网关 502，回退旧版评论接口属预期）');
  final api = KugouMusicApi();
  final songs = await _step(
    'searchSongs 周杰伦',
    () => api.searchSongs('周杰伦', limit: 5),
  );
  if (songs == null) return;
  _songs('搜索结果', songs);
  final song = songs.firstOrNull;
  if (song == null) return;

  _line('  comments(limit=20):');
  _printComments(
    await _step('commentPage offset=0', () => api.commentPage(song, limit: 20)),
  );
  _printComments(
    await _step(
      'commentPage offset=20',
      () => api.commentPage(song, limit: 20, offset: 20),
    ),
  );

  final artists = await _step(
    'searchArtists 周杰伦',
    () => api.searchArtists('周杰伦', limit: 5),
  );
  _artists(artists);
  final singerId = song.kugouSingerId ?? artists?.firstOrNull?.id;
  if (singerId != null) {
    final info = await _step(
      'artistInfo($singerId)',
      () => api.artistInfo(singerId, name: song.artists),
    );
    _artist(info);
    final hot = await _step(
      'artistSongs($singerId, limit=100)',
      () => api.artistSongs(singerId, limit: 100),
    );
    if (hot != null) {
      _line(
        '    ${hot.length} 首 singerId=${hot.where((s) => s.kugouSingerId != null).length} audioId=${hot.where((s) => s.kugouAudioId != null).length} covers=${hot.where((s) => s.coverUrl != null).length} albumIds=${hot.where((s) => s.kugouAlbumId != null).length}',
      );
    }
    final albums = await _step(
      'artistAlbums($singerId, limit=10)',
      () => api.artistAlbums(singerId, limit: 10),
    );
    _albums(albums);
    final firstAlbum = albums?.firstOrNull;
    if (firstAlbum != null) {
      final album = await _step(
        'albumDetail(${firstAlbum.id})',
        () => api.albumDetail(firstAlbum.id),
      );
      if (album != null) {
        _line(
          '    《${album.name}》 ${album.artistName} songs=${album.songs.length} covers=${album.songs.where((s) => s.coverUrl != null).length} albumIds=${album.songs.where((s) => s.kugouAlbumId != null).length} desc=${album.description.length}字',
        );
      }
    }
  }
  await _expectUnauthorized('userPlaylists（未登录）', () => api.userPlaylists());
}
