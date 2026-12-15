import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movex/core/di/service_locator.dart';
import 'package:movex/core/l10n/app_strings.dart';
import 'package:movex/core/services/update_checker_service.dart';
import 'package:movex/core/theme/app_theme.dart';
import 'package:movex/core/theme/movex_icons.dart';
import 'package:movex/core/widgets/square_tag.dart';

/// Shows a clean, non-intrusive update dialog when a newer GitHub Release exists.
Future<void> showUpdateAvailableDialog(
  BuildContext context, {
  required AppReleaseInfo release,
  required AppStrings strings,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _UpdateAvailableDialog(
      release: release,
      strings: strings,
    ),
  );
}

class _UpdateAvailableDialog extends StatefulWidget {
  const _UpdateAvailableDialog({
    required this.release,
    required this.strings,
  });

  final AppReleaseInfo release;
  final AppStrings strings;

  @override
  State<_UpdateAvailableDialog> createState() => _UpdateAvailableDialogState();
}

class _UpdateAvailableDialogState extends State<_UpdateAvailableDialog> {
  bool _downloading = false;
  double _progress = 0;
  String? _error;

  Future<void> _handleUpdateAction() async {
    final updater = sl<UpdateCheckerService>();
    final release = widget.release;

    if (Platform.isAndroid && release.downloadUrl != null) {
      setState(() {
        _downloading = true;
        _progress = 0;
        _error = null;
      });
      final ok = await updater.downloadAndInstallAndroidApk(
        release,
        onProgress: (p) {
          if (mounted) {
            setState(() => _progress = p);
          }
        },
      );
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _downloading = false;
          _error = widget.strings.updateDownloadFailed;
        });
      }
      return;
    }

    final targetUrl = release.downloadUrl ?? release.htmlUrl;
    final opened = await updater.openExternalUrl(targetUrl);
    if (!mounted) return;
    if (!opened) {
      await Clipboard.setData(ClipboardData(text: targetUrl));
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final release = widget.release;
    final accent = AppTheme.accentOf(context);
    final surfaceRaised = AppTheme.elevatedOf(context);

    return AlertDialog(
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(MovexIcons.download, color: accent, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(s.updateAvailableTitle)),
          SquareTag(
            label: release.tagName,
            accentColor: accent,
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (release.assetSizeBytes > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    '${release.assetName ?? release.tagName} · ${_formatMb(release.assetSizeBytes)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            if (release.releaseNotes.isNotEmpty)
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 180),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: surfaceRaised,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    release.releaseNotes,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ),
            if (_downloading) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.downloadingUpdate,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  Text(
                    '${(_progress * 100).round()}%',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  minHeight: 5,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppTheme.roseDanger),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (!_downloading)
          TextButton(
            onPressed: () async {
              await sl<UpdateCheckerService>().skipVersion(release.version);
              if (context.mounted) Navigator.of(context).pop();
            },
            child: Text(s.skipVersion),
          ),
        if (!_downloading)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.later),
          ),
        FilledButton(
          onPressed: _downloading ? null : _handleUpdateAction,
          child: Text(Platform.isAndroid ? s.updateNow : s.downloadUpdate),
        ),
      ],
    );
  }

  String _formatMb(int bytes) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}
