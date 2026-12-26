import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_music/core/settings/settings_controller.dart';
import 'package:glass_music/data/models/models.dart';
import 'package:glass_music/features/downloads/downloads_page.dart';
import 'package:glass_music/l10n/gen/app_localizations.dart';
import 'package:glass_music/services/download/download_manager.dart';
import 'package:glass_music/services/playback/playback_providers.dart';
import 'package:glass_music/services/playback/playback_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 固定初始状态的下载管理器：跳过索引恢复；删除直接改内存状态（不做文件 IO，
/// testWidgets 的 FakeAsync 下真实异步 IO 不会完成）。
class _FakeDownloadManager extends DownloadManager {
  _FakeDownloadManager(this.initial);

  final DownloadState initial;
  final deleted = <String>[];

  @override
  DownloadState build() => initial;

  @override
  Future<void> delete(String id) async {
    deleted.add(id);
    state = state.copyWith(
      items: state.items.where((item) => item.id != id).toList(),
    );
  }
}

const _song = Song(
  id: 1,
  name: '晴天',
  artists: '周杰伦',
  album: '叶惠美',
  duration: 269,
  source: SongSource.netease,
);

const _downloading = Song(
  id: 2,
  name: '夜曲',
  artists: '周杰伦',
  album: '十一月的萧邦',
  duration: 230,
  source: SongSource.netease,
);

const _failed = Song(
  id: 3,
  name: '稻香',
  artists: '周杰伦',
  album: '魔杰座',
  duration: 223,
  source: SongSource.qq,
);

DownloadItem _item(
  Song song, {
  required DownloadStatus status,
  int size = 0,
  int received = 0,
  int total = 0,
  String? error,
  String? path,
}) => DownloadItem(
  id: DownloadManager.safeFileId(song),
  song: song,
  quality: AudioQuality.exhigh,
  createdAt: DateTime(2026, 12, 26, 8),
  status: status,
  size: size,
  received: received,
  total: total,
  error: error,
  path: path,
);

Future<void> _settle(WidgetTester tester) async {
  // GlassLoader / 进度条无无限动画，但音质弹层等过渡需要几帧；统一推进 400ms。
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _pump(WidgetTester tester, DownloadState state) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        downloadManagerProvider.overrideWith(() => _FakeDownloadManager(state)),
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
        home: const DownloadsPage(),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  testWidgets('空列表显示 downloadsEmpty 与 0 首已下载 / 0 KB', (tester) async {
    await _pump(tester, const DownloadState());
    expect(find.text('下载管理'), findsOneWidget);
    expect(find.text('还没有下载的歌曲'), findsOneWidget);
    expect(find.text('0 首已下载'), findsOneWidget);
    expect(find.text('0 KB'), findsOneWidget);
    expect(find.text('下载音质'), findsOneWidget);
    // 默认下载音质为极高
    expect(find.text('极高'), findsOneWidget);
    expect(find.byType(DownloadRow), findsNothing);
  });

  testWidgets('按状态分组渲染：进行中 / 失败 / 已下载 的状态文案与操作', (tester) async {
    await _pump(
      tester,
      DownloadState(
        items: [
          _item(
            _song,
            status: DownloadStatus.done,
            size: 3 * 1024 * 1024,
            received: 3 * 1024 * 1024,
            total: 3 * 1024 * 1024,
          ),
          _item(_failed, status: DownloadStatus.failed, error: 'HTTP 403'),
          _item(
            _downloading,
            status: DownloadStatus.downloading,
            received: 1024 * 1024,
            total: 4 * 1024 * 1024,
          ),
        ],
      ),
    );
    // 分组标题
    expect(find.text('下载中…'), findsOneWidget);
    expect(find.text('本地文件'), findsOneWidget);
    expect(find.text('还没有下载的歌曲'), findsNothing);
    expect(find.text('1 首已下载'), findsOneWidget);
    expect(find.text('3.0 MB'), findsOneWidget);

    // 进行中：进度 + 百分比 + 暂停 / 取消
    expect(find.text('下载中… · 1.0 MB / 4.0 MB · 25%'), findsOneWidget);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.offline_pin_outlined), findsOneWidget);

    // 失败：错误信息 + 重试
    expect(find.text('下载失败 · HTTP 403'), findsOneWidget);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);

    // 已下载：大小 + 音质 + 删除
    expect(find.text('3.0 MB · 极高'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
    expect(
      find.byType(Tooltip).evaluate().any((element) {
        final tooltip = element.widget as Tooltip;
        return tooltip.message == '删除下载';
      }),
      isTrue,
    );
  });

  testWidgets('删除已下载歌曲需确认，确认后从列表移除', (tester) async {
    await _pump(
      tester,
      DownloadState(
        items: [
          _item(_song, status: DownloadStatus.done, size: 2048, total: 2048),
        ],
      ),
    );
    expect(find.text('晴天'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await _settle(tester);
    expect(find.text('删除下载'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
    // 取消不删除
    await tester.tap(find.text('取消'));
    await _settle(tester);
    expect(find.text('晴天'), findsOneWidget);
    // 确认删除
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await _settle(tester);
    await tester.tap(find.text('删除'));
    await _settle(tester);
    expect(find.text('晴天'), findsNothing);
    expect(find.text('0 首已下载'), findsOneWidget);
    expect(find.text('还没有下载的歌曲'), findsOneWidget);
    final manager = ProviderScope.containerOf(
      tester.element(find.byType(DownloadsPage)),
    ).read(downloadManagerProvider.notifier) as _FakeDownloadManager;
    expect(manager.deleted, [DownloadManager.safeFileId(_song)]);
  });

  testWidgets('头部音质选择调用 setDownloadQuality 并更新显示', (tester) async {
    await _pump(tester, const DownloadState());
    await tester.tap(find.text('下载音质'));
    await _settle(tester);
    // 弹层列出全部 5 档音质，默认档带「默认」标签
    for (final name in ['标准', '较高', '极高', '无损', 'Hi-Res']) {
      expect(find.text(name), findsWidgets);
    }
    expect(find.text('默认'), findsOneWidget);
    await tester.tap(find.text('无损'));
    await _settle(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DownloadsPage)),
    );
    expect(
      container.read(downloadManagerProvider).downloadQuality,
      AudioQuality.lossless,
    );
    expect(find.text('无损'), findsOneWidget);
  });

  test('formatDownloadBytes 与 iOS ByteCountFormatter 观感一致', () {
    expect(formatDownloadBytes(0), '0 KB');
    expect(formatDownloadBytes(512), '512 B');
    expect(formatDownloadBytes(1024), '1.0 KB');
    expect(formatDownloadBytes(1536 * 1024), '1.5 MB');
    expect(formatDownloadBytes(20 * 1024 * 1024), '20 MB');
    expect(formatDownloadBytes(3 * 1024 * 1024 * 1024), '3.0 GB');
  });
}
