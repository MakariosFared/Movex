import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movex/core/l10n/app_strings.dart';
import 'package:movex/core/l10n/locale_cubit.dart';
import 'package:movex/core/theme/app_theme.dart';
import 'package:movex/core/widgets/empty_state_view.dart';
import 'package:movex/core/widgets/hero_heading.dart';
import 'package:movex/core/widgets/movex_card.dart';
import 'package:movex/features/discovery/presentation/cubit/discovery_cubit.dart';
import 'package:movex/features/web_portal/presentation/cubit/web_portal_cubit.dart';
import 'package:movex/core/theme/movex_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

class WebPortalPage extends StatelessWidget {
  const WebPortalPage({
    super.key,
    required this.isDesktop,
    required this.onOpenSettings,
  });

  final bool isDesktop;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(context.watch<LocaleCubit>().state);
    final discovery = context.watch<DiscoveryCubit>().state;
    final portal = context.watch<WebPortalCubit>().state;
    final portalUrl =
        discovery.portalUrl ?? 'http://127.0.0.1:${discovery.httpPort}';
    final accent = AppTheme.accentOf(context);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          isDesktop ? 28 : 20,
          isDesktop ? 24 : 14,
          isDesktop ? 28 : 20,
          28,
        ),
        children: [
          HeroHeading(
            title: s.portalTitle,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(
                  value: portal.portalEnabled,
                  onChanged: (v) =>
                      context.read<WebPortalCubit>().setPortalEnabled(v),
                ),
                if (!isDesktop)
                  IconButton(
                    onPressed: onOpenSettings,
                    tooltip: s.settings,
                    icon: Icon(MovexIcons.settings, size: 22),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.portalSubtitle,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 22),
          LayoutBuilder(
            builder: (context, constraints) {
              final sideBySide = constraints.maxWidth >= 740;
              final qrBox = MovexCard(
                padding: const EdgeInsets.all(16),
                borderRadius: 24,
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: QrImageView(
                        data: portalUrl,
                        size: 184,
                        backgroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 14),
                    InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: portalUrl));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('${s.copied}: $portalUrl')),
                        );
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.elevatedOf(context),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: portal.portalEnabled
                                      ? accent
                                      : AppTheme.roseDanger,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  portalUrl,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.copyWith(fontSize: 13),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(MovexIcons.copy, size: 15),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );

              final controlsBox = MovexCard(
                padding: const EdgeInsets.all(18),
                borderRadius: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.pinProtection,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        Switch(
                          value: portal.pinRequired,
                          onChanged: (v) =>
                              context.read<WebPortalCubit>().setPinRequired(v),
                        ),
                      ],
                    ),
                    if (portal.pinRequired) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final ch in portal.pin.split(''))
                                    Container(
                                      width: 40,
                                      height: 44,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: AppTheme.elevatedOf(context),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        ch,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () =>
                                context.read<WebPortalCubit>().regeneratePin(),
                            icon: Icon(
                              MovexIcons.refresh,
                              size: 16,
                            ),
                            label: Text(s.regeneratePin),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _pickFilesForPortal(context),
                        icon: Icon(MovexIcons.filePlus, size: 18),
                        label: Text(s.shareToPortal),
                      ),
                    ),
                  ],
                ),
              );

              if (!sideBySide) {
                return Column(
                  children: [
                    qrBox,
                    const SizedBox(height: 14),
                    controlsBox,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 280, child: qrBox),
                  const SizedBox(width: 20),
                  Expanded(child: controlsBox),
                ],
              );
            },
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: Text(
                  s.sharedFilesTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                onPressed: () => _pickFilesForPortal(context),
                icon: Icon(MovexIcons.plus, size: 16),
                label: Text(s.shareToPortal),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (portal.sharedFiles.isEmpty)
            EmptyStateView(
              icon: MovexIcons.folderOpen,
              title: s.sharedFilesTitle,
              subtitle: s.noSharedFiles,
              actionLabel: s.shareToPortal,
              onAction: () => _pickFilesForPortal(context),
            )
          else
            Column(
              children: [
                for (var i = 0; i < portal.sharedFiles.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceOf(context),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(MovexIcons.file, size: 19),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                portal.sharedFiles[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                              Text(
                                AppStrings.formatBytes(
                                  portal.sharedFiles[i].sizeBytes,
                                ),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => context
                              .read<WebPortalCubit>()
                              .removeSharedFile(portal.sharedFiles[i].id),
                          icon: Icon(MovexIcons.trash, size: 18),
                          color: AppTheme.roseDanger,
                        ),
                      ],
                    ),
                  ),
                  if (i < portal.sharedFiles.length - 1)
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      indent: 52,
                      color: AppTheme.hairlineOf(context),
                    ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _pickFilesForPortal(BuildContext context) async {
    final result = await FilePicker.pickFiles();
    if (result.isEmpty || !context.mounted) return;
    final files = result
        .map((f) => f.path)
        .whereType<String>()
        .map(File.new)
        .toList();
    if (files.isEmpty) return;
    await context.read<WebPortalCubit>().shareFiles(files);
  }
}
