import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_localizations.dart';

/// 日志查看页（占位，由诊断功能实现替换）。
class LogsPage extends StatelessWidget {
  const LogsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.logs)),
      body: Center(child: Text(l10n.featureComingSoon)),
    );
  }
}
