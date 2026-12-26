import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import 'personalization_widgets.dart';

/// 壁纸 / 背景色 / 壁纸模糊设置页。
///
/// 对应 iOS 设置页「动态壁纸」展开面板：上传壁纸、清除当前背景、背景色（色盘 + 取色器）、
/// 恢复默认背景。Android 端把「当前壁纸 + 模糊开关」与「背景色」放在同一页。
class WallpaperSettingsPage extends ConsumerStatefulWidget {
  const WallpaperSettingsPage({super.key});

  @override
  ConsumerState<WallpaperSettingsPage> createState() =>
      _WallpaperSettingsPageState();
}

class _WallpaperSettingsPageState extends ConsumerState<WallpaperSettingsPage> {
  bool _picking = false;

  /// 背景色预设（0xRRGGBB）：浅色系为主，附深色系。
  static const List<int> _backgroundPresets = [
    0xF2F2F7,
    0xFFFFFF,
    0xEAF2FF,
    0xE8F5EC,
    0xFFF4E6,
    0xFCE8EF,
    0xEDE9FE,
    0xE6F7F6,
    0x1C1C1E,
    0x0A0A0C,
  ];

  Future<void> _pickWallpaper() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      await ref
          .read(settingsProvider.notifier)
          .chooseWallpaper(bytes, sourceName: picked.name);
    } catch (_) {
      // 选择器不可用 / 读取失败：保持当前壁纸不变。
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final tokens = context.glass;
    final wallpaperPath = settings.wallpaperPath;
    return GlassPageScaffold(
      title: l10n.wallpaper,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          PersonalizationGroup(
            title: l10n.wallpaper,
            children: [
              if (wallpaperPath != null && wallpaperPath.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      height: 150,
                      width: double.infinity,
                      child: Image.file(
                        File(wallpaperPath),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => ColoredBox(
                          color: tokens.label.withValues(alpha: 0.06),
                          child: Icon(
                            Icons.broken_image_rounded,
                            color: tokens.secondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              PersonalizationRow(
                icon: Icons.photo_library_rounded,
                title: l10n.wallpaperChoose,
                subtitle: wallpaperPath == null ? l10n.wallpaperNone : null,
                onTap: _pickWallpaper,
              ),
              const PersonalizationDivider(),
              PersonalizationRow(
                icon: Icons.hide_image_rounded,
                title: l10n.wallpaperNone,
                enabled: wallpaperPath != null,
                onTap: controller.clearWallpaper,
              ),
              const PersonalizationDivider(),
              PersonalizationToggleRow(
                icon: Icons.blur_on_rounded,
                title: l10n.wallpaperBlur,
                value: settings.wallpaperBlur,
                onChanged: controller.setWallpaperBlur,
              ),
            ],
          ),
          const SizedBox(height: 18),
          PersonalizationGroup(
            title: l10n.backgroundColor,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final rgb in _backgroundPresets)
                      ColorSwatchDot(
                        color: Color(0xFF000000 | rgb),
                        selected: settings.backgroundHex == rgb,
                        semanticLabel:
                            '#${rgb.toRadixString(16).padLeft(6, '0')}',
                        onTap: () => controller.setBackgroundHex(rgb),
                      ),
                  ],
                ),
              ),
              const PersonalizationDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: HexColorField(
                  initialHex: settings.backgroundHex,
                  onApply: controller.setBackgroundHex,
                  applyLabel: l10n.save,
                ),
              ),
              const PersonalizationDivider(),
              PersonalizationRow(
                icon: Icons.restart_alt_rounded,
                title: l10n.restoreDefault,
                enabled: settings.backgroundHex != null,
                onTap: () => controller.setBackgroundHex(null),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
