/// 功能路由注册表：路由字符串 → 是否启用。
///
/// 设置页的「第三方音源 / 均衡器 / 下载管理」等入口通过这里查询是否已实现，
/// 未启用的入口保持置灰（iOS 同款行样式，点击无效）。
/// 三个功能页均已接入（Phase-1），默认全部点亮；路由由 `glassRouterProvider` 按同名
/// path 注册，设置行通过 `context.push(route)` 进入。需要临时下线某个入口时调用
/// [FeatureRoutes.setEnabled]。
abstract final class FeatureRoutes {
  static const String thirdPartySources = '/features/third-party-sources';
  static const String equalizer = '/features/equalizer';
  static const String downloadManager = '/features/download-manager';

  static final Map<String, bool> _enabled = {
    thirdPartySources: true,
    equalizer: true,
    downloadManager: true,
  };

  static bool isEnabled(String route) => _enabled[route] ?? false;

  static void setEnabled(String route, bool enabled) {
    _enabled[route] = enabled;
  }

  static List<String> get routes => _enabled.keys.toList(growable: false);
}
