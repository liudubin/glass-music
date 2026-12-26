import 'dart:async';

import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, SystemUiOverlayStyle, TextInputType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/plugin/plugin_manager.dart';
import '../../services/plugin/plugin_models.dart';
import '../../services/plugin/plugin_providers.dart';
import '../../services/plugin/source_import_parser.dart';
import 'source_editor_sheet.dart';

/// iOS `ThirdPartySourceManagerSheet`：标题「自定义音源」+ 右上「完成」；
/// 三张 22pt 圆角玻璃卡：导入与管理（说明 + 从剪贴板导入）/ 导入音源（文本 · 链接 分段）/
/// 音源列表（开关 + 编辑 · 测试 · 上移 / 下移 · 删除 + 最近错误）；末尾「播放」区：
/// 音源模式分段 + 第三方音质胶囊 + 兜底状态行。
///
/// iOS 为底部 sheet，Android 上作为设置页推入的全屏页（根导航器），顶部有返回键。
class ThirdPartySourcesPage extends ConsumerStatefulWidget {
  const ThirdPartySourcesPage({super.key});

  @override
  ConsumerState<ThirdPartySourcesPage> createState() =>
      _ThirdPartySourcesPageState();
}

enum _ImportMode { paste, url }

class _ThirdPartySourcesPageState extends ConsumerState<ThirdPartySourcesPage> {
  _ImportMode _mode = _ImportMode.paste;
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  bool _importing = false;
  String? _importStatus;

  /// 正在「测试」中的音源 id（行内 mini loader）。
  final Set<String> _testing = {};

  /// 正在「更新」中的音源 id。
  final Set<String> _updating = {};

  @override
  void dispose() {
    _textController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  PluginManager get _manager => ref.read(pluginManagerProvider.notifier);

  // MARK: - 导入

  Future<void> _importText(String text, {String? fallbackName}) async {
    final l10n = AppLocalizations.of(context);
    if (_importing) return;
    setState(() {
      _importing = true;
      _importStatus = null;
    });
    try {
      final count = await _manager.importText(
        text,
        fallbackName: fallbackName ?? l10n.pasteImport,
      );
      if (!mounted) return;
      setState(() {
        _importing = false;
        _importStatus = l10n.importedSources(count);
        _textController.clear();
      });
      showGlassToast(context, l10n.importedSources(count));
    } on SourceImportException catch (error) {
      _showImportError(error.message);
    } catch (error) {
      _showImportError('$error');
    }
  }

  Future<void> _importUrl(String url) async {
    final l10n = AppLocalizations.of(context);
    if (_importing) return;
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      _showImportError(
        const SourceImportException(SourceImportErrorKind.invalidURL).message,
      );
      return;
    }
    setState(() {
      _importing = true;
      _importStatus = null;
    });
    try {
      final count = await _manager.importUrl(trimmed);
      if (!mounted) return;
      setState(() {
        _importing = false;
        _importStatus = l10n.importedSources(count);
        _urlController.clear();
      });
      showGlassToast(context, l10n.importedSources(count));
    } on SourceImportException catch (error) {
      _showImportError(error.message);
    } catch (error) {
      _showImportError('$error');
    }
  }

