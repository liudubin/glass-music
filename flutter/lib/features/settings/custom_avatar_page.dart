import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/widgets/glass_avatar.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import 'personalization_widgets.dart';

/// 自定义头像：选择相册图片（`avatar.<ext>` 保存在 app support）、恢复默认头像。
///
/// 对应 iOS `ProfileAvatarStore` + 「我的」页头像相机角标的换头像 / 恢复账号头像。
class CustomAvatarPage extends ConsumerStatefulWidget {
  const CustomAvatarPage({super.key});

  @override
  ConsumerState<CustomAvatarPage> createState() => _CustomAvatarPageState();
}

class _CustomAvatarPageState extends ConsumerState<CustomAvatarPage> {
  bool _picking = false;

  Future<void> _pickAvatar() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      await ref
          .read(settingsProvider.notifier)
          .chooseAvatar(bytes, sourceName: picked.name);
    } catch (_) {
      // 选择器不可用 / 读取失败：保持当前头像。
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final hasAvatar = settings.avatarPath != null;
    return GlassPageScaffold(
      title: l10n.customAvatar,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          PersonalizationGroup(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(child: GlassAvatarImage(size: 120, iconSize: 50)),
              ),
            ],
          ),
          const SizedBox(height: 18),
          PersonalizationGroup(
            children: [
              PersonalizationRow(
                icon: Icons.photo_camera_rounded,
                title: l10n.chooseAvatar,
                enabled: !_picking,
                onTap: _pickAvatar,
              ),
              const PersonalizationDivider(),
              PersonalizationRow(
                icon: Icons.restart_alt_rounded,
                title: l10n.resetAvatar,
                enabled: hasAvatar,
                onTap: controller.resetAvatar,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
