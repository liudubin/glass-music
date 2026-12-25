import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../data/accounts/account_repository.dart';
import '../../data/api/api_providers.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';

Future<void> showLoginSheet(BuildContext context, SongSource platform) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.84,
          child: LoginSheet(platform: platform),
        ),
      ),
    ),
  );
}

enum _LoginMode { qr, web, cookie }

class LoginSheet extends ConsumerStatefulWidget {
  const LoginSheet({super.key, required this.platform});

  final SongSource platform;

  @override
  ConsumerState<LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends ConsumerState<LoginSheet> {
  late _LoginMode _mode = switch (widget.platform) {
    SongSource.netease => _LoginMode.qr,
    SongSource.qq => _LoginMode.web,
    _ => _LoginMode.cookie,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final accountsAsync = ref.watch(accountRepositoryProvider);
    final names = switch (widget.platform) {
      SongSource.netease => l10n.platformNetease,
      SongSource.qq => l10n.platformQQ,
      SongSource.kugou => l10n.platformKugou,
      SongSource.plugin => l10n.platformQQ,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${l10n.login} · $names',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.accounts,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                accountsAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, stack) => Text('$error'),
                  data: (accounts) {
                    final items = accounts
                        .where((account) => account.platform == widget.platform)
                        .toList();
                    final repository = ref.read(
                      accountRepositoryProvider.notifier,
                    );
                    final active = repository.activeAccount(widget.platform);
                    if (items.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          l10n.notLoggedIn,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    }
                    return Column(
                      children: [
                        for (final account in items)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              active?.key == account.key
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                              color: active?.key == account.key
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            title: Text(account.nickname),
                            subtitle: Text(
                              [
                                account.userId,
                                if ((account.vipBadge ?? '').isNotEmpty)
                                  account.vipBadge!,
                              ].join(' · '),
                            ),
                            trailing: IconButton(
                              tooltip: l10n.logout,
                              onPressed: () => ref
                                  .read(accountRepositoryProvider.notifier)
                                  .removeAccount(widget.platform, account.key),
                              icon: const Icon(Icons.logout_rounded),
                            ),
                            onTap: () => unawaited(
                              ref
                                  .read(accountRepositoryProvider.notifier)
                                  .switchAccount(widget.platform, account.key),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                Text(
                  l10n.addAccount,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                if (widget.platform == SongSource.netease ||
                    widget.platform == SongSource.qq) ...[
                  SegmentedButton<_LoginMode>(
                    segments: [
                      if (widget.platform == SongSource.netease)
                        ButtonSegment(
                          value: _LoginMode.qr,
                          label: Text(l10n.loginWithQr),
                          icon: const Icon(Icons.qr_code_rounded),
                        ),
                      if (widget.platform == SongSource.qq)
                        ButtonSegment(
                          value: _LoginMode.web,
                          label: Text(l10n.loginWithWeb),
                          icon: const Icon(Icons.public_rounded),
                        ),
                      ButtonSegment(
                        value: _LoginMode.cookie,
                        label: Text(l10n.loginWithCookie),
                        icon: const Icon(Icons.cookie_rounded),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (selection) =>
                        setState(() => _mode = selection.first),
                  ),
                  const SizedBox(height: 16),
                ] else ...[
                  Text(
                    l10n.webLoginComingSoon,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_mode == _LoginMode.qr)
                  _NetEaseQrPanel(onDone: () => _done())
                else if (_mode == _LoginMode.web)
                  _WebLoginPanel(
                    platform: widget.platform,
                    onDone: () => _done(),
                  )
                else
                  _CookieLoginPanel(
                    platform: widget.platform,
                    onDone: () => _done(),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _done() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(l10n.loginSuccess)));
    Navigator.of(context).pop();
  }
}

class _CookieLoginPanel extends ConsumerStatefulWidget {
  const _CookieLoginPanel({required this.platform, required this.onDone});

  final SongSource platform;
  final VoidCallback onDone;

  @override
  ConsumerState<_CookieLoginPanel> createState() => _CookieLoginPanelState();
}

class _CookieLoginPanelState extends ConsumerState<_CookieLoginPanel> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = l10n.cookieEmpty);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(accountRepositoryProvider.notifier)
          .loginWithCookieMap(widget.platform, parseCookieHeader(text));
      if (!mounted) return;
      widget.onDone();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final hint = switch (widget.platform) {
      SongSource.netease => l10n.neteaseCookieHint,
      SongSource.qq => l10n.qqCookieHint,
      SongSource.kugou => l10n.kugouCookieHint,
      SongSource.plugin => l10n.qqCookieHint,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          hint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _controller,
          minLines: 3,
          maxLines: 5,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            hintText: l10n.pasteCookieHint,
            border: const OutlineInputBorder(),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.submit),
        ),
      ],
    );
  }
}

class _WebLoginPanel extends ConsumerStatefulWidget {
  const _WebLoginPanel({required this.platform, required this.onDone});

  final SongSource platform;
  final VoidCallback onDone;

  @override
  ConsumerState<_WebLoginPanel> createState() => _WebLoginPanelState();
}

class _WebLoginPanelState extends ConsumerState<_WebLoginPanel> {
  static const MethodChannel _cookieChannel = MethodChannel(
    'com.liudubin.glassmusic/cookies',
  );

  late final WebViewController _controller;
  bool _loaded = false;
  bool _busy = false;
  String? _error;

  String get _cookieUrl => switch (widget.platform) {
    SongSource.netease => 'https://music.163.com/',
    SongSource.qq => 'https://y.qq.com/',
    _ => 'https://www.kugou.com/',
  };

  @override
  void initState() {
    super.initState();
    final initialUrl = switch (widget.platform) {
      SongSource.netease => 'https://music.163.com/',
      SongSource.qq => 'https://y.qq.com/',
      _ => 'https://www.kugou.com/',
    };
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loaded = true);
          },
        ),
      )
      ..loadRequest(Uri.parse(initialUrl));
  }

  Future<void> _syncLogin() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final cookieHeader =
          await _cookieChannel.invokeMethod<String>('getCookies', {
            'url': _cookieUrl,
          }) ??
          '';
      if (cookieHeader.trim().isEmpty) {
        throw Exception('未读取到 Cookie，请确认已在页面中完成登录');
      }
      await ref
          .read(accountRepositoryProvider.notifier)
          .loginWithCookieMap(widget.platform, parseCookieHeader(cookieHeader));
      if (!mounted) return;
      widget.onDone();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.webLoginHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 360,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: WebViewWidget(controller: _controller),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _loaded && !_busy ? _syncLogin : null,
          icon: const Icon(Icons.sync_rounded),
          label: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.syncLogin),
        ),
      ],
    );
  }
}

