import 'dart:io' show File;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';

import '../../core/logging/app_logger.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/plugin/plugin_providers.dart';

/// 日志级别对应的强调色（iOS `GlassLogLevel.tint`：次级灰 / 蓝 / 橙 / 红）。
Color appLogLevelColor(AppLogLevel level, GlassThemeColors tokens) {
  return switch (level) {
    AppLogLevel.debug => tokens.secondary,
    AppLogLevel.info => const Color(0xFF3B82F6),
    AppLogLevel.warn => const Color(0xFFF59E0B),
    AppLogLevel.error => tokens.danger,
  };
}

String _levelLabel(AppLocalizations l10n, AppLogLevel level) {
  return switch (level) {
    AppLogLevel.debug => l10n.logDebug,
    AppLogLevel.info => l10n.logInfo,
    AppLogLevel.warn => l10n.logWarn,
    AppLogLevel.error => l10n.logError,
  };
}

const TextStyle _mono = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: ['Courier', 'Courier New'],
);

/// 诊断日志查看页（移植 iOS `LogViewerSheet`）：
///
/// - 顶栏：返回 + 「日志」+ 导出日志（写入文档目录后交给系统打开，失败则复制路径）+ 刷新；
/// - 级别筛选胶囊：全部 / 调试 / 信息 / 警告 / 错误；
/// - 列表最新在上：级别徽标 + 时间戳 + 标签 + 日志正文（等宽小字）；
/// - 底部：复制全部、清空（确认后清内存与文件）；空态 `logsEmpty`。
///
/// [logger] 仅用于测试注入，默认使用全局 [AppLog.logger]。
class LogsPage extends ConsumerStatefulWidget {
  const LogsPage({super.key, this.logger});

  final AppLogger? logger;

