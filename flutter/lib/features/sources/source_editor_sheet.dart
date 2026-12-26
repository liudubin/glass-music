import 'package:flutter/services.dart'
    show SystemUiOverlayStyle, TextInputAction, TextInputType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/plugin/plugin_models.dart';
import '../../services/plugin/plugin_providers.dart';

/// iOS `ThirdPartySourcePlatform`：全部 / 网易云 / QQ / 酷狗 → 平台代码 wy / tx / kg。
enum SourcePlatformOption {
  all(null),
  netease('wy'),
  qq('tx'),
  kugou('kg');

  const SourcePlatformOption(this.code);

  final String? code;

  static SourcePlatformOption fromCode(String? code) {
    switch ((code ?? '').toLowerCase()) {
      case 'wy':
      case 'netease':
      case 'cloud':
        return netease;
      case 'tx':
      case 'qq':
      case 'qqmusic':
        return qq;
      case 'kg':
      case 'kugou':
        return kugou;
      default:
        return all;
    }
  }

  String title(AppLocalizations l10n) => switch (this) {
    all => l10n.allPlatforms,
    netease => l10n.platformNetease,
    qq => l10n.platformQQ,
    kugou => l10n.platformKugou,
  };
}

/// 编辑音源草稿（iOS `ThirdPartySourceDraft`）：与音源模型解耦，保存时再合成 [PluginSource]。
class SourceEditorDraft {
  SourceEditorDraft({PluginSource? source})
    : id = source?.id ?? newPluginId(),
      isExisting = source != null {
    if (source == null) return;
    name = source.name;
    kind = source.rawKind ?? source.kind.storageValue;
    template = source.template;
    urlPath = source.urlPath;
    quality = source.quality.isEmpty ? '320k' : source.quality;
    script = source.script ?? '';
    enabled = source.enabled;
    platform = SourcePlatformOption.fromCode(
      source.headers['source'] ?? source.platform,
    );
    headersText = _headerText(source.headers);
  }

  /// 由音源编辑器单独管理、不进入「请求头」文本框的元数据键
  /// （平台 / 音质由分段控件与菜单写入，其余为运行时 / 更新所需，保存时原样保留）。
  static const managedHeaderKeys = {
    'source',
    'quality',
    'br',
    'version',
    'pluginUrl',
    'srcUrl',
    'update_url',
    'updateUrl',
  };

  static String _headerText(Map<String, String> headers) {
    final entries =
        headers.entries
            .where((entry) => !managedHeaderKeys.contains(entry.key))
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    return entries.map((e) => '${e.key}: ${e.value}').join('\n');
  }

  final String id;
  final bool isExisting;

  String name = '';
  String kind = 'keyword';
  String template = '';
  String urlPath = 'url';
  String quality = '320k';
  String script = '';
  bool enabled = true;
  SourcePlatformOption platform = SourcePlatformOption.all;
  String headersText = '';

  /// iOS：类型含 "script" 时显示脚本内容、隐藏 URL 模板 / 字段路径。
  bool get showsScriptFields => kind.toLowerCase().contains('script');

  /// 与 iOS `toSource()` 一致：名称为空回退「未命名音源」，平台写入 `headers.source`，
  /// 音质写入 `headers.quality`；原音源的版本 / 订阅 / 更新地址等元数据保留。
  PluginSource toSource(PluginSource? original, {required String untitled}) {
    final headers = parseHeaders(headersText);
    final code = platform.code;
    if (code != null) headers['source'] = code;
    final normalizedQuality = quality.trim().isEmpty ? '320k' : quality.trim();
    headers['quality'] = normalizedQuality;
    for (final key in managedHeaderKeys) {
      if (key == 'source' || key == 'quality' || key == 'br') continue;
      final value = original?.headers[key];
      if (value != null && value.isNotEmpty) headers[key] = value;
    }
    final trimmedKind = kind.trim();
    final trimmedScript = script.trim();
    return PluginSource.create(
      id: id,
      name: name.trim().isEmpty ? untitled : name.trim(),
      kind: PluginKind.fromStorage(
        trimmedKind.isEmpty ? 'keyword' : trimmedKind,
        script: trimmedScript,
      ),
      rawKind: trimmedKind.isEmpty ? 'keyword' : trimmedKind,
      template: template.trim(),
      urlPath: urlPath.trim().isEmpty ? 'url' : urlPath.trim(),
      headers: headers,
      quality: normalizedQuality,
      script: trimmedScript.isEmpty ? null : trimmedScript,
      enabled: enabled,
      sourceUrl:
          original?.sourceUrl ??
          headers['pluginUrl'] ??
          headers['srcUrl'] ??
          headers['update_url'] ??
          headers['updateUrl'],
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      builtIn: original?.builtIn ?? false,
    );
  }

