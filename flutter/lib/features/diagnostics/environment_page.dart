import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_localizations.dart';

/// 运行环境信息页（占位，由诊断功能实现替换）。
class EnvironmentPage extends StatelessWidget {
  const EnvironmentPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.environmentInfo)),
      body: Center(child: Text(l10n.featureComingSoon)),
    );
  }
}
