import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// iOS 风格页面转场（pt == dp 的观感对齐）：
/// - 推入：新页面从右侧滑入（0.42s），下层页面向左视差 30% 并压暗；
/// - 弹出：反向；播放页为全屏模态，自底部滑入（iOS fullScreenCover）。
abstract final class GlassPageTransition {
  static const Duration duration = Duration(milliseconds: 420);
  static const Curve curve = Cubic(0.32, 0.72, 0.0, 1.0);

  /// 导航推入（iOS NavigationStack push 观感）。
  static CustomTransitionPage<void> slide({
    required LocalKey key,
    required Widget child,
    bool fullscreenDialog = false,
  }) {
    return CustomTransitionPage<void>(
      key: key,
      transitionDuration: fullscreenDialog
          ? const Duration(milliseconds: 420)
          : duration,
      reverseTransitionDuration: fullscreenDialog
          ? const Duration(milliseconds: 380)
          : duration,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: curve,
          reverseCurve: curve.flipped,
        );
        if (fullscreenDialog) {
          return SlideTransition(
            position: Tween(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          );
        }
        return _ParallaxSlide(
          animation: curved,
          secondaryAnimation: CurvedAnimation(
            parent: secondaryAnimation,
            curve: curve,
            reverseCurve: curve.flipped,
          ),
          child: child,
        );
      },
      child: child,
    );
  }

  /// 根导航器上推入一个 iOS 风格页面（供非 go_router 的 MaterialPageRoute 场景使用）。
  static Future<T?> push<T>(BuildContext context, Widget page) {
    return Navigator.of(context, rootNavigator: true).push<T>(
      PageRouteBuilder<T>(
        transitionDuration: duration,
        reverseTransitionDuration: duration,
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            _ParallaxSlide(
              animation: CurvedAnimation(
                parent: animation,
                curve: curve,
                reverseCurve: curve.flipped,
              ),
              secondaryAnimation: CurvedAnimation(
                parent: secondaryAnimation,
                curve: curve,
                reverseCurve: curve.flipped,
              ),
              child: child,
            ),
      ),
    );
  }
}

class _ParallaxSlide extends StatelessWidget {
  const _ParallaxSlide({
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // 上层页面：从右侧完整滑入；下层页面：向左视差 30% + 轻微压暗（原生返回的视差节奏）
    final incoming = Tween(
      begin: const Offset(1, 0),
      end: Offset.zero,
    ).animate(animation);
    final width = MediaQuery.sizeOf(context).width;
    return SlideTransition(
      position: incoming,
      child: AnimatedBuilder(
        animation: secondaryAnimation,
        child: child,
        builder: (context, child) {
          final t = secondaryAnimation.value;
          return Transform.translate(
            offset: Offset(-0.3 * width * t, 0),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                Colors.black.withValues(alpha: 0.08 * t),
                BlendMode.srcATop,
              ),
              child: child,
            ),
          );
        },
      ),
    );
  }
}
