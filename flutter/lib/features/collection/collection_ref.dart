import '../../data/models/models.dart';

/// 打开歌单 / 榜单详情页时传递的引用。
class CollectionRef {
  const CollectionRef({
    required this.source,
    required this.id,
    required this.name,
    this.coverUrl,
    this.isChart = false,
  });

  final SongSource source;
  final int id;
  final String name;
  final String? coverUrl;
  final bool isChart;
}
