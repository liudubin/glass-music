import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/logging/app_logger.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/download/download_manager.dart';
import 'cache_service.dart';

String _categoryTitle(AppLocalizations l10n, CacheCategory category) {
  return switch (category) {
    CacheCategory.images => l10n.cacheImages,
    CacheCategory.temp => l10n.cacheTemp,
    CacheCategory.network => l10n.cacheNetwork,
    CacheCategory.downloads => l10n.cacheDownloads,
    CacheCategory.localMusic => l10n.localMusicLibrary,
    CacheCategory.logs => l10n.logs,
  };
}

IconData _categoryIcon(CacheCategory category) {
  return switch (category) {
    CacheCategory.images => Icons.image_outlined,
    CacheCategory.temp => Icons.folder_open_rounded,
    CacheCategory.network => Icons.cloud_outlined,
    CacheCategory.downloads => Icons.download_outlined,
    CacheCategory.localMusic => Icons.library_music_outlined,
    CacheCategory.logs => Icons.description_outlined,
  };
}

/// 分类缓存统计与清理页（移植 iOS `AppCacheManager` 的统计 / 逐项清理 / 清理全部）：
///
/// 总数卡片 + 六个分类（图片缓存 / 临时文件 / 网络缓存 / 下载文件 / 本地音乐 / 日志）
/// 各自显示大小与「清理缓存」；底部「清理全部」只清图片缓存 + 临时文件 + 日志，
/// 保留下载文件与本地音乐（确认弹窗里也列出这三类）。支持下拉刷新与右上刷新。
/// 统计在后台串行重算，并用 generation 守卫丢弃过期结果。
class CachePage extends ConsumerStatefulWidget {
  const CachePage({super.key});

  @override
  ConsumerState<CachePage> createState() => _CachePageState();
}

class _CachePageState extends ConsumerState<CachePage> {
  CacheSizes? _sizes;
  bool _busy = false;

  /// 每次发起统计自增；只有最后一次发起的统计能写入界面。
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  CacheInspector get _inspector => ref.read(cacheInspectorProvider);

  Future<void> _refresh() async {
    final generation = ++_generation;
    CacheSizes sizes;
    try {
      sizes = await _inspector.measure();
    } catch (error) {
      AppLog.w('CachePage', 'measure cache failed: $error');
      sizes = _sizes ?? const CacheSizes.empty();
    }
    if (!mounted || generation != _generation) return;
    setState(() => _sizes = sizes);
  }

  /// Flutter 图片内存缓存（`PaintingBinding.imageCache`）也一起清，避免清完仍显示旧图。
  void _clearMemoryImageCache() {
    final cache = PaintingBinding.instance.imageCache;
    cache.clear();
    cache.clearLiveImages();
  }

  /// 下载文件走 `DownloadManager.delete`，保证索引与界面状态同步；之后再清掉目录里
  /// 未被索引的残留（含 `index.json`，此时管理器状态已为空）。
  Future<void> _clearDownloadedFiles() async {
    final manager = ref.read(downloadManagerProvider.notifier);
    final items = List.of(ref.read(downloadManagerProvider).items);
    for (final item in items) {
      await manager.delete(item.id);
    }
    await manager.flushPersistence();
  }

