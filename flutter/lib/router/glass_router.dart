import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/navigation/glass_tab.dart';
import '../features/shell/glass_shell.dart';
import '../features/shell/placeholder_page.dart';

final GlobalKey<NavigatorState> glassRootNavigatorKey =
    GlobalKey<NavigatorState>();

/// 应用路由。后续阶段把各分支的占位页替换为真实页面，并在根导航器上追加
/// `/player` 等全屏路由。
final glassRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: glassRootNavigatorKey,
    initialLocation: GlassTab.discover.path,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            GlassShell(navigationShell: navigationShell),
        branches: [
          for (final tab in GlassTab.values)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: tab.path,
                  builder: (context, state) => PlaceholderPage(tab: tab),
                ),
              ],
            ),
        ],
      ),
    ],
  );
});
