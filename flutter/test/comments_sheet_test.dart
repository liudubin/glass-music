import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/theme/glass_theme.dart';
import 'package:glass_music/core/widgets/glass_kit.dart';
import 'package:glass_music/data/api/api_exception.dart';
import 'package:glass_music/data/api/api_providers.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/comments/comments_sheet.dart';
import 'package:glass_music/features/media/glass_sheet_widgets.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 伪造网易云评论接口：按 offset 返回预设页面，并记录每次请求的 offset。
class _FakeNetEaseApi extends NetEaseApi {
  _FakeNetEaseApi(this.pages);

  final Future<SongCommentPage> Function(int offset) pages;
  final List<int> offsets = [];

  @override
  Future<SongCommentPage> commentPage(
    Song song, {
    int limit = 20,
    int offset = 0,
  }) {
    offsets.add(offset);
    return pages(offset);
  }
}

const _song = Song(
  id: 1,
  name: '测试歌曲',
  artists: '测试歌手',
  album: '测试专辑',
  duration: 200,
  source: SongSource.netease,
);

const _hashedQQSong = Song(
  id: 123456789012,
  name: 'QQ 智能盒歌曲',
  artists: '歌手',
  album: '专辑',
  duration: 180,
  source: SongSource.qq,
);

SongComment _comment(int index, {bool hot = false}) => SongComment(
  id: '$index',
  content: '评论内容 $index',
  nickname: '用户 $index',
  time: DateTime.now().millisecondsSinceEpoch,
  likedCount: index,
  isHot: hot,
);

Future<_FakeNetEaseApi> _pumpSheet(
  WidgetTester tester, {
  required _FakeNetEaseApi api,
  Song song = _song,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [netEaseApiProvider.overrideWithValue(api)],
      child: MaterialApp(
        theme: GlassTheme.light(GlassAccent.amber),
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(body: CommentsSheet(song: song)),
      ),
    ),
  );
  await tester.pump();
  return api;
}

/// 等待数据到达后的setState与有限的过渡动画（评论区数据态没有无限动画）。
Future<void> _settle(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 400));

