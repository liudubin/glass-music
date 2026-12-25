import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_providers.dart';
import '../../data/models/models.dart';

typedef LyricKey = ({
  SongSource source,
  int id,
  String? qqMid,
  String? kugouHash,
  double duration,
});

final lyricProvider = FutureProvider.family<LyricData, LyricKey>((
  ref,
  key,
) async {
  switch (key.source) {
    case SongSource.netease:
      return ref.read(netEaseApiProvider).lyric(key.id);
    case SongSource.qq:
      final mid = key.qqMid;
      if (mid == null || mid.isEmpty) return const LyricData();
      return ref.read(qqMusicApiProvider).lyric(mid);
    case SongSource.kugou:
      return ref
          .read(kugouMusicApiProvider)
          .lyric(key.kugouHash ?? '', key.duration);
    case SongSource.plugin:
      return const LyricData();
  }
});