  /// iOS「从剪贴板导入」：读取剪贴板文本，为空提示 `clipboardEmpty`，否则走文本导入。
  Future<void> _importFromClipboard() async {
    ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } catch (_) {
      data = null;
    }
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final text = data?.text ?? '';
    if (text.trim().isEmpty) {
      showGlassToast(context, l10n.clipboardEmpty);
      return;
    }
    await _importText(text);
  }

  void _showImportError(String message) {
    final l10n = AppLocalizations.of(context);
    if (!mounted) return;
    setState(() => _importing = false);
    // iOS：导入失败 alert（标题 + 文案 + 知道了）
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.importFailed,
                style: GlassFont.of(
                  dialogContext,
                  17,
                  GlassFontWeight.semibold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: GlassFont.of(
                  dialogContext,
                  13,
                  GlassFontWeight.regular,
                  color: dialogContext.glass.secondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: dialogContext.glass.accent,
                ),
                child: Text(
                  l10n.ok,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // MARK: - 行操作

  Future<void> _toggle(PluginSource source, bool enabled) async {
    await _manager.setEnabled(source.id, enabled);
  }

  Future<void> _test(PluginSource source) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _testing.add(source.id));
    String? error;
    try {
      error = await _manager.test(source);
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    setState(() => _testing.remove(source.id));
    if (error == null) {
      showGlassToast(context, '「${source.name}」 ${l10n.sourceTestOk}');
    } else {
      showGlassToast(context, l10n.lastError(error));
    }
  }

  Future<void> _update(PluginSource source) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _updating.add(source.id));
    try {
      // 无更新地址时 PluginManager 会抛 SourceImportException('该音源没有更新地址')，直接展示
      await _manager.updateSource(source);
      if (!mounted) return;
      showGlassToast(context, '${l10n.updateSource} · ${source.name}');
    } on SourceImportException catch (error) {
      if (!mounted) return;
      showGlassToast(context, error.message);
    } catch (error) {
      if (!mounted) return;
      showGlassToast(context, '$error');
    } finally {
      if (mounted) setState(() => _updating.remove(source.id));
    }
  }

  Future<void> _delete(PluginSource source) async {
    final l10n = AppLocalizations.of(context);
    // iOS 直接删除并显示状态；Android 上加确认（破坏性操作 + 无撤销）。
    // 没有专门的「删除音源」文案键，复用 delete + 音源名。
    final confirmed = await showGlassConfirm(
      context,
      title: l10n.delete,
      message: '${l10n.delete}「${source.name}」？',
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final removed = await _manager.remove(source.id);
    if (!removed || !mounted) return;
    setState(() => _importStatus = l10n.sourceDeleted(source.name));
    showGlassToast(context, l10n.sourceDeleted(source.name));
  }

  Future<void> _edit(PluginSource? source) async {
    final saved = await SourceEditorSheet.show(
      context,
      draft: SourceEditorDraft(source: source),
      original: source,
    );
    if (saved != true || !mounted) return;
    setState(
      () => _importStatus = source == null
          ? AppLocalizations.of(context).importedSources(1)
          : null,
    );
  }

  // MARK: - 构建

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final state = ref.watch(pluginManagerProvider).asData?.value;
    final sources = state?.sources ?? const <PluginSource>[];
    final lastErrors = state?.lastErrors ?? const <String, String>{};
    final status = ref.watch(unblockStatusProvider);
    final loading = ref.watch(pluginManagerProvider).isLoading;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (tokens.isDark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
      child: Scaffold(
        backgroundColor: tokens.background,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _Header(
                title: l10n.customSources,
                onBack: () => Navigator.of(context).maybePop(),
                onAdd: () => unawaited(_edit(null)),
              ),
              Expanded(
                child: loading
                    ? Center(child: GlassLoadingState(label: l10n.loading))
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 860),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _SectionCard(
                                  child: _HeaderCard(
                                    hint: l10n.sourcesImportHint,
                                    status: _importStatus,
                                    importing: _importing,
                                    onClipboard: _importFromClipboard,
                                    onAdd: () => unawaited(_edit(null)),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                _SectionCard(
                                  child: _ImportCard(
                                    mode: _mode,
                                    textController: _textController,
                                    urlController: _urlController,
                                    importing: _importing,
                                    onModeChanged: (mode) =>
                                        setState(() => _mode = mode),
                                    onImport: () => _mode == _ImportMode.paste
                                        ? _importText(_textController.text)
                                        : _importUrl(_urlController.text),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                _SectionCard(
                                  child: _SourceListCard(
                                    sources: sources,
                                    lastErrors: lastErrors,
                                    testing: _testing,
                                    updating: _updating,
                                    onToggle: _toggle,
                                    onEdit: (source) =>
                                        unawaited(_edit(source)),
                                    onTest: (source) =>
                                        unawaited(_test(source)),
                                    onUpdate: (source) =>
                                        unawaited(_update(source)),
                                    onMoveUp: (source) =>
                                        _manager.move(source.id, -1),
                                    onMoveDown: (source) =>
                                        _manager.move(source.id, 1),
                                    onDelete: (source) =>
                                        unawaited(_delete(source)),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                _SectionCard(
                                  child: _PlaybackCard(
                                    state: state ?? const PluginManagerState(),
                                    status: status,
                                    qualities: _manager
                                        .availableThirdPartyQualities(),
                                    onModeChanged: (mode) =>
                                        _manager.setSourceMode(mode),
                                    onQualityChanged: (quality) =>
                                        _manager.setThirdPartyQuality(quality),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 顶栏：返回键 + 居中 19pt「自定义音源」+ 右侧 34pt 黑色圆形「+」（iOS toolbar）。
class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.onBack,
    required this.onAdd,
  });

  final String title;
  final VoidCallback onBack;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 16, 6),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            GlassIconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              icon: Icons.chevron_left_rounded,
              iconSize: 22,
              liquid: true,
              onPressed: onBack,
            ),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: GlassFont.of(context, 19, GlassFontWeight.bold),
              ),
            ),
            // iOS：右上「完成」+ 左上「+」；Android 以返回键代替完成，「+」放在右上
            _BlackCircleButton(
              icon: Icons.add_rounded,
              semanticLabel: l10n.importSources,
              onTap: onAdd,
            ),
          ],
        ),
      ),
    );
  }
}