  /// 每行一个 `key: value` 或 `key=value`（iOS `parseHeaders`）。
  static Map<String, String> parseHeaders(String text) {
    final result = <String, String>{};
    for (final rawLine in text.split(RegExp(r'\r\n|\n|\r'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final separator = line.contains(':')
          ? ':'
          : (line.contains('=') ? '=' : null);
      if (separator == null) continue;
      final index = line.indexOf(separator);
      final key = line.substring(0, index).trim();
      final value = line.substring(index + 1).trim();
      if (key.isEmpty || value.isEmpty) continue;
      result[key] = value;
    }
    return result;
  }
}

/// iOS `SourceEditorSheet`：音源名称 / 类型 / 适用平台（分段）/ 音质（菜单）/
/// URL 模板 / 脚本内容 / 字段路径（脚本类型隐藏）/ 请求头 / 启用开关。
///
/// 以根导航器上的全屏页呈现（长脚本编辑不适合底部小弹层）；顶栏 取消 / 编辑音源 / 保存。
class SourceEditorSheet extends ConsumerStatefulWidget {
  const SourceEditorSheet({super.key, required this.draft, this.original});

  final SourceEditorDraft draft;

  /// 被编辑的原音源（新建时为 null）；用于保留更新地址等元数据。
  final PluginSource? original;

  /// iOS `sheet(item:)`：在根导航器上推入编辑页，返回是否已保存。
  static Future<bool> show(
    BuildContext context, {
    required SourceEditorDraft draft,
    PluginSource? original,
  }) async {
    final saved = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => SourceEditorSheet(draft: draft, original: original),
      ),
    );
    return saved ?? false;
  }

  @override
  ConsumerState<SourceEditorSheet> createState() => _SourceEditorSheetState();
}

