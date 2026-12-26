import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/navigation/feature_routes.dart';
import '../core/navigation/glass_page_transition.dart';
import '../core/navigation/glass_tab.dart';
import '../features/collection/collection_page.dart';
import '../features/collection/collection_ref.dart';
import '../features/discover/discover_page.dart';
import '../features/downloads/downloads_page.dart';
import '../features/equalizer/equalizer_page.dart';
import '../features/library/library_page.dart';
import '../features/player/player_page.dart';
import '../features/profile/profile_page.dart';
import '../features/search/search_page.dart';
import '../features/settings/settings_page.dart';
import '../features/shell/glass_shell.dart';
import '../features/sources/third_party_sources_page.dart';

final GlobalKey<NavigatorState> glassRootNavigatorKey =
    GlobalKey<NavigatorState>();

/// 应用路由：四标签壳 + 根导航器上的详情 / 播放器 / 设置全屏页面。
/// 转场与 iOS 一致：推入页面自右滑入（下层视差），播放页自底部滑入（fullScreenCover）。
final glassRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: glassRootNavigatorKey,
    initialLocation: GlassTab.discover.path,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            GlassShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GlassTab.discover.path,
                builder: (context, state) => const DiscoverPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GlassTab.search.path,
                builder: (context, state) => const SearchPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GlassTab.library.path,
                builder: (context, state) => const LibraryPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GlassTab.profile.path,
                builder: (context, state) => const ProfilePage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/collection',
        parentNavigatorKey: glassRootNavigatorKey,
        pageBuilder: (context, state) => GlassPageTransition.slide(
          key: state.pageKey,
          child: () {
            final extra = state.extra;
            if (extra is CollectionRef) {
              return CollectionPage(reference: extra);
            }
            return const LibraryPage();
          }(),
        ),
      ),
      GoRoute(
        path: '/player',
        parentNavigatorKey: glassRootNavigatorKey,
        pageBuilder: (context, state) => GlassPageTransition.slide(
          key: state.pageKey,
          fullscreenDialog: true,
          child: const PlayerPage(),
        ),
      ),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: glassRootNavigatorKey,
        pageBuilder: (context, state) => GlassPageTransition.slide(
          key: state.pageKey,
          fullscreenDialog: true,
          child: const SettingsPage(),
        ),
      ),
      // 设置页「播放与音效」三个功能入口（FeatureRoutes.*）：根导航器推入，iOS 同款转场。
      GoRoute(
        path: FeatureRoutes.thirdPartySources,
        parentNavigatorKey: glassRootNavigatorKey,
        pageBuilder: (context, state) => GlassPageTransition.slide(
          key: state.pageKey,
          child: const ThirdPartySourcesPage(),
        ),
      ),
      GoRoute(
        path: FeatureRoutes.equalizer,
        parentNavigatorKey: glassRootNavigatorKey,
        pageBuilder: (context, state) => GlassPageTransition.slide(
          key: state.pageKey,
          child: const EqualizerPage(),
        ),
      ),
      GoRoute(
        path: FeatureRoutes.downloadManager,
        parentNavigatorKey: glassRootNavigatorKey,
        pageBuilder: (context, state) => GlassPageTransition.slide(
          key: state.pageKey,
          child: const DownloadsPage(),
        ),
      ),
    ],
  );
});