  @override
  ConsumerState<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends ConsumerState<LogsPage> {
  AppLogLevel? _filter;
  bool _exporting = false;

  AppLogger get _log => widget.logger ?? AppLog.logger;

  Future<void> _copyAll() async {
    final l10n = AppLocalizations.of(context);
    await Clipboard.setData(ClipboardData(text: _log.fullText));
    if (!mounted) return;
    showGlassToast(context, l10n.copied);
  }

  Future<void> _clear() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showGlassConfirm(
      context,
      title: l10n.clearAll,
      message: l10n.logsCleared,
      confirmLabel: l10n.confirm,
      cancelLabel: l10n.cancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _log.clear();
    if (!mounted) return;
    showGlassToast(context, l10n.logsCleared);
  }

  /// 导出到文档目录并打开；没有可打开 `.log` 的应用时复制文件路径。
  Future<void> _export() async {
    if (_exporting) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _exporting = true);

    File? file;
    try {
      final directory = await ref.read(appDocumentsDirectoryProvider);
      file = await _log.exportTo(directory);
    } catch (error) {
      _log.w('LogsPage', 'export failed: $error');
    }
    if (!mounted) return;

    if (file == null) {
      // 写文件失败：退回复制日志原文
      await Clipboard.setData(ClipboardData(text: _log.fullText));
      if (!mounted) return;
      setState(() => _exporting = false);
      showGlassToast(context, l10n.copied);
      return;
    }

    var opened = false;
    try {
      final result = await OpenFilex.open(file.path);
      opened = result.type == ResultType.done;
    } catch (error) {
      _log.w('LogsPage', 'open exported log failed: $error');
    }
    if (!mounted) return;

    if (opened) {
      setState(() => _exporting = false);
      showGlassToast(
        context,
        '${l10n.exportLogs} · ${file.uri.pathSegments.last}',
      );
      return;
    }
    // 没有能打开日志文件的应用：复制路径，用户可自行粘贴
    await Clipboard.setData(ClipboardData(text: file.path));
    if (!mounted) return;
    setState(() => _exporting = false);
    showGlassToast(context, l10n.copied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GlassPageScaffold(
      title: l10n.logs,
      actions: [
        GlassButton(
          title: l10n.exportLogs,
          icon: Icons.ios_share_rounded,
          busy: _exporting,
          onPressed: () => _export(),
        ),
        const SizedBox(width: 4),
        GlassIconButton(
          tooltip: l10n.refresh,
          icon: Icons.refresh_rounded,
          onPressed: () => setState(() {}),
        ),
      ],
      body: Column(
        children: [
          const SizedBox(height: 4),
          _FilterBar(
            filter: _filter,
            onChanged: (filter) => setState(() => _filter = filter),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListenableBuilder(
              listenable: _log,
              builder: (context, _) {
                final entries = _log.entries.reversed
                    .where((entry) => _filter == null || entry.level == _filter)
                    .toList(growable: false);
                if (entries.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.only(top: 24),
                    children: [
                      GlassEmptyState(
                        icon: Icons.description_outlined,
                        text: l10n.logsEmpty,
                      ),
                    ],
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) =>
                      _LogEntryTile(entry: entries[index]),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  GlassButton(
                    title: l10n.copyAll,
                    icon: Icons.copy_all_rounded,
                    onPressed: () => _copyAll(),
                  ),
                  const SizedBox(width: 10),
                  GlassButton(
                    title: l10n.clearAll,
                    icon: Icons.delete_outline_rounded,
                    onPressed: () => _clear(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 级别筛选胶囊条：全部 + 4 个级别，选中项使用级别色。
class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.filter, required this.onChanged});

  final AppLogLevel? filter;
  final ValueChanged<AppLogLevel?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final options = <(String, AppLogLevel?)>[
      (l10n.logAll, null),
      (l10n.logDebug, AppLogLevel.debug),
      (l10n.logInfo, AppLogLevel.info),
      (l10n.logWarn, AppLogLevel.warn),
      (l10n.logError, AppLogLevel.error),
    ];
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (label, level) = options[index];
          return _FilterChip(
            key: ValueKey('log-filter-${level?.name ?? 'all'}'),
            label: label,
            selected: filter == level,
            color: level == null
                ? null
                : appLogLevelColor(level, context.glass),
            onTap: () => onChanged(level),
          );
        },
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;

  /// 级别色；null（「全部」）使用主题强调色。
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final accent = color ?? tokens.accent;
    return GlassPressable(
      scale: 0.96,
      onTap: onTap,
      child: GlassPane(
        borderRadius: BorderRadius.circular(999),
        shadows: const [],
        fill: selected
            ? accent.withValues(alpha: 0.16)
            : tokens.label.withValues(alpha: 0.055),
        stroke: selected
            ? accent.withValues(alpha: 0.45)
            : tokens.label.withValues(alpha: 0.08),
        strokeWidth: 0.8,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        height: 33,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (color != null) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: GlassFont.of(
                  context,
                  12.5,
                  selected ? GlassFontWeight.semibold : GlassFontWeight.medium,
                  color: selected ? accent : tokens.label,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 单条日志卡片：左侧级别徽标，右侧时间戳 / 标签 + 正文（等宽小字）。
class _LogEntryTile extends StatelessWidget {
  const _LogEntryTile({required this.entry});

  final AppLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final color = appLogLevelColor(entry.level, tokens);
    final meta = entry.tag.isEmpty
        ? entry.timestampText
        : '${entry.timestampText}  [${entry.tag}]';
    return GlassPane(
      borderRadius: BorderRadius.circular(12),
      fill: tokens.label.withValues(alpha: tokens.isDark ? 0.055 : 0.04),
      stroke: tokens.hairline.withValues(alpha: 0.5),
      strokeWidth: 0.6,
      shadows: const [],
      padding: const EdgeInsets.all(9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              _levelLabel(l10n, entry.level),
              style: GlassFont.of(
                context,
                8.5,
                GlassFontWeight.bold,
                color: Colors.white,
                letterSpacing: 0,
                height: 1.1,
              ).copyWith(fontFamily: _mono.fontFamily),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meta,
                  style:
                      GlassFont.of(
                        context,
                        9.5,
                        GlassFontWeight.regular,
                        color: tokens.secondary,
                        letterSpacing: 0,
                      ).copyWith(
                        fontFamily: _mono.fontFamily,
                        fontFamilyFallback: _mono.fontFamilyFallback,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  entry.message,
                  style:
                      GlassFont.of(
                        context,
                        11.5,
                        GlassFontWeight.medium,
                        color: tokens.label,
                        letterSpacing: 0,
                        height: 1.35,
                      ).copyWith(
                        fontFamily: _mono.fontFamily,
                        fontFamilyFallback: _mono.fontFamilyFallback,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
