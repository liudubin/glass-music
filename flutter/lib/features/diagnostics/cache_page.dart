import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_localizations.dart';

/// 分类缓存统计页（占位，由诊断功能实现替换）。
class CachePage extends StatelessWidget {
  const CachePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.cacheStats)),
      body: Center(child: Text(l10n.featureComingSoon)),
    );
  }
}
