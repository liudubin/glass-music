import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';

/// 弹层顶栏（iOS 内联导航栏观感）：38pt 高、居中 17pt 半粗标题、右侧「完成 / 关闭」。
class GlassSheetHeader extends StatelessWidget {
  const GlassSheetHeader({
    super.key,
    required this.title,
    this.trailing = const [],
  });

  final String title;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 64),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: GlassFont.of(context, 17, GlassFontWeight.semibold),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Row(mainAxisSize: MainAxisSize.min, children: trailing),
            ),
          ],
        ),
      ),
    );
  }
}

/// 圆形头像（iOS `CommentRow` / `ArtistHomeSheet` 头像）：无图或加载失败时为玻璃底 + 人形图标。
class GlassAvatar extends StatelessWidget {
  const GlassAvatar({super.key, this.url, this.size = 36, this.iconSize});

  final String? url;
  final double size;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final fallback = Container(
      width: size,
      height: size,
      color: tokens.paneFill,
      alignment: Alignment.center,
      child: Icon(
        Icons.person_rounded,
        size: iconSize ?? size * 0.42,
        color: tokens.secondary,
      ),
    );
    final target = (size * 3 * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: url == null || url!.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: url!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                memCacheWidth: target,
                memCacheHeight: target,
                fadeOutDuration: const Duration(milliseconds: 180),
                placeholder: (_, _) => fallback,
                errorWidget: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

/// 内联搜索框（iOS `ArtistHomeSheet` / `PlaylistView` 搜索）：圆角 14 玻璃面 + 放大镜 + 清除。
/// [controller] 由调用方持有，清除按钮会同步清空文本并回调 [onChanged]。
class GlassSearchField extends StatelessWidget {
  const GlassSearchField({
    super.key,
    required this.hint,
    required this.controller,
    required this.onChanged,
  });

  final String hint;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(14),
      shadows: const [],
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 15, color: tokens.secondary),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              cursorColor: tokens.accent,
              style: GlassFont.of(
                context,
                14,
                GlassFontWeight.regular,
                letterSpacing: 0,
              ),
              decoration: InputDecoration(
                hintText: hint,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                hintStyle: GlassFont.of(
                  context,
                  14,
                  GlassFontWeight.regular,
                  color: tokens.secondary,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              if (value.text.isEmpty) return const SizedBox.shrink();
              return GlassPressable(
                scale: 0.9,
                onTap: () {
                  controller.clear();
                  onChanged('');
                },
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.cancel_rounded,
                    size: 15,
                    color: tokens.secondary,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// 专辑发行时间：epoch 毫秒 → `yyyy-MM-dd`（未知 / 无效返回空串）。
String formatPublishDate(int? milliseconds) {
  if (milliseconds == null || milliseconds <= 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  return '${date.year}-${_twoDigits(date.month)}-${_twoDigits(date.day)}';
}

/// 评论时间（iOS `glassRelativeTime` 的绝对时间近似）：当天显示 `HH:mm`，
/// 当年显示 `MM-dd`，更早显示 `yyyy-MM-dd`。
String formatCommentTime(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);
  final day = DateTime(time.year, time.month, time.day);
  if (!day.isBefore(today) && !day.isAfter(today)) {
    return '${_twoDigits(time.hour)}:${_twoDigits(time.minute)}';
  }
  if (time.year == current.year) {
    return '${_twoDigits(time.month)}-${_twoDigits(time.day)}';
  }
  return '${time.year}-${_twoDigits(time.month)}-${_twoDigits(time.day)}';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');
