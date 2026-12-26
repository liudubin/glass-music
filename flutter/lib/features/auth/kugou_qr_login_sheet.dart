import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../data/accounts/account_repository.dart';
import '../../data/api/api_providers.dart';
import '../../data/api/kugou_api.dart';
import '../../l10n/gen/app_localizations.dart';
import '../media/glass_sheet_widgets.dart';

enum _KugouQrPhase { loading, waiting, scanned, success, expired, error }

/// 酷狗扫码登录（iOS `KugouLoginSheet`）：
/// 生成二维码 → 等待扫码 → 已扫码确认 → 登录成功保存（token / userid / 设备 mid 等），
/// 过期或出错时显示遮罩与刷新按钮。
class KugouQrLoginPanel extends ConsumerStatefulWidget {
  const KugouQrLoginPanel({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<KugouQrLoginPanel> createState() => _KugouQrLoginPanelState();
}

class _KugouQrLoginPanelState extends ConsumerState<KugouQrLoginPanel> {
  KugouQrLogin? _qr;
  _KugouQrPhase _phase = _KugouQrPhase.loading;
  String? _error;
  Timer? _timer;
  bool _polling = false;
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
    _timer = null;
    _polling = false;
    _completed = false;
    if (initial) {
      _qr = null;
      _error = null;
      _phase = _KugouQrPhase.loading;
    } else if (mounted) {
      setState(() {
        _qr = null;
        _error = null;
        _phase = _KugouQrPhase.loading;
      });
    }
    try {
      final qr = await ref.read(kugouMusicApiProvider).qrKey();
      if (!mounted) return;
      setState(() {
        _qr = qr;
        _phase = _KugouQrPhase.waiting;
      });
      _timer = Timer.periodic(
        const Duration(milliseconds: 1200),
        (_) => unawaited(_poll()),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _KugouQrPhase.error;
        _error = _friendlyError(error);
      });
    }
  }

  Future<void> _poll() async {
    final qr = _qr;
    if (_polling || _completed || qr == null) return;
    _polling = true;
    try {
      final result = await ref.read(kugouMusicApiProvider).pollQr(qr.key);
      if (!mounted || _completed) return;
      switch (result.status) {
        case KugouQrStatus.waiting:
          if (_phase == _KugouQrPhase.scanned) {
            setState(() => _phase = _KugouQrPhase.waiting);
          }
        case KugouQrStatus.scanned:
          if (_phase != _KugouQrPhase.scanned) {
            setState(() => _phase = _KugouQrPhase.scanned);
          }
        case KugouQrStatus.expired:
          _timer?.cancel();
          _timer = null;
          setState(() => _phase = _KugouQrPhase.expired);
        case KugouQrStatus.success:
          _timer?.cancel();
          _timer = null;
          _completed = true;
          setState(() => _phase = _KugouQrPhase.success);
          try {
            await ref
                .read(accountRepositoryProvider.notifier)
                .completeKugouQrLogin(result);
            if (!mounted) return;
            widget.onDone();
          } catch (error) {
            _completed = false;
            if (!mounted) return;
            setState(() {
              _phase = _KugouQrPhase.error;
              _error = _friendlyError(error);
            });
          }
      }
    } catch (_) {
      // 网络抖动：跳过本次轮询，等待下一次
    } finally {
      _polling = false;
    }
  }

  String _friendlyError(Object error) =>
      error.toString().replaceFirst(RegExp(r'^(Exception|Error):\s*'), '');

  String _statusText(AppLocalizations l10n) {
    return switch (_phase) {
      _KugouQrPhase.loading => l10n.kugouQrGenerating,
      _KugouQrPhase.waiting => l10n.kugouQrScan,
      _KugouQrPhase.scanned => l10n.kugouQrScanned,
      _KugouQrPhase.success => l10n.kugouQrSuccess,
      _KugouQrPhase.expired => l10n.kugouQrExpired,
      _KugouQrPhase.error => _error ?? l10n.loginFailed,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final isError = _phase == _KugouQrPhase.error;
    final expired = _phase == _KugouQrPhase.expired;
    final highlight =
        _phase == _KugouQrPhase.scanned || _phase == _KugouQrPhase.success;
    final statusColor = isError
        ? tokens.danger
        : (highlight ? tokens.sage : tokens.secondary);
    final qr = _qr;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: SizedBox(
            width: 250,
            height: 250,
            child: Stack(
              alignment: Alignment.center,
              children: [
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
                  child: qr == null
                      ? const Center(
                          child: GlassLoader(size: GlassLoaderSize.compact),
                        )
                      : QrImageView(
                          data: qr.url,
                          version: QrVersions.auto,
                          size: 214,
                          backgroundColor: Colors.white,
                        ),
                ),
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
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            isError ? _statusText(l10n) : l10n.kugouQrExpired,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GlassFont.of(
                              context,
                              13,
                              GlassFontWeight.regular,
                              color: Colors.white,
                              letterSpacing: 0,
                            ),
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
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 44,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (highlight) ...[
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 14,
                    color: statusColor,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    _statusText(l10n),
                    textAlign: TextAlign.center,
                    style: GlassFont.of(
                      context,
                      13,
                      GlassFontWeight.regular,
                      color: statusColor,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.kugouQrHint,
          textAlign: TextAlign.center,
          style: GlassFont.of(
            context,
            11,
            GlassFontWeight.regular,
            color: tokens.secondary,
            letterSpacing: 0,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

/// 独立的酷狗扫码登录弹层（iOS `KugouLoginSheet`）。登录弹层内的「扫码登录」
/// 模式直接嵌入 [KugouQrLoginPanel]，不重复标题栏。
class KugouQrLoginSheet extends ConsumerWidget {
  const KugouQrLoginSheet({super.key, this.onDone});

  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassSheetHeader(
          title: l10n.kugouLoginTitle,
          trailing: [
            IconButton(
              tooltip: l10n.close,
              visualDensity: VisualDensity.compact,
              onPressed: () => Navigator.of(context).pop(),
              icon: Icon(
                Icons.close_rounded,
                size: 20,
                color: context.glass.secondary,
              ),
            ),
          ],
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: KugouQrLoginPanel(
              onDone: onDone ?? () => Navigator.of(context).pop(),
            ),
          ),
        ),
      ],
    );
  }
}

/// 以底部弹层展示 [KugouQrLoginSheet]。
Future<void> showKugouQrLoginSheet(
  BuildContext context, {
  VoidCallback? onDone,
}) {
  return showGlassSheet<void>(
    context,
    isScrollControlled: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.82,
      child: KugouQrLoginSheet(onDone: onDone),
    ),
  );
}