class _NetEaseQrPanel extends ConsumerStatefulWidget {
  const _NetEaseQrPanel({required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<_NetEaseQrPanel> createState() => _NetEaseQrPanelState();
}

class _NetEaseQrPanelState extends ConsumerState<_NetEaseQrPanel> {
  String? _key;
  String? _error;
  String _status = '';
  bool _polling = false;
  Timer? _timer;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    _timer?.cancel();
    _key = null;
    _error = null;
    _completed = false;
    try {
      final key = await ref.read(netEaseApiProvider).qrKey();
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      setState(() {
        _key = key;
        _status = l10n.qrWaiting;
      });
      _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
    } catch (error) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      setState(() => _error = '${l10n.qrLoadFailed}: $error');
    }
  }

  Future<void> _poll() async {
    if (_polling || _completed) return;
    final key = _key;
    if (key == null) return;
    _polling = true;
    try {
      final code = await ref.read(netEaseApiProvider).qrCheck(key);
      if (!mounted || _completed) return;
      final l10n = AppLocalizations.of(context);
      switch (code) {
        case 800:
          _timer?.cancel();
          setState(() => _status = l10n.qrExpired);
        case 801:
          setState(() => _status = l10n.qrWaiting);
        case 802:
          setState(() => _status = l10n.qrScanned);
        case 803:
          _completed = true;
          _timer?.cancel();
          try {
            await ref
                .read(accountRepositoryProvider.notifier)
                .completeNeteaseQrLogin();
            if (!mounted) return;
            widget.onDone();
          } catch (error) {
            _completed = false;
            setState(() => _error = error.toString());
          }
      }
    } catch (_) {
      // 网络抖动时继续轮询
    } finally {
      _polling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final api = ref.read(netEaseApiProvider);
    return Column(
      children: [
        Container(
          width: 240,
          height: 240,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: _key == null
              ? (_error == null
                    ? const CircularProgressIndicator()
                    : Icon(
                        Icons.qr_code_2_rounded,
                        color: Colors.grey,
                        size: 64,
                      ))
              : QrImageView(
                  data: api.qrLoginUrl(_key!),
                  version: QrVersions.auto,
                  size: 216,
                  backgroundColor: Colors.white,
                ),
        ),
        const SizedBox(height: 10),
        Text(
          _error ?? _status,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: _error != null ? theme.colorScheme.error : null,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.qrHint,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => unawaited(_start()),
          icon: const Icon(Icons.refresh_rounded),
          label: Text(l10n.qrRefresh),
        ),
      ],
    );
  }
}
