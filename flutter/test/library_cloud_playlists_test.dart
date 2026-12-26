import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/core/widgets/glass_kit.dart';
import 'package:glass_music/data/accounts/account_repository.dart';
import 'package:glass_music/data/api/api_exception.dart';
import 'package:glass_music/data/api/api_providers.dart';
import 'package:glass_music/data/api/kugou_api.dart';
import 'package:glass_music/data/api/netease_api.dart';
import 'package:glass_music/data/api/qq_api.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/library/library_page.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:glass_music/services/playback/playback_providers.dart';
import 'package:glass_music/services/playback/playback_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 账号仓库：无安全存储依赖，直接返回空列表。
class _FakeAccounts extends AccountRepository {
  @override
  Future<List<GlassAccount>> build() async => const [];
}

class _FakeNetEase extends NetEaseApi {
  _FakeNetEase({this.loggedIn = false, this.playlists = const []});

  final bool loggedIn;
  final List<Playlist> playlists;
  final createCalls = <String>[];
  final deleteCalls = <int>[];
  var listCalls = 0;
  Object? listError;

  @override
  bool get isLoggedIn => loggedIn;

  @override
  Future<List<PlaylistDetail>> userPlaylists({int? uid}) async {
    listCalls += 1;
    final error = listError;
    if (error != null) throw error;
    return playlists
        .map(
          (p) => PlaylistDetail(
            id: p.id,
            name: p.name,
            coverUrl: p.coverUrl,
            trackCount: p.trackCount,
            specialType: p.specialType,
            source: p.source,
          ),
        )
        .toList();
  }

  @override
  Future<int> createPlaylist(String name, {bool privacy = false}) async {
    createCalls.add(name);
    return 100 + createCalls.length;
  }

  @override
  Future<bool> deletePlaylist(int id) async {
    deleteCalls.add(id);
    return true;
  }
}

class _FakeQQ extends QQMusicApi {
  @override
  bool get isLoggedIn => false;

  @override
  Future<List<Playlist>> userPlaylists() async => const [];
}

class _FakeKugou extends KugouMusicApi {
  @override
  bool get isLoggedIn => false;

  @override
  Future<List<Playlist>> userPlaylists() async => const [];
}

const _liked = Playlist(
  id: 7,
  name: '我喜欢的音乐',
  trackCount: 66,
  specialType: 5,
  source: SongSource.netease,
);

const _rock = Playlist(
  id: 8,
  name: '摇滚合集',
  trackCount: 12,
  source: SongSource.netease,
);

Future<void> _settle(WidgetTester tester) async {
  // 登录态加载 / 弹层过渡需要几帧；GlassLoader 无限动画导致 pumpAndSettle 超时。
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 100));
}

Future<_FakeNetEase> _pump(
  WidgetTester tester, {
  bool loggedIn = false,
  List<Playlist> playlists = const [],
  Object? listError,
}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final netease = _FakeNetEase(loggedIn: loggedIn, playlists: playlists)
    ..listError = listError;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        accountRepositoryProvider.overrideWith(_FakeAccounts.new),
        netEaseApiProvider.overrideWithValue(netease),
        qqMusicApiProvider.overrideWithValue(_FakeQQ()),
        kugouMusicApiProvider.overrideWithValue(_FakeKugou()),
        playerStateProvider.overrideWith(
          (ref) => Stream<PlaybackSnapshot>.value(const PlaybackSnapshot()),
        ),
        playerPositionProvider.overrideWith(
          (ref) => Stream<PlayerPosition>.value(const PlayerPosition()),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: const LibraryPage(),
      ),
    ),
  );
  await _settle(tester);
  return netease;
}

