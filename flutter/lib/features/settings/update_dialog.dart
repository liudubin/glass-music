import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../services/update/update_service.dart';

Future<void> showUpdateDialog(
  BuildContext context,
  UpdateInfo info,
  UpdateService service,
) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpdateDialog(info: info, service: service),
  );
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.info, required this.service});

  final UpdateInfo info;
  final UpdateService service;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  int _received = 0;
  int _total = 0;
  File? _file;
  String? _error;

  Future<void> _download() async {
    setState(() {
      _downloading = true;
      _error = null;
      _received = 0;
      _total = widget.info.size ?? 0;
    });
    try {
      final file = await widget.service.download(
        widget.info,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _received = received;
            _total = total > 0 ? total : _total;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _file = file;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _install() async {
    final file = _file;
    if (file == null) return;
    try {
      await widget.service.install(file);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final progress = _total > 0 ? (_received / _total).clamp(0.0, 1.0) : null;
    return AlertDialog(
      title: Text('${l10n.updateAvailable} · v${widget.info.version}'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${l10n.version} ${widget.info.version} (${widget.info.build})',
                style: theme.textTheme.labelMedium,
              ),
              if (widget.info.notes.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(l10n.updateNotes, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  widget.info.notes.trim(),
                  maxLines: 12,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                ),
              ],
              if (_file != null) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.downloadedApkInstallHint,
                  style: theme.textTheme.bodySmall,
                ),
              ],
              if (_downloading) ...[
                const SizedBox(height: 14),
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 6),
                Text(
                  progress == null
                      ? l10n.downloading
                      : '${(progress * 100).round()}%',
                  style: theme.textTheme.labelSmall,
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _downloading ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.later),
        ),
        if (_file == null)
          FilledButton(
            onPressed: _downloading ? null : _download,
            child: Text(_downloading ? l10n.downloading : l10n.download),
          )
        else
          FilledButton(onPressed: _install, child: Text(l10n.install)),
      ],
    );
  }
}
