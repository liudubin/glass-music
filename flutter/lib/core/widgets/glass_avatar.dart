import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/settings_controller.dart';
import '../theme/glass_theme_colors.dart';

/// 头像展示组件：自定义头像 > 账号网络头像 > 占位。
///
/// 供「我的」页 / 账号卡 / 其他头像位置复用。自定义头像来自设置里的
/// `avatarPath`（`customAvatarPathProvider`），与 iOS `ProfileAvatarStore` 的优先级一致。
/// 相机角标、点击换头像等交互由调用方保留（「我的」页原 `_Avatar` 可在
/// `ClipOval` 内直接替换成此组件）。
class GlassAvatarImage extends ConsumerWidget {
  const GlassAvatarImage({
    super.key,
    required this.size,
    this.networkUrl,
    this.iconSize,
  });

  final double size;
  final String? networkUrl;
  final double? iconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.glass;
    final customPath = ref.watch(customAvatarPathProvider);
    final placeholder = Container(
      width: size,
      height: size,
      color: tokens.label.withValues(alpha: 0.08),
      alignment: Alignment.center,
      child: Icon(
        Icons.person_rounded,
        size: iconSize ?? size * 0.42,
        color: tokens.secondary,
      ),
    );
    Widget image;
    if (customPath != null &&
        customPath.isNotEmpty &&
        File(customPath).existsSync()) {
      image = Image.file(
        File(customPath),
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => placeholder,
      );
    } else if (networkUrl != null && networkUrl!.isNotEmpty) {
      image = CachedNetworkImage(
        imageUrl: networkUrl!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        memCacheWidth: (size * 3).round(),
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => placeholder,
      );
    } else {
      image = placeholder;
    }
    return ClipOval(
      child: SizedBox(width: size, height: size, child: image),
    );
  }
}
