import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';

/// 三个平台网页登录面板共用的 WebView 布局：
/// 提示 → 圆角 WebView 卡（加载中覆盖层）→ 错误提示 → 「同步登录」按钮（iOS 面板同款）。
class WebLoginBody extends StatelessWidget {
  const WebLoginBody({
    super.key,
    required this.hint,
    required this.controller,
    required this.loaded,
    required this.loadingLabel,
    required this.error,
    required this.busy,
    required this.onSync,
  });

  final String hint;
  final WebViewController controller;
  final bool loaded;
  final String loadingLabel;
  final String? error;
  final bool busy;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          hint,
          style: GlassFont.of(
            context,
            12,
            GlassFontWeight.regular,
            color: tokens.secondary,
            letterSpacing: 0,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 8),
        GlassPane(
          borderRadius: BorderRadius.circular(18),
          blurSigma: 0,
          fill: Colors.transparent,
          stroke: tokens.paneStroke,
          shadows: const [],
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 360,
              child: Stack(
                children: [
                  WebViewWidget(controller: controller),
                  if (!loaded)
                    ColoredBox(
                      color: tokens.background.withValues(alpha: 0.45),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const GlassLoader(size: GlassLoaderSize.compact),
                            if (loadingLabel.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                loadingLabel,
                                style: GlassFont.of(
                                  context,
                                  12,
                                  GlassFontWeight.regular,
                                  color: tokens.secondary,
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(
            error!,
            style: GlassFont.of(
              context,
              12,
              GlassFontWeight.regular,
              color: tokens.danger,
              letterSpacing: 0,
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: GlassButton(
            title: l10n.syncLogin,
            icon: Icons.sync_rounded,
            prominent: true,
            busy: busy,
            onPressed: onSync,
          ),
        ),
      ],
    );
  }
}