  Future<void> _clearCategory(CacheCategory category) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showGlassConfirm(
      context,
      title: l10n.clearCache,
      message: _categoryTitle(l10n, category),
      confirmLabel: l10n.confirm,
      cancelLabel: l10n.cancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      if (category == CacheCategory.logs) {
        // 先清日志中心（内存环缓存 + 文件），再清目录里的残留；否则清完目录内存里还有。
        await AppLog.clear();
      }
      if (category == CacheCategory.downloads) {
        await _clearDownloadedFiles();
      }
      await _inspector.clear(category);
      if (category == CacheCategory.images) _clearMemoryImageCache();
      if (mounted) showGlassToast(context, l10n.cacheCleared);
    } catch (error) {
      AppLog.w('CachePage', 'clear ${category.storageKey} failed: $error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        unawaited(_refresh());
      }
    }
  }

  Future<void> _clearAll() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showGlassConfirm(
      context,
      title: l10n.clearAllCaches,
      // 只列会清的三类：下载文件 / 本地音乐不在其中，不会被删除。
      message: '${l10n.cacheImages} · ${l10n.cacheTemp} · ${l10n.logs}',
      confirmLabel: l10n.confirm,
      cancelLabel: l10n.cancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      await AppLog.clear();
      await _inspector.clearAll();
      _clearMemoryImageCache();
      if (mounted) showGlassToast(context, l10n.cacheCleared);
    } catch (error) {
      AppLog.w('CachePage', 'clear all caches failed: $error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        unawaited(_refresh());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final sizes = _sizes;
    return GlassPageScaffold(
      title: l10n.cacheStats,
      actions: [
        GlassIconButton(
          tooltip: l10n.refresh,
          icon: Icons.refresh_rounded,
          onPressed: _busy ? null : () => unawaited(_refresh()),
        ),
      ],
      body: sizes == null
          ? Center(child: GlassLoadingState(label: l10n.loading))
          : RefreshIndicator(
              color: tokens.accent,
              backgroundColor: tokens.card,
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  _TotalCard(totalBytes: sizes.total),
                  const SizedBox(height: 14),
                  GlassPane(
                    borderRadius: BorderRadius.circular(GlassRadius.pane),
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      children: [
                        for (final category in CacheCategory.values) ...[
                          if (category.index > 0)
                            Padding(
                              padding: const EdgeInsets.only(left: 14),
                              child: Container(
                                height: 0.7,
                                color: tokens.secondary.withValues(alpha: 0.12),
                              ),
                            ),
                          _CacheRow(
                            category: category,
                            bytes: sizes.bytesFor(category),
                            busy: _busy,
                            onClear: () => unawaited(_clearCategory(category)),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: GlassButton(
                      key: const ValueKey('cache-clear-all'),
                      title: l10n.clearAllCaches,
                      icon: Icons.delete_sweep_outlined,
                      busy: _busy,
                      onPressed: () => unawaited(_clearAll()),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${l10n.cacheImages} · ${l10n.cacheTemp} · ${l10n.logs}',
                    textAlign: TextAlign.center,
                    style: GlassFont.of(
                      context,
                      11,
                      GlassFontWeight.regular,
                      color: tokens.secondary,
                      letterSpacing: 0,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// 总缓存卡片：存储图标 + 「分类缓存统计」+ 总数（18pt 粗体等宽数字）。
class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.totalBytes});

  final int totalBytes;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    return GlassPane(
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(Icons.storage_rounded, size: 20, color: tokens.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.cacheStats,
              style: GlassFont.of(context, 14, GlassFontWeight.semibold),
            ),
          ),
          Text(
            formatCacheBytes(totalBytes),
            style: GlassFont.of(
              context,
              18,
              GlassFontWeight.bold,
              color: tokens.label,
              tabular: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// 单个分类行：图标 + 名称 / 大小 + 右侧「清理缓存」胶囊。
class _CacheRow extends StatelessWidget {
  const _CacheRow({
    required this.category,
    required this.bytes,
    required this.busy,
    required this.onClear,
  });

  final CacheCategory category;
  final int bytes;
  final bool busy;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final enabled = bytes > 0 && !busy;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Icon(_categoryIcon(category), size: 18, color: tokens.secondary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _categoryTitle(l10n, category),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GlassFont.of(
                    context,
                    13.5,
                    GlassFontWeight.semibold,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatCacheBytes(bytes),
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
          ),
          const SizedBox(width: 8),
          _ClearChip(
            key: ValueKey('cache-clear-${category.storageKey}'),
            label: l10n.clearCache,
            enabled: enabled,
            onTap: enabled ? onClear : null,
          ),
        ],
      ),
    );
  }
}

class _ClearChip extends StatelessWidget {
  const _ClearChip({
    super.key,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return GlassPressable(
      scale: 0.96,
      onTap: onTap,
      child: GlassPane(
        borderRadius: BorderRadius.circular(999),
        shadows: const [],
        fill: tokens.accent.withValues(alpha: enabled ? 0.10 : 0.04),
        stroke: Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          style: GlassFont.of(
            context,
            11,
            GlassFontWeight.semibold,
            color: enabled
                ? tokens.accent
                : tokens.secondary.withValues(alpha: 0.5),
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}
