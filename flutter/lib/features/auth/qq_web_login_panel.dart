import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../data/accounts/account_repository.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import 'login_helpers.dart';
import 'web_login_body.dart';

/// QQ 音乐网页登录（iOS `QQWebLoginPanel`）：
/// WebView 打开 y.qq.com，用户在网页右上角登录后手动点击「同步登录状态」。
/// iOS QQLoginSheet 只有网页 / 粘贴 Cookie 两种方式，没有扫码。
class QqWebLoginPanel extends ConsumerStatefulWidget {
  const QqWebLoginPanel({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<QqWebLoginPanel> createState() => _QqWebLoginPanelState();
}

class _QqWebLoginPanelState extends ConsumerState<QqWebLoginPanel> {
  late final WebViewController _controller;
  bool _loaded = false;
  bool _busy = false;
  bool _completed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(desktopWebUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loaded = true);
          },
          onWebResourceError: (error) {
            if (!mounted || error.isForMainFrame == false) return;
            if (_error != null) return;
            setState(() => _error = AppLocalizations.of(context).loginFailed);
          },
        ),
      )
      ..loadRequest(webLoginPageUri(SongSource.qq));
  }

  Future<void> _syncNow() async {
    if (_busy || _completed) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final cookies = await readWebLoginCookies(SongSource.qq);
      if (!mounted) return;
      if (cookies.isEmpty) {
        setState(() {
          _busy = false;
          _error = l10n.webLoginNoCookie;
        });
        return;
      }
      // iOS QQMusicAuth.loginValidationMessage：先校验账号标识与登录凭证。
      final issue = qqWebLoginIssue(cookies);
      if (issue != null) {
        setState(() {
          _busy = false;
          _error = issue == QqWebLoginIssue.missingAccount
              ? l10n.webLoginNoCookie
              : l10n.loginFailed;
        });
        return;
      }
      await ref
          .read(accountRepositoryProvider.notifier)
          .loginWithCookieMap(SongSource.qq, cookies);
      if (!mounted) return;
      _completed = true;
      setState(() => _busy = false);
      widget.onDone();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString().replaceFirst(
          RegExp(r'^(Exception|Error):\s*'),
          '',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return WebLoginBody(
      hint: l10n.qqWebLoginHint2,
      controller: _controller,
      loaded: _loaded,
      loadingLabel: l10n.loading,
      error: _error,
      busy: _busy,
      onSync: () => unawaited(_syncNow()),
    );
  }
}