/// iOS 22pt 圆角玻璃卡 + 卡片阴影。
class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(GlassRadius.pane),
      blurSigma: 14,
      padding: const EdgeInsets.all(16),
      shadows: [
        BoxShadow(
          color: tokens.shadow,
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
      ],
      child: child,
    );
  }
}

/// 导入与管理：18pt 粗体标题 + 说明（`sourcesImportHint`）+ 右上「+」；
/// 导入状态行（强调色 12pt）+「从剪贴板导入」胶囊按钮。
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.hint,
    required this.status,
    required this.importing,
    required this.onClipboard,
    required this.onAdd,
  });

  final String hint;
  final String? status;
  final bool importing;
  final VoidCallback onClipboard;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.importAndManage,
                    style: GlassFont.of(
                      context,
                      18,
                      GlassFontWeight.bold,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hint,
                    style: GlassFont.of(
                      context,
                      12,
                      GlassFontWeight.regular,
                      color: tokens.secondary,
                      letterSpacing: 0,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _BlackCircleButton(
              icon: Icons.add_rounded,
              onTap: onAdd,
              semanticLabel: l10n.editSource,
            ),
          ],
        ),
        if (status != null) ...[
          const SizedBox(height: 12),
          Text(
            status!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GlassFont.of(
              context,
              12,
              GlassFontWeight.regular,
              color: tokens.accent,
              letterSpacing: 0,
            ),
          ),
        ],
        const SizedBox(height: 12),
        GlassPressable(
          scale: 0.97,
          onTap: importing ? null : onClipboard,
          child: GlassPane(
            borderRadius: BorderRadius.circular(999),
            shadows: const [],
            fill: tokens.label.withValues(alpha: 0.055),
            stroke: tokens.label.withValues(alpha: 0.075),
            strokeWidth: 0.7,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.content_paste_rounded,
                  size: 14,
                  color: tokens.accent,
                  weight: 600,
                ),
                const SizedBox(width: 8),
                Text(
                  l10n.importFromClipboard,
                  style: GlassFont.of(
                    context,
                    13,
                    GlassFontWeight.semibold,
                    color: tokens.accent,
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

/// iOS 右上 / 行内「+」：34pt 黑色圆形按钮（深色主题下反转为白色底）。
class _BlackCircleButton extends StatelessWidget {
  const _BlackCircleButton({
    required this.icon,
    required this.onTap,
    required this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.95,
      semanticsLabel: semanticLabel,
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tokens.isDark ? tokens.label : const Color(0xFF000000),
        ),
        child: Icon(icon, size: 15, color: tokens.background, weight: 600),
      ),
    );
  }
}

/// 导入音源：15pt 半粗标题 + 右侧「文本 · 链接」分段（iOS 三段去掉「文件」）；
/// 文本：多行输入（minHeight 150）；链接：URL 输入 + 「识别并导入」黑色胶囊；
/// 底部说明 11pt。
class _ImportCard extends StatelessWidget {
  const _ImportCard({
    required this.mode,
    required this.textController,
    required this.urlController,
    required this.importing,
    required this.onModeChanged,
    required this.onImport,
  });

  final _ImportMode mode;
  final TextEditingController textController;
  final TextEditingController urlController;
  final bool importing;
  final ValueChanged<_ImportMode> onModeChanged;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    // 两个输入框任一变化都在本卡片内重建（更新「识别并导入」可用态），不牵动整页。
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: textController,
      builder: (context, textValue, _) =>
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: urlController,
            builder: (context, urlValue, _) {
              final hasInput = mode == _ImportMode.paste
                  ? textValue.text.trim().isNotEmpty
                  : urlValue.text.trim().isNotEmpty;
              final canSubmit = hasInput && !importing;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.importSources,
                          style: GlassFont.of(
                            context,
                            15,
                            GlassFontWeight.semibold,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 180,
                        child: GlassSegmentedControl(
                          labels: [l10n.sourceKindText, l10n.sourceKindUrl],
                          selectedIndex: mode.index,
                          onChanged: (index) =>
                              onModeChanged(_ImportMode.values[index]),
                          height: 32,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (mode == _ImportMode.paste)
                    _PasteField(controller: textController)
                  else
                    _UrlField(
                      controller: urlController,
                      onSubmitted: canSubmit ? onImport : null,
                    ),
                  const SizedBox(height: 10),
                  _BlackCapsuleButton(
                    icon: mode == _ImportMode.paste
                        ? Icons.auto_awesome_rounded
                        : Icons.arrow_downward_rounded,
                    label: l10n.recognizeAndImport,
                    busy: importing,
                    onTap: canSubmit ? onImport : null,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.sourcesImportHint,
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
            },
          ),
    );
  }
}

/// iOS `TextEditor` 占位：多行输入（minHeight 150），主文字 4.5% 底色。
class _PasteField extends StatelessWidget {
  const _PasteField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(14),
      shadows: const [],
      fill: tokens.label.withValues(alpha: 0.045),
      stroke: Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: SizedBox(
        height: 150,
        child: TextField(
          controller: controller,
          expands: true,
          maxLines: null,
          minLines: null,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          autocorrect: false,
          enableSuggestions: false,
          cursorColor: tokens.accent,
          textAlignVertical: TextAlignVertical.top,
          style: GlassFont.of(
            context,
            13,
            GlassFontWeight.regular,
            letterSpacing: 0,
            monospaced: true,
          ),
          decoration: InputDecoration(
            hintText: AppLocalizations.of(context).pasteSourceContent,
            isDense: true,
            contentPadding: EdgeInsets.zero,
            border: InputBorder.none,
            hintStyle: GlassFont.of(
              context,
              13,
              GlassFontWeight.regular,
              color: tokens.secondary.withValues(alpha: 0.8),
              letterSpacing: 0,
            ),
            hintMaxLines: 3,
          ),
        ),
      ),
    );
  }
}

