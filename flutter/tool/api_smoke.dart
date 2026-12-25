import 'package:glass_music/data/api/kugou_api.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/api/qq_api.dart';
import 'package:glass_music/data/models/models.dart';

Future<void> main() async {
  final netease = NetEaseApi();
  try {
    final songs = await netease.searchSongs('周杰伦', limit: 3);
    print('netease search: ${songs.map((s) => '${s.name}/${s.artists}').toList()}');
    if (songs.isNotEmpty) {
      final audio = await netease.resolveSongUrl(songs.first, AudioQuality.standard);
      print('netease url ok: ${audio.url.substring(0, audio.url.length.clamp(0, 50))}...');
      final lyric = await netease.lyric(songs.first.id);
      print('netease lyric len=${lyric.lrc?.length}');
    }
    final charts = await netease.topLists();
    print('netease charts: ${charts.length} ${charts.take(2).map((c) => c.name).toList()}');
    final daily = await netease.dailyRecommend();
    print('netease daily: ${daily.length}');
    final hots = await netease.hotSearch();
    print('netease hot: $hots');
    final pls = await netease.searchPlaylists('周杰伦', limit: 2);
    print('netease playlists: ${pls.map((p) => p.name).toList()}');
  } catch (e, st) {
    print('netease FAILED: $e\n$st');
  }

  final qq = QQMusicApi();
  try {
    final songs = await qq.searchSongs('周杰伦', limit: 3);
    print('qq search: ${songs.map((s) => '${s.name}/${s.artists}/${s.qqMid}').toList()}');
    if (songs.isNotEmpty) {
      try {
        final audio = await qq.resolveSongUrl(songs.first, AudioQuality.standard);
        print('qq url ok: ${audio.url.substring(0, audio.url.length.clamp(0, 50))}...');
      } catch (e) {
        print('qq url FAILED: $e');
      }
      final lyric = await qq.lyric(songs.first.qqMid ?? '');
      print('qq lyric len=${lyric.lrc?.length}');
    }
    final charts = await qq.topLists();
    print('qq charts: ${charts.length} ${charts.take(2).map((c) => c.name).toList()}');
    final pls = await qq.recommendPlaylists(limit: 3);
    print('qq recommend: ${pls.map((p) => '${p.id}:${p.name}').toList()}');
  } catch (e, st) {
    print('qq FAILED: $e\n$st');
  }

  final kugou = KugouMusicApi();
  try {
    final songs = await kugou.searchSongs('周杰伦', limit: 3);
    print('kugou search: ${songs.map((s) => '${s.name}/${s.artists}').toList()}');
    if (songs.isNotEmpty) {
      try {
        final audio = await kugou.resolveSongUrl(songs.first, AudioQuality.standard);
        print('kugou url ok: ${audio.url.substring(0, audio.url.length.clamp(0, 50))}...');
      } catch (e) {
        print('kugou url FAILED: $e');
      }
      final lyric = await kugou.lyric(songs.first.kugouHash ?? '', songs.first.duration);
      print('kugou lyric len=${lyric.lrc?.length}');
    }
    final charts = await kugou.topLists();
    print('kugou charts: ${charts.length} ${charts.take(2).map((c) => c.name).toList()}');
    final pls = await kugou.recommendPlaylists(limit: 3);
    print('kugou recommend: ${pls.map((p) => '${p.id}:${p.name}').toList()}');
  } catch (e, st) {
    print('kugou FAILED: $e\n$st');
  }
}
