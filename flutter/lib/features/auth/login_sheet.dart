import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/accounts/account_repository.dart';
import '../../data/api/api_providers.dart';
import '../../data/library/library_store.dart';
import '../../data/models/models.dart';
import '../../l10n/gen/app_localizations.dart';
import '../common/brand_icon.dart';
import 'kugou_qr_login_sheet.dart';
import 'kugou_web_login_panel.dart';
import 'login_helpers.dart';
import 'net_ease_web_login_panel.dart';
import 'qq_web_login_panel.dart';

/// iOS `LoginView` 风格登录弹层：登录方式分段控件、已保存账号列表、
/// 扫码区（54pt 耳机图标 + 34pt 标题 + 250pt 白色圆角二维码卡）。
Future<void> showLoginSheet(BuildContext context, SongSource platform) {
  return showGlassSheet<void>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.86,
      child: LoginSheet(platform: platform),
    ),
  );
}

class LoginSheet extends ConsumerStatefulWidget {
  const LoginSheet({super.key, required this.platform});

  final SongSource platform;

  @override
  ConsumerState<LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends ConsumerState<LoginSheet> {
  late LoginMethod _mode = defaultLoginMethod(widget.platform);

  List<({LoginMethod mode, String label})> get _modes {
    final l10n = AppLocalizations.of(context);
    return [
      for (final method in loginMethodsFor(widget.platform))
        (
          mode: method,
          label: switch (method) {
            LoginMethod.qr => l10n.loginWithQr,
            LoginMethod.web => l10n.loginWithWeb,
            LoginMethod.cookie => l10n.loginWithCookie,
          },
        ),
    ];
  }

  String get _title {
    final l10n = AppLocalizations.of(context);
    return switch (widget.platform) {
      SongSource.qq => l10n.qqLoginTitle,
      SongSource.kugou => l10n.kugouLoginTitle,
      _ => '${l10n.login} · ${widget.platform.shortName(l10n)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final accountsAsync = ref.watch(accountRepositoryProvider);
    final modes = _modes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 标题行：登录 · 平台
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 12, 6),
          child: Row(
            children: [
              BrandIcon(platform: widget.platform, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _title,
                  style: GlassFont.of(context, 19, GlassFontWeight.bold),
                ),
              ),
              IconButton(
                tooltip: l10n.close,
                visualDensity: VisualDensity.compact,
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: tokens.secondary,
                ),
              ),
            ],
          ),
        ),
        if (modes.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: GlassSegmentedControl(
              labels: [for (final mode in modes) mode.label],
              selectedIndex: modes.indexWhere((mode) => mode.mode == _mode),
              onChanged: (index) => setState(() => _mode = modes[index].mode),
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.accounts,
                  style: GlassFont.of(
                    context,
                    12.5,
                    GlassFontWeight.semibold,
                    color: tokens.secondary,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 8),
                accountsAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: GlassLoader()),
                  ),
                  error: (error, stack) => GlassErrorState(
                    message: '$error',
                    onRetry: () => ref.invalidate(accountRepositoryProvider),
                  ),
                  data: (accounts) {
                    final items = accounts
                        .where((account) => account.platform == widget.platform)
                        .toList();
                    final repository = ref.read(
                      accountRepositoryProvider.notifier,
                    );
                    final active = repository.activeAccount(
                      widget.platform,
                      accounts,
                    );
                    if (items.isEmpty) {
                      return GlassPane(
                        borderRadius: BorderRadius.circular(16),
                        shadows: const [],
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Text(
                          l10n.notLoggedIn,
                          style: GlassFont.of(
                            context,
                            13,
                            GlassFontWeight.regular,
                            color: tokens.secondary,
                            letterSpacing: 0,
                          ),
                        ),
                      );
                    }
                    return Column(
                      children: [
                        for (final account in items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: GlassPressable(
                              scale: 0.985,
                              onTap: () =>
                                  unawaited(_switchAccount(account.key)),
                              child: GlassPane(
                                borderRadius: BorderRadius.circular(16),
                                blurSigma: 10,
                                shadows: const [],
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      active?.key == account.key
                                          ? Icons.radio_button_checked_rounded
                                          : Icons.radio_button_off_rounded,
                                      size: 20,
                                      color: active?.key == account.key
                                          ? tokens.accent
                                          : tokens.secondary,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            account.nickname,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GlassFont.of(
                                              context,
                                              15,
                                              GlassFontWeight.medium,
                                              letterSpacing: -0.2,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            [
                                              account.userId,
                                              if ((account.vipBadge ?? '')
                                                  .isNotEmpty)
                                                account.vipBadge!,
                                            ].join(' · '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GlassFont.of(
                                              context,
                                              12,
                                              GlassFontWeight.regular,
                                              color: tokens.secondary,
                                              letterSpacing: 0,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: l10n.logout,
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      onPressed: () => ref
                                          .read(
                                            accountRepositoryProvider.notifier,
                                          )
                                          .removeAccount(
                                            widget.platform,
                                            account.key,
                                          ),
                                      icon: Icon(
                                        Icons.logout_rounded,
                                        size: 18,
                                        color: tokens.secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                Text(
                  l10n.addAccount,
                  style: GlassFont.of(
                    context,
                    12.5,
                    GlassFontWeight.semibold,
                    color: tokens.secondary,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 12),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: KeyedSubtree(
                    key: ValueKey(_mode),
                    child: switch (_mode) {
                      LoginMethod.qr => switch (widget.platform) {
                        SongSource.kugou => KugouQrLoginPanel(onDone: _done),
                        _ => _NetEaseQrPanel(onDone: _done),
                      },
                      LoginMethod.web => switch (widget.platform) {
                        SongSource.netease => NetEaseWebLoginPanel(
                          onDone: _done,
                        ),
                        SongSource.kugou => KugouWebLoginPanel(onDone: _done),
                        _ => QqWebLoginPanel(onDone: _done),
                      },
                      LoginMethod.cookie => _CookieLoginPanel(
                        platform: widget.platform,
                        onDone: _done,
                      ),
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _switchAccount(String accountKey) async {
    await ref
        .read(accountRepositoryProvider.notifier)
        .switchAccount(widget.platform, accountKey);
    if (!mounted) return;
    unawaited(
      ref
          .read(libraryProvider.notifier)
          .syncFavoritesFromCloud()
          .catchError((_) => const FavoritesSyncOutcome()),
    );
  }

  void _done() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    // 登录成功后拉取云端红心（失败不提示，避免与登录成功提示叠加）。
    unawaited(
      ref
          .read(libraryProvider.notifier)
          .syncFavoritesFromCloud()
          .catchError((_) => const FavoritesSyncOutcome()),
    );
    showGlassToast(context, l10n.loginSuccess);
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
    final tokens = context.glass;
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
          style: GlassFont.of(
            context,
            12,
            GlassFontWeight.regular,
            color: tokens.secondary,
            letterSpacing: 0,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 10),
        GlassPane(
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: TextField(
            controller: _controller,
            minLines: 3,
            maxLines: 5,
            autocorrect: false,
            enableSuggestions: false,
            cursorColor: tokens.accent,
            style: GlassFont.of(
              context,
              13,
              GlassFontWeight.regular,
              letterSpacing: 0,
            ),
            decoration: InputDecoration(
              hintText: l10n.pasteCookieHint,
              hintStyle: GlassFont.of(
                context,
                13,
                GlassFontWeight.regular,
                color: tokens.secondary,
                letterSpacing: 0,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: GlassFont.of(
              context,
              12,
              GlassFontWeight.regular,
              color: tokens.danger,
              letterSpacing: 0,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: GlassButton(
            title: l10n.submit,
            prominent: true,
            busy: _busy,
            onPressed: _submit,
          ),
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
    unawaited(_start(initial: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start({bool initial = false}) async {
    _timer?.cancel();
    if (initial) {
      _key = null;
      _error = null;
      _status = '';
      _completed = false;
    } else if (mounted) {
      setState(() {
        _key = null;
        _error = null;
        _status = '';
        _completed = false;
      });
    }
    try {
      final key = await ref.read(netEaseApiProvider).qrKey();
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      setState(() {
        _key = key;
        _status = l10n.loginNeteaseQrHint;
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
          setState(() => _status = l10n.loginNeteaseQrHint);
        case 802:
          setState(() => _status = l10n.qrScanned);
        case 803:
          _completed = true;
          _timer?.cancel();
          setState(() => _status = l10n.loginQrSuccess);
          try {
            await ref
                .read(accountRepositoryProvider.notifier)
                .completeNeteaseQrLogin();
            if (!mounted) return;
            widget.onDone();
          } catch (error) {
            _completed = false;
            setState(() {
              _status = '';
              _error = error.toString().replaceFirst(
                RegExp(r'^(Exception|Error):\s*'),
                '',
              );
            });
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
    final tokens = context.glass;
    final api = ref.read(netEaseApiProvider);
    final expired = _status == l10n.qrExpired;
    final isError = _error != null;
    final successStatus =
        _status == l10n.qrScanned || _status == l10n.loginQrSuccess;
    final statusColor = successStatus
        ? tokens.sage
        : (isError ? tokens.danger : tokens.secondary);
    return Column(
      children: [
        // 耳机图标（强调色渐变）+ 标题 + 副标题
        ShaderMask(
          shaderCallback: (rect) => LinearGradient(
            colors: tokens.accentGradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(rect),
          child: Icon(
            Icons.headphones_rounded,
            size: 54,
            weight: 300,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          l10n.appTitle,
          style: GlassFont.of(
            context,
            34,
            GlassFontWeight.bold,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.neteaseLoginSubtitle,
          textAlign: TextAlign.center,
          style: GlassFont.of(
            context,
            14,
            GlassFontWeight.regular,
            color: tokens.secondary,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 16),
        // 二维码卡：250×250 白底圆角 30 + 阴影
        Container(
          width: 250,
          height: 250,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (_key != null)
                QrImageView(
                  data: api.qrLoginUrl(_key!),
                  version: QrVersions.auto,
                  size: 214,
                  backgroundColor: Colors.white,
                )
              else
                const GlassLoader(size: GlassLoaderSize.compact),
              if (expired || isError)
                Container(
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.refresh_rounded,
                        size: 34,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        isError ? _error! : l10n.qrExpired,
                        textAlign: TextAlign.center,
                        style: GlassFont.of(
                          context,
                          13,
                          GlassFontWeight.regular,
                          color: Colors.white,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 12),
                      GlassButton(
                        title: l10n.qrRefresh,
                        prominent: true,
                        onPressed: () => unawaited(_start()),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 44,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (successStatus) ...[
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 14,
                    color: statusColor,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  _error ?? (_status.isEmpty ? l10n.qrGenerating : _status),
                  textAlign: TextAlign.center,
                  style: GlassFont.of(
                    context,
                    13,
                    GlassFontWeight.regular,
                    color: statusColor,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
