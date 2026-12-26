import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/theme/glass_theme_colors.dart';
import '../../core/widgets/glass_kit.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../services/plugin/plugin_manager.dart';
import '../../services/plugin/plugin_providers.dart';

/// 应用包信息（`PackageInfo` 的可覆盖快照）。
@immutable
class AppBuildInfo {
  const AppBuildInfo({
    required this.appName,
    required this.version,
    required this.buildNumber,
  });

  final String appName;
  final String version;
  final String buildNumber;
}

/// `PackageInfo.fromPlatform()`；失败（测试 / 平台不支持）时返回占位值。
final appBuildInfoProvider = FutureProvider<AppBuildInfo>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    return AppBuildInfo(
      appName: info.appName,
      version: info.version,
      buildNumber: info.buildNumber,
    );
  } catch (_) {
    return const AppBuildInfo(
      appName: 'Glass Music',
      version: '-',
      buildNumber: '-',
    );
  }
});

/// Android 设备信息（对应 iOS 运行环境里的「设备型号 / 系统版本」）。
@immutable
class DeviceEnvironment {
  const DeviceEnvironment({
    required this.manufacturer,
    required this.model,
    required this.androidRelease,
    required this.sdkInt,
    required this.supportedAbis,
  });

  final String manufacturer;
  final String model;
  final String androidRelease;
  final int sdkInt;
  final List<String> supportedAbis;

  String get deviceLabel {
    final parts = [
      manufacturer.trim(),
      model.trim(),
    ].where((part) => part.isNotEmpty);
    return parts.join(' ');
  }
}

/// `DeviceInfoPlugin().androidInfo`；非 Android / 插件调用失败时返回 null。
final deviceEnvironmentProvider = FutureProvider<DeviceEnvironment?>((
  ref,
) async {
  try {
    final info = await DeviceInfoPlugin().androidInfo;
    return DeviceEnvironment(
      manufacturer: info.manufacturer,
      model: info.model,
      androidRelease: info.version.release,
      sdkInt: info.version.sdkInt,
      supportedAbis: info.supportedAbis,
    );
  } catch (_) {
    return null;
  }
});

/// 应用支持目录 + 文档目录（任一路径解析失败时为 null）。
@immutable
class StoragePaths {
  const StoragePaths({this.support, this.documents});

  final String? support;
  final String? documents;

  /// 两行路径（支持目录在上，文档目录在下）。
  String get display {
    final parts = [support, documents].whereType<String>();
    return parts.isEmpty ? '—' : parts.join('\n');
  }
}

final storagePathsProvider = FutureProvider<StoragePaths>((ref) async {
  String? support;
  String? documents;
  try {
    support = (await ref.watch(appSupportDirectoryProvider)).path;
  } catch (_) {
    // 忽略：页面显示占位
  }
  try {
    documents = (await ref.watch(appDocumentsDirectoryProvider)).path;
  } catch (_) {
    // 忽略：页面显示占位
  }
  return StoragePaths(support: support, documents: documents);
});

/// Dart / Flutter / 引擎 / JS 运行时信息。
///
/// Flutter SDK 与引擎版本在运行时没有公开 API：这里展示 `Platform.version` 里的 Dart 版本；
/// 若构建时用 `--dart-define=FLUTTER_VERSION=...` / `FLUTTER_ENGINE_VERSION=...` 注入，也会一并显示。
/// JS 运行时即第三方音源所用的 QuickJS（`PluginManager.jsRuntimeAvailable`）。
String buildRuntimeInfo() {
  final dartVersion = Platform.version.split(' ').first;
  const flutterVersion = String.fromEnvironment('FLUTTER_VERSION');
  const engineVersion = String.fromEnvironment('FLUTTER_ENGINE_VERSION');
  final parts = <String>[
    'Dart $dartVersion',
    if (flutterVersion.isNotEmpty) 'Flutter $flutterVersion',
    if (engineVersion.isNotEmpty) 'Engine $engineVersion',
    'JS ${PluginManager.jsRuntimeAvailable ? '✓' : '✗'}',
  ];
  return parts.join(' · ');
}

