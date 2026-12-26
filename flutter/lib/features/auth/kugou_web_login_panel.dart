import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../data/accounts/account_repository.dart';
import '../../data/api/api_providers.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import 'login_helpers.dart';
import 'web_login_body.dart';

/// 酷狗电脑版网页登录（iOS `KugouWebLoginPanel`）：
/// WebView 打开 www.kugou.com（桌面版），每 1.5 秒读取 `.kugou.com` Cookie，
/// 发现新的登录 token 后解析账号并保存（也可手动点「同步登录状态」）。
class KugouWebLoginPanel extends ConsumerStatefulWidget {
  const KugouWebLoginPanel({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<KugouWebLoginPanel> createState() => _KugouWebLoginPanelState();
}

class _KugouWebLoginPanelState extends ConsumerState<KugouWebLoginPanel> {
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
            if (mounted) setState(() => _loaded = true);
          },
          onWebResourceError: (error) {
            if (!mounted || error.isForMainFrame == false) return;
            if (_error != null) return;
            setState(() => _error = AppLocalizations.of(context).loginFailed);
          },
        ),
      )
      ..loadRequest(webLoginPageUri(SongSource.kugou));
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
      final cookies = await readWebLoginCookies(SongSource.kugou);
      if (!mounted) return;
      final token = kugouWebToken(cookies);
      if (token.isEmpty || token == _lastSyncedToken) return;
      _lastSyncedToken = token;
      await _syncWithCookies(cookies, token);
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
      final cookies = await readWebLoginCookies(SongSource.kugou);
      if (!mounted) return;
      final token = kugouWebToken(cookies);
      if (token.isEmpty) {
        setState(() {
          _busy = false;
          _error = l10n.webLoginNoCookie;
        });
        return;
      }
      _lastSyncedToken = token;
      await _syncWithCookies(cookies, token);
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

  Future<void> _syncWithCookies(
    Map<String, String> cookies,
    String token,
  ) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = ref.read(kugouMusicApiProvider);
      final info = await api.webUserInfo(
        token: token,
        key: kugouWebKey(cookies),
        cookies: cookies,
      );
      if (!mounted) return;
      if (info == null) {
        setState(() {
          _busy = false;
          _error = l10n.loginFailed;
        });
        return;
      }
      await ref
          .read(accountRepositoryProvider.notifier)
          .completeKugouWebLogin(info: info, token: token, cookies: cookies);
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
      hint: l10n.kugouWebLoginHint,
      controller: _controller,
      loaded: _loaded,
      loadingLabel: l10n.loading,
      error: _error,
      busy: _busy,
      onSync: () => unawaited(_syncNow()),
    );
  }
}
