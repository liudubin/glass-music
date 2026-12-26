import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../data/accounts/account_repository.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import 'login_helpers.dart';
import 'web_login_body.dart';

/// 网易云网页登录（iOS `NetEaseWebLoginPanel`）：
/// WebView 打开 music.163.com 桌面登录页（扫码 / 手机号 / 邮箱），
/// 登录完成后自动（轮询 MUSIC_U 变化）或手动读取 Cookie 并走现有账号仓库保存。
class NetEaseWebLoginPanel extends ConsumerStatefulWidget {
  const NetEaseWebLoginPanel({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<NetEaseWebLoginPanel> createState() =>
      _NetEaseWebLoginPanelState();
}

class _NetEaseWebLoginPanelState extends ConsumerState<NetEaseWebLoginPanel> {
  late final WebViewController _controller;
  Timer? _pollTimer;
  bool _loaded = false;
  bool _busy = false;
  bool _completed = false;
  String? _error;
  String _lastSyncedToken = '';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(desktopWebUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() => _loaded = true);
            unawaited(_autoSync());
          },
          onWebResourceError: (error) {
            if (!mounted || error.isForMainFrame == false) return;
            if (_error != null) return;
            setState(() => _error = AppLocalizations.of(context).loginFailed);
          },
        ),
      )
      ..loadRequest(webLoginPageUri(SongSource.netease));
    // iOS 每 1.5 秒读取 Cookie，检测到新的 MUSIC_U 才同步。
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 1500),
      (_) => unawaited(_autoSync()),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _autoSync() async {
    if (!mounted || !_loaded || _busy || _completed) return;
    try {
      final cookies = await readWebLoginCookies(SongSource.netease);
      if (!mounted) return;
      final token = cookies['MUSIC_U'] ?? '';
      if (token.isEmpty || token == _lastSyncedToken) return;
      _lastSyncedToken = token;
      await _syncWithCookies(cookies);
      if (mounted && !_completed) _lastSyncedToken = '';
    } catch (_) {
      // Cookie 读取失败：等待下次轮询或手动同步
    }
  }

  Future<void> _syncNow() async {
    if (_busy || _completed) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final cookies = await readWebLoginCookies(SongSource.netease);
      if (!mounted) return;
      if (!hasNeteaseLoginCookie(cookies)) {
        setState(() {
          _busy = false;
          _error = l10n.webLoginNoCookie;
        });
        return;
      }
      _lastSyncedToken = cookies['MUSIC_U'] ?? '';
      await _syncWithCookies(cookies);
      if (mounted && !_completed) _lastSyncedToken = '';
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _lastSyncedToken = '';
        _error = _friendlyError(error);
      });
    }
  }

  /// 用现有 Cookie 登录路径保存账号（与扫码登录 `completeNeteaseQrLogin` 相同的保存路径）。
  Future<void> _syncWithCookies(Map<String, String> cookies) async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(accountRepositoryProvider.notifier)
          .loginWithCookieMap(SongSource.netease, cookies);
      if (!mounted) return;
      _completed = true;
      setState(() => _busy = false);
      widget.onDone();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _friendlyError(error);
      });
    }
  }

  String _friendlyError(Object error) =>
      error.toString().replaceFirst(RegExp(r'^(Exception|Error):\s*'), '');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return WebLoginBody(
      hint: l10n.neteaseWebLoginHint,
      controller: _controller,
      loaded: _loaded,
      loadingLabel: l10n.loading,
      error: _error,
      busy: _busy,
      onSync: () => unawaited(_syncNow()),
    );
  }
}