class _UrlField extends StatelessWidget {
  const _UrlField({required this.controller, required this.onSubmitted});

  final TextEditingController controller;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(14),
      shadows: const [],
      fill: tokens.label.withValues(alpha: 0.045),
      stroke: Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.go,
        onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
        autocorrect: false,
        enableSuggestions: false,
        cursorColor: tokens.accent,
        style: GlassFont.of(
          context,
          14,
          GlassFontWeight.regular,
          letterSpacing: 0,
        ),
        decoration: InputDecoration(
          hintText: AppLocalizations.of(context).sourceUrlHint,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          border: InputBorder.none,
          hintStyle: GlassFont.of(
            context,
            14,
            GlassFontWeight.regular,
            color: tokens.secondary.withValues(alpha: 0.8),
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}

/// iOS 黑色胶囊主按钮（13pt 半粗白字 + 图标；busy 时 mini loader）。
class _BlackCapsuleButton extends StatelessWidget {
  const _BlackCapsuleButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final fill = tokens.isDark ? tokens.label : const Color(0xFF000000);
    final fg = tokens.isDark ? tokens.background : const Color(0xFFFFFFFF);
    return GlassPressable(
      scale: 0.97,
      onTap: busy ? null : onTap,
      child: GlassPane(
        borderRadius: BorderRadius.circular(999),
        fill: fill,
        stroke: Colors.transparent,
        shadows: const [],
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              GlassLoader(size: GlassLoaderSize.mini, color: fg)
            else ...[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: GlassFont.of(
                context,
                13,
                GlassFontWeight.semibold,
                color: fg,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 音源列表：15pt 半粗标题 + 右侧数量；空态 `noSources`（44pt 细线图标）；
/// 行：名称 14pt 半粗 / 副标题 11pt（类型 · 音质 · 平台 · 字段路径）/ 最近错误 10pt 红
/// + 右侧 54×32 开关；下方操作行：编辑 · 测试（MusicFree / 脚本）· 上移 · 下移 · 删除。
class _SourceListCard extends StatelessWidget {
  const _SourceListCard({
    required this.sources,
    required this.lastErrors,
    required this.testing,
    required this.updating,
    required this.onToggle,
    required this.onEdit,
    required this.onTest,
    required this.onUpdate,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDelete,
  });

  final List<PluginSource> sources;
  final Map<String, String> lastErrors;
  final Set<String> testing;
  final Set<String> updating;
  final ValueChanged<PluginSource> onEdit;
  final void Function(PluginSource source) onTest;
  final void Function(PluginSource source) onUpdate;
  final void Function(PluginSource source) onMoveUp;
  final void Function(PluginSource source) onMoveDown;
  final void Function(PluginSource source) onDelete;
  final void Function(PluginSource source, bool enabled) onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.sourceList,
                style: GlassFont.of(
                  context,
                  15,
                  GlassFontWeight.semibold,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            Text(
              '${sources.length}',
              style: GlassFont.of(
                context,
                12,
                GlassFontWeight.regular,
                color: tokens.secondary,
                letterSpacing: 0,
                tabular: true,
              ),
            ),
          ],
        ),
        if (sources.isEmpty)
          GlassEmptyState(icon: Icons.inventory_2_rounded, text: l10n.noSources)
        else
          Column(
            children: [
              for (var i = 0; i < sources.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _SourceRow(
                  source: sources[i],
                  canMoveUp: i > 0,
                  canMoveDown: i < sources.length - 1,
                  error: lastErrors[sources[i].id],
                  testing: testing.contains(sources[i].id),
                  updating: updating.contains(sources[i].id),
                  onToggle: (enabled) => onToggle(sources[i], enabled),
                  onEdit: () => onEdit(sources[i]),
                  onTest: () => onTest(sources[i]),
                  onUpdate: () => onUpdate(sources[i]),
                  onMoveUp: () => onMoveUp(sources[i]),
                  onMoveDown: () => onMoveDown(sources[i]),
                  onDelete: () => onDelete(sources[i]),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

/// 单个音源行（iOS `SourceRow`）。
class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.source,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.error,
    required this.testing,
    required this.updating,
    required this.onToggle,
    required this.onEdit,
    required this.onTest,
    required this.onUpdate,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDelete,
  });

  final PluginSource source;
  final bool canMoveUp;
  final bool canMoveDown;
  final String? error;
  final bool testing;
  final bool updating;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onTest;
  final VoidCallback onUpdate;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final script = (source.script ?? '').trim().isNotEmpty;
    final kindLabel = source.kind == PluginKind.musicfree
        ? (source.version == null || source.version!.isEmpty
              ? 'MusicFree'
              : 'MusicFree ${source.version}')
        : (source.isScriptSource
              ? l10n.sourceKindScript
              : source.kind.storageValue.toUpperCase());
    final platformLabel = _platformTitle(
      l10n,
      source.headers['source'] ?? source.platform,
    );
    final parts = [
      kindLabel,
      if (source.kind != PluginKind.musicfree) source.quality,
      ?platformLabel,
      if (!script) source.urlPath,
    ].where((part) => part.isNotEmpty);
    final subtitle = parts.join(' · ');
    final showTest =
        source.kind == PluginKind.musicfree || source.isScriptSource;
    final accent = tokens.accent;
    final muted = tokens.secondary.withValues(alpha: 0.35);

    return GlassPane(
      borderRadius: BorderRadius.circular(18),
      shadows: const [],
      fill: tokens.label.withValues(alpha: 0.045),
      stroke: Colors.transparent,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          source.kind == PluginKind.musicfree
                              ? Icons.extension_rounded
                              : (source.isScriptSource
                                    ? Icons.code_rounded
                                    : Icons.link_rounded),
                          size: 14,
                          color: accent,
                          weight: 600,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            source.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GlassFont.of(
                              context,
                              14,
                              GlassFontWeight.semibold,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(
                        context,
                        11,
                        GlassFontWeight.regular,
                        color: tokens.secondary,
                        letterSpacing: 0,
                      ),
                    ),
                    if (error != null && error!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        l10n.lastError(error!),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GlassFont.of(
                          context,
                          10,
                          GlassFontWeight.regular,
                          color: tokens.danger.withValues(alpha: 0.85),
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GlassSwitch(value: source.enabled, onChanged: onToggle),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _RowAction(
                icon: Icons.tune_rounded,
                label: l10n.editSource,
                onTap: onEdit,
              ),
              if (showTest) ...[
                const SizedBox(width: 8),
                _RowAction(
                  icon: Icons.bolt_rounded,
                  label: l10n.testSource,
                  busy: testing,
                  onTap: testing ? null : onTest,
                ),
              ],
              if (source.updateUrl != null &&
                  source.updateUrl!.trim().isNotEmpty) ...[
                const SizedBox(width: 8),
                _RowAction(
                  icon: Icons.refresh_rounded,
                  label: l10n.updateSource,
                  busy: updating,
                  onTap: updating ? null : onUpdate,
                ),
              ],
              const SizedBox(width: 8),
              _IconAction(
                icon: Icons.keyboard_arrow_up_rounded,
                color: canMoveUp ? accent : muted,
                onTap: canMoveUp ? onMoveUp : null,
              ),
              _IconAction(
                icon: Icons.keyboard_arrow_down_rounded,
                color: canMoveDown ? accent : muted,
                onTap: canMoveDown ? onMoveDown : null,
              ),
              const Spacer(),
              _IconAction(
                icon: Icons.delete_outline_rounded,
                color: tokens.danger.withValues(alpha: 0.9),
                onTap: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// iOS `ThirdPartySourcePlatform(code:).title`：wy / tx / kg → 平台名，其它 → null（不显示）。
  static String? _platformTitle(AppLocalizations l10n, String? code) {
    switch ((code ?? '').toLowerCase()) {
      case 'wy':
      case 'netease':
      case 'cloud':
        return l10n.platformNetease;
      case 'tx':
      case 'qq':
      case 'qqmusic':
        return l10n.platformQQ;
      case 'kg':
      case 'kugou':
        return l10n.platformKugou;
      default:
        return null;
    }
  }
}

/// 行操作小按钮：12pt 强调色图标 + 11pt 文字；busy 时 mini loader。
class _RowAction extends StatelessWidget {
  const _RowAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.96,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              const GlassLoader(size: GlassLoaderSize.mini)
            else
              Icon(icon, size: 13, color: tokens.accent, weight: 600),
            const SizedBox(width: 4),
            Text(
              label,
              style: GlassFont.of(
                context,
                11,
                GlassFontWeight.semibold,
                color: tokens.accent,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GlassPressable(
      scale: 0.9,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Icon(icon, size: 20, color: color, weight: 700),
      ),
    );
  }
}

/// 播放（iOS 设置页 `sourceQualityPanel` 的音源相关部分）：音源模式分段（自动 / 官方 / 第三方）
/// + 模式说明 + 第三方音质横向胶囊 + 兜底状态行（已启用 N 个 · 灰色歌曲自动尝试第三方）。
class _PlaybackCard extends StatelessWidget {
  const _PlaybackCard({
    required this.state,
    required this.status,
    required this.qualities,
    required this.onModeChanged,
    required this.onQualityChanged,
  });

  final PluginManagerState state;
  final UnblockStatus status;
  final List<ThirdPartyAudioQuality> qualities;
  final ValueChanged<PlaybackSourceMode> onModeChanged;
  final ValueChanged<ThirdPartyAudioQuality> onQualityChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final mode = state.sourceMode;
    final modeHint = switch (mode) {
      PlaybackSourceMode.official => l10n.sourceModeOfficial,
      PlaybackSourceMode.thirdParty => l10n.sourceModeThirdParty,
      PlaybackSourceMode.auto => l10n.sourceModeAuto,
    };
    final options = qualities.isEmpty
        ? ThirdPartyAudioQuality.values
        : qualities;
    final selected = options.contains(state.thirdPartyQuality)
        ? state.thirdPartyQuality
        : options.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.sourceMode,
          style: GlassFont.of(
            context,
            15,
            GlassFontWeight.semibold,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 8),
        GlassSegmentedControl(
          labels: [
            l10n.sourceModeAuto.split('（').first,
            l10n.sourceModeOfficial,
            l10n.sourceModeThirdParty,
          ],
          selectedIndex: PlaybackSourceMode.values.indexOf(mode),
          onChanged: (index) => onModeChanged(PlaybackSourceMode.values[index]),
        ),
        const SizedBox(height: 8),
        Text(
          modeHint,
          style: GlassFont.of(
            context,
            11,
            GlassFontWeight.regular,
            color: tokens.secondary,
            letterSpacing: 0,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(
              Icons.graphic_eq_rounded,
              size: 13,
              color: tokens.accent,
              weight: 600,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.thirdPartyQuality,
                    style: GlassFont.of(
                      context,
                      14,
                      GlassFontWeight.semibold,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.unblockUnavailableSongs,
                    style: GlassFont.of(
                      context,
                      10,
                      GlassFontWeight.regular,
                      color: tokens.secondary,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 1),
          child: Row(
            children: [
              for (var i = 0; i < options.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _QualityChip(
                  label: options[i].displayName,
                  selected: options[i] == selected,
                  onTap: () => onQualityChanged(options[i]),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Icon(
              status.unblockEnabled
                  ? Icons.check_circle_rounded
                  : Icons.info_outline_rounded,
              size: 13,
              color: status.unblockEnabled ? tokens.sage : tokens.secondary,
              weight: 600,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                status.runtimeAvailable
                    ? l10n.sourcesEnabledCount(
                        status.hasEnabledSources
                            ? state.enabledSources.length
                            : 0,
                      )
                    : l10n.thirdPartyNoSources,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GlassFont.of(
                  context,
                  11,
                  GlassFontWeight.regular,
                  color: tokens.secondary,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// iOS 音质胶囊：12pt，选中强调色 14% 底 + 42% 描边 + 对勾。
class _QualityChip extends StatelessWidget {
  const _QualityChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.96,
      onTap: onTap,
      child: GlassPane(
        borderRadius: BorderRadius.circular(999),
        shadows: const [],
        fill: selected
            ? tokens.accent.withValues(alpha: 0.14)
            : tokens.label.withValues(alpha: 0.055),
        stroke: selected
            ? tokens.accent.withValues(alpha: 0.42)
            : tokens.label.withValues(alpha: 0.08),
        strokeWidth: 0.8,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        height: 31,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GlassFont.of(
                context,
                12,
                selected ? GlassFontWeight.semibold : GlassFontWeight.medium,
                color: selected ? tokens.accent : tokens.label,
                letterSpacing: 0,
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 5),
              Icon(
                Icons.check_rounded,
                size: 10,
                color: tokens.accent,
                weight: 800,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
