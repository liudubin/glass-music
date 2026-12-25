import 'package:glass_music/data/api/kugou_api.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/api/qq_api.dart';

Future<void> main() async {
  final netease = NetEaseApi();
  try {
    final charts = await netease.topLists();
    if (charts.isNotEmpty) {
      final songs = await netease.playlistTracks(charts.first.id);
      print('netease chart ${charts.first.name}: ${songs.length} songs ${songs.take(2).map((s) => s.name).toList()}');
    }
    final playlists = await netease.recommendedPlaylists(loggedIn: false, limit: 2);
    if (playlists.isNotEmpty) {
      final songs = await netease.playlistTracks(playlists.first.id);
      print('netease playlist ${playlists.first.name}: ${songs.length} songs');
    }
  } catch (e) {
    print('netease FAILED: $e');
  }

  final qq = QQMusicApi();
  try {
    final charts = await qq.topLists();
    if (charts.isNotEmpty) {
      final songs = await qq.topListSongs(charts.first.id, limit: 5);
      print('qq chart ${charts.first.name}: ${songs.length} ${songs.map((s) => s.name).toList()}');
    }
  } catch (e) {
    print('qq chart FAILED: $e');
  }
  try {
    final playlists = await qq.recommendPlaylists(limit: 2);
    print('qq recommend count ${playlists.length}');
  } catch (e) {
    print('qq recommend FAILED: $e');
  }

  final kugou = KugouMusicApi();
  try {
    final charts = await kugou.topLists();
    if (charts.isNotEmpty) {
      final songs = await kugou.rankSongs(charts.first.id, limit: 5);
      print('kugou chart ${charts.first.name}: ${songs.length} ${songs.take(2).map((s) => '${s.name}/${s.kugouHash}').toList()}');
    }
  } catch (e) {
    print('kugou chart FAILED: $e');
  }
  try {
    final playlists = await kugou.recommendPlaylists(limit: 2);
    if (playlists.isNotEmpty) {
      final songs = await kugou.playlistSongs(playlists.first.id);
      print('kugou playlist ${playlists.first.name}: ${songs.length} ${songs.take(2).map((s) => s.name).toList()}');
    }
  } catch (e) {
    print('kugou playlist FAILED: $e');
  }
}