/// 运行环境信息页（移植 iOS `RuntimeEnvironmentRows` + 运行环境 sheet）：
/// 应用版本 / 构建号、设备厂商与型号、Android 版本与 API、ABI、运行时、界面语言、
/// 应用支持目录与文档目录；底部「复制全部」把上述内容写入剪贴板（toast `copied`）。
class EnvironmentPage extends ConsumerWidget {
  const EnvironmentPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.glass;
    final build = ref.watch(appBuildInfoProvider);
    final device = ref.watch(deviceEnvironmentProvider);
    final storage = ref.watch(storagePathsProvider);
    final language = ref.watch(settingsProvider.select((s) => s.language));

    final buildInfo = build.value;
    final environment = device.value;
    final paths = storage.value;
    final loading = build.isLoading || device.isLoading || storage.isLoading;

    final deviceLabel = environment?.deviceLabel ?? '';
    final abis = environment?.supportedAbis ?? const <String>[];
    final rows = <({String label, String value})>[
      (
        label: l10n.appTitle,
        value: buildInfo == null ? '—' : 'v${buildInfo.version}',
      ),
      (label: l10n.buildNumber, value: buildInfo?.buildNumber ?? '—'),
      (label: l10n.deviceModel, value: deviceLabel.isEmpty ? '—' : deviceLabel),
      (
        label: l10n.osVersion,
        value: environment == null
            ? '—'
            : 'Android ${environment.androidRelease} (API ${environment.sdkInt})',
      ),
      (label: l10n.runtimeInfo, value: buildRuntimeInfo()),
      (label: l10n.supportedAbis, value: abis.isEmpty ? '—' : abis.join(', ')),
      (
        label: l10n.language,
        value: language == 'en' ? l10n.languageEnglish : l10n.languageChinese,
      ),
      (label: l10n.storagePath, value: paths?.display ?? '—'),
    ];

    Future<void> copyAll() async {
      final text = rows
          .map((row) => '${row.label}: ${row.value.replaceAll('\n', ' | ')}')
          .join('\n');
      await Clipboard.setData(ClipboardData(text: text));
      if (!context.mounted) return;
      showGlassToast(context, l10n.copied);
    }

    return GlassPageScaffold(
      title: l10n.environmentInfo,
      actions: [
        GlassIconButton(
          tooltip: l10n.refresh,
          icon: Icons.refresh_rounded,
          onPressed: () {
            ref.invalidate(appBuildInfoProvider);
            ref.invalidate(deviceEnvironmentProvider);
            ref.invalidate(storagePathsProvider);
          },
        ),
      ],
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          GlassPane(
            borderRadius: BorderRadius.circular(GlassRadius.pane),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0)
                    Container(
                      height: 0.7,
                      color: tokens.secondary.withValues(alpha: 0.12),
                    ),
                  _EnvironmentRow(label: rows[i].label, value: rows[i].value),
                ],
              ],
            ),
          ),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(child: GlassLoader(size: GlassLoaderSize.compact)),
            ),
          const SizedBox(height: 18),
          Center(
            child: GlassButton(
              title: l10n.copyAll,
              icon: Icons.copy_all_rounded,
              onPressed: copyAll,
            ),
          ),
        ],
      ),
    );
  }
}

/// 一行：左侧 12.5pt 注释标签，右侧 12.5pt 中等字重值（右对齐，可换行）。
class _EnvironmentRow extends StatelessWidget {
  const _EnvironmentRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: GlassFont.of(
                context,
                12.5,
                GlassFontWeight.regular,
                color: tokens.secondary,
                letterSpacing: 0,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: GlassFont.of(
                context,
                12.5,
                GlassFontWeight.medium,
                color: tokens.label,
                letterSpacing: 0,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