void main() {
  group('canViewComments', () {
    test('supports netease / kugou and real QQ ids', () {
      expect(
        canViewComments(
          const Song(
            id: 1,
            name: 'a',
            artists: '',
            album: '',
            duration: 0,
            source: SongSource.netease,
          ),
        ),
        isTrue,
      );
      expect(
        canViewComments(
          const Song(
            id: 1,
            name: 'a',
            artists: '',
            album: '',
            duration: 0,
            source: SongSource.kugou,
          ),
        ),
        isTrue,
      );
      expect(
        canViewComments(
          const Song(
            id: 123456,
            name: 'a',
            artists: '',
            album: '',
            duration: 0,
            source: SongSource.qq,
          ),
        ),
        isTrue,
      );
    });

    test('rejects hashed QQ ids and plugin songs', () {
      expect(canViewComments(_hashedQQSong), isFalse);
      expect(
        canViewComments(
          const Song(
            id: 1,
            name: 'a',
            artists: '',
            album: '',
            duration: 0,
            source: SongSource.plugin,
          ),
        ),
        isFalse,
      );
    });
  });

  group('formatCommentTime', () {
    final now = DateTime(2026, 12, 26, 15, 30);
    test(
      'today shows clock time, same year shows month-day, older shows date',
      () {
        expect(
          formatCommentTime(DateTime(2026, 12, 26, 9, 5), now: now),
          '09:05',
        );
        expect(formatCommentTime(DateTime(2026, 1, 3), now: now), '01-03');
        expect(
          formatCommentTime(DateTime(2024, 11, 20), now: now),
          '2024-11-20',
        );
      },
    );
  });

  testWidgets('shows a loading state while the first page loads', (
    tester,
  ) async {
    final completer = Completer<SongCommentPage>();
    final api = await _pumpSheet(
      tester,
      api: _FakeNetEaseApi((_) => completer.future),
    );

    expect(find.byType(GlassLoadingState), findsOneWidget);
    expect(api.offsets, [0]);

    completer.complete(const SongCommentPage());
    await tester.pump();
    await _settle(tester);
    expect(find.byType(GlassLoadingState), findsNothing);
    expect(find.text('暂无评论'), findsOneWidget);
  });

  testWidgets('shows the empty state when the song has no comments', (
    tester,
  ) async {
    await _pumpSheet(
      tester,
      api: _FakeNetEaseApi((_) async => const SongCommentPage()),
    );
    await _settle(tester);

    expect(find.text('暂无评论'), findsOneWidget);
    expect(find.byType(GlassSegmentedControl), findsNothing);
    expect(find.text('加载更多'), findsNothing);
    // 歌曲头部仍然可见。
    expect(find.text('测试歌曲'), findsOneWidget);
    expect(find.text('测试歌手'), findsOneWidget);
  });

  testWidgets('shows the error state with the platform message and retries', (
    tester,
  ) async {
    var fail = true;
    final api = await _pumpSheet(
      tester,
      api: _FakeNetEaseApi(
        (_) async => fail
            ? throw ApiException('网络异常')
            : SongCommentPage(
                total: 1,
                comments: [_comment(2)],
                hasMore: false,
              ),
      ),
    );
    await _settle(tester);

    expect(find.byType(GlassErrorState), findsOneWidget);
    expect(find.textContaining('评论加载失败'), findsOneWidget);
    expect(find.textContaining('网络异常'), findsOneWidget);
    expect(api.offsets, [0]);

    fail = false;
    await tester.tap(find.text('重试'));
    await tester.pump();
    await _settle(tester);

    expect(api.offsets, [0, 0]);
    expect(find.byType(GlassErrorState), findsNothing);
    expect(find.text('评论内容 2'), findsOneWidget);
  });

  testWidgets('splits hot and latest comments into tabs and loads more', (
    tester,
  ) async {
    final api = await _pumpSheet(
      tester,
      api: _FakeNetEaseApi(
        (offset) async => offset == 0
            ? SongCommentPage(
                total: 50,
                hot: [_comment(1, hot: true)],
                comments: [_comment(2), _comment(3)],
                hasMore: true,
              )
            : SongCommentPage(
                total: 50,
                comments: [_comment(4)],
                hasMore: false,
              ),
      ),
    );
    await _settle(tester);

    // 有热评时显示分栏，默认停在「精彩评论」。
    expect(find.byType(GlassSegmentedControl), findsOneWidget);
    expect(find.text('精彩评论'), findsOneWidget);
    expect(find.text('最新评论'), findsOneWidget);
    expect(find.text('热评'), findsOneWidget);
    expect(find.text('评论内容 1'), findsOneWidget);
    expect(find.text('评论内容 2'), findsNothing);
    expect(find.text('评论 · 50'), findsOneWidget);

    await tester.tap(find.text('最新评论'));
    await _settle(tester);
    expect(find.text('评论内容 2'), findsOneWidget);
    expect(find.text('评论内容 3'), findsOneWidget);
    expect(find.text('加载更多'), findsOneWidget);

    await tester.tap(find.text('加载更多'));
    await tester.pump();
    await _settle(tester);
    expect(api.offsets, [0, 20]);
    expect(find.text('评论内容 4'), findsOneWidget);
    expect(find.text('加载更多'), findsNothing);
  });

  testWidgets(
    'keeps loaded comments and offers retry when loading more fails',
    (tester) async {
      var loadMoreFails = true;
      final api = await _pumpSheet(
        tester,
        api: _FakeNetEaseApi((offset) async {
          if (offset == 0) {
            return SongCommentPage(
              total: 0,
              comments: [_comment(2)],
              hasMore: true,
            );
          }
          if (loadMoreFails) throw ApiException('网络异常');
          return SongCommentPage(
            total: 0,
            comments: [_comment(5)],
            hasMore: false,
          );
        }),
      );
      await _settle(tester);
      expect(find.byType(GlassSegmentedControl), findsNothing);

      await tester.tap(find.text('加载更多'));
      await tester.pump();
      await _settle(tester);
      expect(find.text('评论内容 2'), findsOneWidget);
      expect(find.text('加载失败'), findsOneWidget);

      loadMoreFails = false;
      await tester.tap(find.text('重试'));
      await tester.pump();
      await _settle(tester);
      expect(api.offsets, [0, 20, 20]);
      expect(find.text('评论内容 5'), findsOneWidget);
      expect(find.text('加载更多'), findsNothing);
    },
  );

  testWidgets('explains unsupported QQ hashed ids without requesting', (
    tester,
  ) async {
    final api = await _pumpSheet(
      tester,
      song: _hashedQQSong,
      api: _FakeNetEaseApi((_) async => throw StateError('must not be called')),
    );
    await _settle(tester);

    expect(api.offsets, isEmpty);
    expect(find.text('该歌曲暂不支持查看评论'), findsOneWidget);
    expect(find.byType(GlassLoadingState), findsNothing);
  });

  testWidgets(
    'comment row renders hot badge, liked count and indented replies',
    (tester) async {
      final now = DateTime.now();
      final comment = SongComment(
        id: '1',
        content: '正文内容',
        nickname: '昵称',
        time: now.millisecondsSinceEpoch,
        likedCount: 12,
        isHot: true,
        replies: [SongComment(id: 'r1', nickname: '回复者', content: '回复内容')],
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: GlassTheme.light(GlassAccent.amber),
            locale: const Locale('zh'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: Scaffold(
              body: ListView(children: [CommentRow(comment: comment)]),
            ),
          ),
        ),
      );

      expect(find.text('昵称'), findsOneWidget);
      expect(find.text('热评'), findsOneWidget);
      expect(find.text('正文内容'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('1 条回复'), findsOneWidget);
      expect(find.text('回复者'), findsOneWidget);
      expect(find.text('回复内容'), findsOneWidget);
      expect(
        find.text(
          '${now.hour.toString().padLeft(2, '0')}:'
          '${now.minute.toString().padLeft(2, '0')}',
        ),
        findsOneWidget,
      );
    },
  );
}
