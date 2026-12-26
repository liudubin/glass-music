import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings/custom_font_store.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import 'personalization_widgets.dart';

/// 自定义字体管理页：当前字体 / 已安装字体 / 导入 / 恢复默认 / 字体大小。
///
/// 对应 iOS `CustomFontSheet`（font list + import + delete + fontScale slider）。
class CustomFontPage extends ConsumerStatefulWidget {
  const CustomFontPage({super.key});

  @override
  ConsumerState<CustomFontPage> createState() => _CustomFontPageState();
}

class _CustomFontPageState extends ConsumerState<CustomFontPage> {
  bool _busy = false;

  /// iOS `CustomFontSheet.previewText`（示例文案，iOS 也未本地化）。
  static const String _previewText = '示例：液态玻璃里的音乐 Glass Music 123';

  Future<void> _pickFont() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['ttf', 'otf', 'ttc'],
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final ok = await ref
          .read(settingsProvider.notifier)
          .importCustomFont(picked.name, bytes);
      if (!mounted) return;
      if (ok) ref.invalidate(customFontsProvider);
    } catch (_) {
      // 选择器不可用 / 文件读取失败：保持当前字体。
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreDefault() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showGlassConfirm(
      context,
      title: l10n.restoreDefault,
      confirmLabel: l10n.restoreDefault,
      cancelLabel: l10n.cancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref.read(settingsProvider.notifier).clearAllCustomFonts();
    if (!mounted) return;
    ref.invalidate(customFontsProvider);
  }

  Future<void> _selectFont(CustomFontEntry entry) async {
    final ok = await ref.read(settingsProvider.notifier).applyCustomFont(entry);
    if (!ok) return;
  }

  Future<void> _deleteFont(CustomFontEntry entry) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showGlassConfirm(
      context,
      title: l10n.deleteFont,
      message: entry.displayName,
      confirmLabel: l10n.delete,
      cancelLabel: l10n.cancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref.read(settingsProvider.notifier).deleteCustomFont(entry);
    if (!mounted) return;
    ref.invalidate(customFontsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final tokens = context.glass;
    final fontsAsync = ref.watch(customFontsProvider);
    final fonts = fontsAsync.value ?? const <CustomFontEntry>[];
    final activeName = settings.customFontName;
    final activePath = settings.customFontPath;
    final percent = (settings.fontScale * 100).round();
    return GlassPageScaffold(
      title: l10n.customFont,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // 当前字体
          PersonalizationGroup(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.currentFont,
                      style: GlassFont.of(
                        context,
                        13,
                        GlassFontWeight.semibold,
                        color: tokens.comment,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      activeName ?? l10n.font,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(context, 22, GlassFontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _previewText,
                      style: GlassFont.of(
                        context,
                        15,
                        GlassFontWeight.regular,
                        color: tokens.comment,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // 已安装字体
          PersonalizationGroup(
            title: l10n.installedFonts,
            children: [
              _FontRow(
                title: l10n.font,
                selected: activePath == null,
                onTap: controller.clearCustomFont,
              ),
              for (final entry in fonts) ...[
                const PersonalizationDivider(),
                _FontRow(
                  title: entry.displayName,
                  subtitle: entry.fileName,
                  selected: activePath == entry.path,
                  onTap: () => _selectFont(entry),
                  onDelete: () => _deleteFont(entry),
                ),
              ],
              if (fontsAsync.isLoading && !fontsAsync.hasValue)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: GlassLoader()),
                )
              else if (fonts.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  child: Text(
                    l10n.noFontsImported,
                    style: GlassFont.of(
                      context,
                      12,
                      GlassFontWeight.regular,
                      color: tokens.comment,
                      height: 1.35,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          // 导入 / 恢复默认
          Row(
            children: [
              Expanded(
                child: GlassPressable(
                  scale: 0.96,
                  onTap: _busy ? null : _pickFont,
                  child: GlassPane(
                    borderRadius: BorderRadius.circular(16),
                    blurSigma: 12,
                    shadows: const [],
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_circle_rounded,
                          size: 17,
                          color: tokens.label,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            l10n.importFont,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GlassFont.of(
                              context,
                              14,
                              GlassFontWeight.semibold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassPressable(
                  scale: 0.96,
                  onTap: _restoreDefault,
                  child: GlassPane(
                    borderRadius: BorderRadius.circular(16),
                    blurSigma: 12,
                    shadows: const [],
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.restart_alt_rounded,
                          size: 17,
                          color: tokens.label,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            l10n.restoreDefault,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GlassFont.of(
                              context,
                              14,
                              GlassFontWeight.semibold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // 字体大小
          PersonalizationGroup(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Text(
                          l10n.fontSize,
                          style: GlassFont.of(
                            context,
                            14,
                            GlassFontWeight.semibold,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '$percent%',
                          style: GlassFont.of(
                            context,
                            12,
                            GlassFontWeight.regular,
                            color: tokens.comment,
                            tabular: true,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: settings.fontScale.clamp(0.85, 1.3),
                      min: 0.85,
                      max: 1.3,
                      divisions: 9,
                      onChanged: controller.setFontScale,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FontRow extends StatelessWidget {
  const _FontRow({
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
    this.onDelete,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.985,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassFont.of(
                      context,
                      15,
                      GlassFontWeight.semibold,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlassFont.of(
                        context,
                        11,
                        GlassFontWeight.regular,
                        color: tokens.secondary,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (selected)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: tokens.accent,
                ),
              ),
            if (onDelete != null)
              IconButton(
                tooltip: AppLocalizations.of(context).deleteFont,
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: tokens.secondary,
                ),
              )
            else
              const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
