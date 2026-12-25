import 'package:glass_music/data/api/qq_api.dart';
import 'package:glass_music/data/models/models.dart';

Future<void> main() async {
  final qq = QQMusicApi();
  for (final keyword in ['周杰伦', '小苹果', '起风了', '平凡之路']) {
    try {
      final songs = await qq.searchSongs(keyword, limit: 5);
      print('$keyword -> ${songs.length} songs');
      for (final song in songs) {
        try {
          final audio = await qq.resolveSongUrl(song, AudioQuality.standard);
          print('  OK ${song.name} mid=${song.qqMid} media=${song.qqMediaMid} fee=${song.fee} br=${audio.br}');
          break;
        } catch (e) {
          print('  FAIL ${song.name} mid=${song.qqMid} media=${song.qqMediaMid} fee=${song.fee}: $e');
        }
      }
    } catch (e) {
      print('$keyword SEARCH FAILED: $e');
    }
  }
}