class _SourceEditorSheetState extends ConsumerState<SourceEditorSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.draft.name,
  );
  late final TextEditingController _kind = TextEditingController(
    text: widget.draft.kind,
  );
  late final TextEditingController _template = TextEditingController(
    text: widget.draft.template,
  );
  late final TextEditingController _urlPath = TextEditingController(
    text: widget.draft.urlPath,
  );
  late final TextEditingController _script = TextEditingController(
    text: widget.draft.script,
  );
  late final TextEditingController _headers = TextEditingController(
    text: widget.draft.headersText,
  );
  bool _saving = false;

  /// iOS 音质菜单的七个档位。
  static const _qualityOptions = [
    '128k',
    '192k',
    '320k',
    'flac',
    'flac24bit',
    'hires',
    'master',
  ];

  @override
  void dispose() {
    _name.dispose();
    _kind.dispose();
    _template.dispose();
    _urlPath.dispose();
    _script.dispose();
    _headers.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final draft = widget.draft
      ..name = _name.text
      ..kind = _kind.text
      ..template = _template.text
      ..urlPath = _urlPath.text
      ..script = _script.text
      ..headersText = _headers.text;
    final source = draft.toSource(
      widget.original,
      untitled: l10n.untitledSource,
    );
    setState(() => _saving = true);
    try {
      // 编辑保存只做 upsert（iOS `store.upsert(updated.toSource())`）；重新拉订阅走管理页「更新」。
      await ref.read(pluginManagerProvider.notifier).upsert(source);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showGlassToast(context, '${l10n.importFailed}：$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final scriptFields =
        _kind.text.toLowerCase().contains('script') ||
        _script.text.trim().isNotEmpty;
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
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                child: SizedBox(
                  height: 44,
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(false),
                        style: TextButton.styleFrom(
                          foregroundColor: tokens.accent,
                        ),
                        child: Text(l10n.cancel),
                      ),
                      Expanded(
                        child: Text(
                          l10n.editSource,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: GlassFont.of(
                            context,
                            17,
                            GlassFontWeight.semibold,
                          ),
                        ),
                      ),
                      _saving
                          ? const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 18),
                              child: GlassLoader(size: GlassLoaderSize.mini),
                            )
                          : TextButton(
                              onPressed: _save,
                              style: TextButton.styleFrom(
                                foregroundColor: tokens.accent,
                              ),
                              child: Text(
                                l10n.save,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 860),
                      // 编辑页里有长脚本输入框，实时 Liquid Glass 会随输入 / 滚动掉帧；
                      // 与 iOS 相同改用轻量磨砂（blurSigma 14）。
                      child: GlassPane(
                        borderRadius: BorderRadius.circular(GlassRadius.pane),
                        blurSigma: 14,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _label(l10n.sourceName),
                            _SourceField(
                              controller: _name,
                              hint: l10n.untitledSource,
                              onChanged: () => setState(() {}),
                            ),
                            const SizedBox(height: 12),
                            _label(l10n.sourceType),
                            _SourceField(
                              controller: _kind,
                              hint: 'musicfree / lx / script / http',
                              onChanged: () => setState(() {}),
                            ),
                            const SizedBox(height: 14),
                            _label(l10n.sourcePlatform),
                            const SizedBox(height: 6),
                            GlassSegmentedControl(
                              labels: [
                                for (final platform
                                    in SourcePlatformOption.values)
                                  platform.title(l10n),
                              ],
                              selectedIndex: SourcePlatformOption.values
                                  .indexOf(widget.draft.platform),
                              onChanged: (index) => setState(
                                () => widget.draft.platform =
                                    SourcePlatformOption.values[index],
                              ),
                            ),
                            const SizedBox(height: 14),
                            _label(l10n.sourceQuality),
                            const SizedBox(height: 6),
                            _QualityMenu(
                              options: _qualityOptions,
                              selected:
                                  _qualityOptions.contains(widget.draft.quality)
                                  ? widget.draft.quality
                                  : '320k',
                              onChanged: (value) =>
                                  setState(() => widget.draft.quality = value),
                            ),
                            if (!scriptFields) ...[
                              const SizedBox(height: 14),
                              _label(l10n.urlTemplate),
                              _SourceField(
                                controller: _template,
                                hint: 'https://example.com/url?source={source}&songId={id}&quality={quality}',
                                autocorrect: false,
                                type: TextInputType.url,
                                onChanged: () => setState(() {}),
                              ),
                            ],
                            if (scriptFields) ...[
                              const SizedBox(height: 14),
                              _label(l10n.scriptContent),
                              const SizedBox(height: 6),
                              _SourceField(
                                controller: _script,
                                hint: l10n.pasteSourceContent,
                                minLines: 8,
                                maxLines: 14,
                                monospaced: true,
                                autocorrect: false,
                                onChanged: () => setState(() {}),
                              ),
                            ],
                            if (!scriptFields) ...[
                              const SizedBox(height: 14),
                              _label(l10n.valuePath),
                              _SourceField(
                                controller: _urlPath,
                                hint: 'url',
                                autocorrect: false,
                                onChanged: () => setState(() {}),
                              ),
                            ],
                            const SizedBox(height: 14),
                            _label(l10n.sourceHeaders),
                            const SizedBox(height: 6),
                            _SourceField(
                              controller: _headers,
                              hint: l10n.headersHint,
                              minLines: 5,
                              maxLines: 10,
                              monospaced: true,
                              autocorrect: false,
                              onChanged: () => setState(() {}),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n.enable,
                                    style: GlassFont.of(
                                      context,
                                      14,
                                      GlassFontWeight.medium,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ),
                                GlassSwitch(
                                  value: widget.draft.enabled,
                                  onChanged: (value) => setState(
                                    () => widget.draft.enabled = value,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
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

  Widget _label(String text) {
    return Text(
      text,
      style: GlassFont.of(
        context,
        13,
        GlassFontWeight.semibold,
        letterSpacing: 0,
      ),
    );
  }
}

/// iOS 编辑页输入框：圆角 14、主文字 4.5% 底色、14pt。
class _SourceField extends StatelessWidget {
  const _SourceField({
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.minLines = 1,
    this.maxLines = 1,
    this.monospaced = false,
    this.autocorrect = true,
    this.type,
  });

  final TextEditingController controller;
  final String hint;
  final VoidCallback onChanged;
  final int minLines;
  final int? maxLines;
  final bool monospaced;
  final bool autocorrect;
  final TextInputType? type;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(14),
      shadows: const [],
      fill: tokens.label.withValues(alpha: 0.045),
      stroke: Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: TextField(
        controller: controller,
        minLines: minLines,
        maxLines: maxLines,
        keyboardType: type ?? (maxLines == 1 ? null : TextInputType.multiline),
        textInputAction: maxLines == 1
            ? TextInputAction.done
            : TextInputAction.newline,
        autocorrect: autocorrect,
        enableSuggestions: autocorrect,
        cursorColor: tokens.accent,
        style: GlassFont.of(
          context,
          14,
          GlassFontWeight.regular,
          letterSpacing: 0,
          monospaced: monospaced,
        ),
        decoration: InputDecoration(
          hintText: hint,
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
        ),
        onChanged: (_) => onChanged(),
      ),
    );
  }
}

/// 音质菜单（iOS `.pickerStyle(.menu)`）：当前档位胶囊 + 底部选项弹层。
class _QualityMenu extends StatelessWidget {
  const _QualityMenu({
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<String> options;
  final String selected;
  final ValueChanged<String> onChanged;

  static String _display(String raw) =>
      ThirdPartyAudioQuality.fromSourceValueOrDefault(raw).displayName;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.98,
      onTap: () async {
        final picked = await showGlassSheet<String>(
          context,
          builder: (sheetContext) => SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final option in options)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GlassPressable(
                        scale: 0.985,
                        onTap: () => Navigator.of(sheetContext).pop(option),
                        child: GlassPane(
                          borderRadius: BorderRadius.circular(16),
                          shadows: const [],
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Text(
                                _display(option),
                                style: GlassFont.of(
                                  sheetContext,
                                  15,
                                  option == selected
                                      ? GlassFontWeight.semibold
                                      : GlassFontWeight.medium,
                                ),
                              ),
                              const Spacer(),
                              if (option == selected)
                                Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: sheetContext.glass.accent,
                                  weight: 700,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        if (picked != null) onChanged(picked);
      },
      child: GlassPane(
        borderRadius: BorderRadius.circular(14),
        shadows: const [],
        fill: tokens.label.withValues(alpha: 0.045),
        stroke: Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _display(selected),
              style: GlassFont.of(context, 14, GlassFontWeight.medium),
            ),
            const SizedBox(width: 6),
            Icon(Icons.expand_more_rounded, size: 16, color: tokens.accent),
          ],
        ),
      ),
    );
  }
}