void main() {
  testWidgets('未登录：我的歌单显示登录引导 + 登录按钮，不显示云端新建', (tester) async {
    final netease = await _pump(tester);
    expect(netease.listCalls, 0);
    expect(find.text('我的歌单'), findsOneWidget);
    expect(find.text('登录网易云音乐后即可查看你的歌单'), findsOneWidget);
    expect(find.widgetWithText(GlassButton, '登录'), findsOneWidget);
    // 仅本地音乐库有「新建」，云端新建不出现
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    // 本地板块仍在
    expect(find.text('本地音乐库'), findsOneWidget);
    expect(find.text('最近播放'), findsOneWidget);
    expect(find.text('音乐收藏'), findsOneWidget);
  });

  testWidgets('已登录：列出云端歌单（含我喜欢的音乐），显示新建 / 刷新入口', (tester) async {
    final netease = await _pump(
      tester,
      loggedIn: true,
      playlists: const [_liked, _rock],
    );
    expect(netease.listCalls, 1);
    expect(find.text('登录网易云音乐后即可查看你的歌单'), findsNothing);
    expect(find.text('我喜欢的音乐'), findsOneWidget);
    expect(find.text('摇滚合集'), findsOneWidget);
    expect(find.text('66 首'), findsOneWidget);
    expect(find.text('12 首'), findsOneWidget);
    // 「我喜欢的音乐」行带红心角标；普通歌单没有更多按钮之外的差异
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    // 本地头部 + 云端头部 + 云端「新建歌单」行 三个新建图标，以及云端刷新
    expect(find.byIcon(Icons.add_rounded), findsNWidgets(3));
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    // 「我喜欢的音乐」不可删除 → 没有 ⋯；摇滚合集有 ⋯
    expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
    // 云端「新建歌单」行（带同步平台副标题；平台分段胶囊里也有「网易云音乐」）
    expect(find.text('网易云音乐'), findsNWidgets(2));
  });

  testWidgets('接口返回未登录（401）时回退到登录引导而不是报错', (tester) async {
    await _pump(tester, loggedIn: true, listError: ApiException.unauthorized());
    expect(find.text('登录网易云音乐后即可查看你的歌单'), findsOneWidget);
    expect(find.widgetWithText(GlassButton, '登录'), findsOneWidget);
    expect(find.text('重试'), findsNothing);
  });

  testWidgets('其它错误显示错误态 + 重试，重试后重新请求', (tester) async {
    final netease = await _pump(
      tester,
      loggedIn: true,
      listError: ApiException('网络连接失败'),
    );
    expect(find.text('Exception: 网络'), findsNothing);
    expect(find.text('网络连接失败'), findsOneWidget);
    expect(find.widgetWithText(GlassButton, '重试'), findsOneWidget);
    expect(netease.listCalls, 1);
    netease.listError = null;
    await tester.tap(find.text('重试'));
    await _settle(tester);
    expect(netease.listCalls, 2);
    expect(find.text('网络连接失败'), findsNothing);
  });

  testWidgets('新建：弹窗带平台提示 → createPlaylist → 提示并刷新列表', (tester) async {
    final netease = await _pump(
      tester,
      loggedIn: true,
      playlists: const [_rock],
    );
    await tester.tap(find.byIcon(Icons.add_rounded).at(1));
    await _settle(tester);
    expect(find.text('新建歌单'), findsNWidgets(2));
    expect(find.text('输入歌单名称，创建后同步到网易云音乐'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '深夜电台');
    await tester.tap(find.text('创建'));
    await _settle(tester);
    expect(netease.createCalls, ['深夜电台']);
    expect(find.text('已新建「深夜电台」'), findsOneWidget);
    // 创建后 invalidate → 重新拉取列表
    expect(netease.listCalls, 2);
    await tester.pump(const Duration(milliseconds: 2500));
    dismissGlassToastForTesting();
  });

  testWidgets('删除：⋯ → 删除歌单 → 确认 → deletePlaylist → 提示并刷新列表', (tester) async {
    final netease = await _pump(
      tester,
      loggedIn: true,
      playlists: const [_liked, _rock],
    );
    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await _settle(tester);
    expect(find.text('删除歌单'), findsOneWidget);
    await tester.tap(find.text('删除歌单'));
    await _settle(tester);
    expect(find.text('确定删除歌单「摇滚合集」吗？'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await _settle(tester);
    expect(netease.deleteCalls, [_rock.id]);
    expect(netease.listCalls, 2);
    // 字幕：playlistDeleted 文案为「已删除本地歌单」（现有 ARB 无云端版本）
    expect(find.text('已删除本地歌单'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2500));
    dismissGlassToastForTesting();
  });
}
