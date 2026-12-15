import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movex/core/l10n/app_strings.dart';
import 'package:movex/core/l10n/locale_cubit.dart';
import 'package:movex/core/theme/app_theme.dart';
import 'package:movex/core/widgets/empty_state_view.dart';
import 'package:movex/core/widgets/hero_heading.dart';
import 'package:movex/core/widgets/movex_card.dart';
import 'package:movex/core/widgets/shimmer_placeholder.dart';
import 'package:movex/core/widgets/square_tag.dart';
import 'package:movex/features/app_manager/presentation/cubit/apps_cubit.dart';
import 'package:movex/features/discovery/domain/entities/peer_device.dart';
import 'package:movex/features/discovery/presentation/cubit/discovery_cubit.dart';
import 'package:movex/features/gallery/domain/entities/compress_mode.dart';
import 'package:movex/features/gallery/presentation/cubit/gallery_cubit.dart';
import 'package:movex/features/smart_inbox/presentation/cubit/inbox_cubit.dart';
import 'package:movex/core/theme/movex_icons.dart';

/// Unified Library screen housing Photos (Smart Compress) and Apps (Split-APK).
class LibraryPage extends StatelessWidget {
  const LibraryPage({
    super.key,
    required this.isDesktop,
    required this.selectedSegment,
    required this.onSegmentChanged,
    required this.onOpenSettings,
  });

  final bool isDesktop;
  final int selectedSegment;
  final ValueChanged<int> onSegmentChanged;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(context.watch<LocaleCubit>().state);
    final galleryState = context.watch<GalleryCubit>().state;
    final appsState = context.watch<AppsCubit>().state;
    final peers = context.watch<DiscoveryCubit>().state.peers;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              isDesktop ? 28 : 20,
              isDesktop ? 24 : 14,
              isDesktop ? 28 : 20,
              10,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HeroHeading(
                  title: s.libraryTitle,
                  trailing: !isDesktop
                      ? IconButton(
                          onPressed: onOpenSettings,
                          tooltip: s.settings,
                          icon: Icon(MovexIcons.settings, size: 22),
                        )
                      : null,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _SegmentSwitcher(
                      selectedIndex: selectedSegment,
                      labels: [s.galleryTitle, s.appsTitle],
                      onChanged: onSegmentChanged,
                    ),
                    const Spacer(),
                    if (selectedSegment == 0)
                      _buildPhotoSourceControls(context, s, galleryState, peers)
                    else
                      _buildAppSourceControls(context, s, appsState, peers),
                  ],
                ),
                const SizedBox(height: 12),
                if (selectedSegment == 0)
                  _CompressPresetStrip(
                    selected: galleryState.compressMode,
                    strings: s,
                    onSelect: (m) =>
                        context.read<GalleryCubit>().setCompressMode(m),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          onChanged: (q) =>
                              context.read<AppsCubit>().setSearchQuery(q),
                          decoration: InputDecoration(
                            prefixIcon: Icon(
                              MovexIcons.search,
                              size: 18,
                            ),
                            hintText: s.searchApps,
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _QuietToggleChip(
                        label: s.showSystemApps,
                        selected: appsState.includeSystem,
                        onTap: () {
                          final next = !appsState.includeSystem;
                          if (appsState.remotePeer != null) {
                            context.read<AppsCubit>().loadPeerApps(
                                  appsState.remotePeer!,
                                  includeSystem: next,
                                );
                          } else {
                            context
                                .read<AppsCubit>()
                                .loadLocalApps(includeSystem: next);
                          }
                        },
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Expanded(
            child: selectedSegment == 0
                ? _buildPhotoGrid(context, s, galleryState, isDesktop)
                : _buildAppsList(context, s, appsState, peers, isDesktop),
          ),
          if (selectedSegment == 0 && galleryState.selectedIds.isNotEmpty)
            _buildPhotoActionBar(context, s, galleryState, peers)
          else if (selectedSegment == 1 &&
              appsState.selectedPackages.isNotEmpty)
            _buildAppActionBar(context, s, appsState, peers),
        ],
      ),
    );
  }

  Widget _buildPhotoSourceControls(
    BuildContext context,
    AppStrings s,
    GalleryState state,
    List<PeerDevice> peers,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state.remotePeer != null)
          TextButton(
            onPressed: () => context.read<GalleryCubit>().loadLocalGallery(),
            child: Text(s.localGallery),
          ),
        if (peers.isNotEmpty)
          PopupMenuButton<PeerDevice>(
            onSelected: (p) => context.read<GalleryCubit>().loadPeerGallery(p),
            itemBuilder: (_) => peers
                .map(
                  (p) => PopupMenuItem(
                    value: p,
                    child: Text('${s.peerGallery}: ${p.alias}'),
                  ),
                )
                .toList(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppTheme.surfaceOf(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(MovexIcons.devices, size: 15),
                  const SizedBox(width: 6),
                  Text(
                    state.remotePeer?.alias ?? s.peerGallery,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        IconButton(
          onPressed: () async {
            final uri = await FilePicker.pickDirectory();
            if (uri != null && uri.isScheme('file') && context.mounted) {
              await context
                  .read<GalleryCubit>()
                  .addCustomFolder(uri.toFilePath());
            }
          },
          tooltip: s.changeFolder,
          icon: Icon(MovexIcons.folderPlus, size: 19),
        ),
      ],
    );
  }

  Widget _buildAppSourceControls(
    BuildContext context,
    AppStrings s,
    AppsState state,
    List<PeerDevice> peers,
  ) {
    final androidPeers =
        peers.where((p) => p.apkSupported || p.isAndroid).toList();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state.isLocalAndroid && state.remotePeer != null)
          TextButton(
            onPressed: () => context.read<AppsCubit>().loadLocalApps(),
            child: Text(s.localGallery),
          ),
        if (androidPeers.isNotEmpty)
          PopupMenuButton<PeerDevice>(
            onSelected: (p) => context.read<AppsCubit>().loadPeerApps(p),
            itemBuilder: (_) => androidPeers
                .map(
                  (p) => PopupMenuItem(
                    value: p,
                    child: Text('${s.pullApps}: ${p.alias}'),
                  ),
                )
                .toList(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppTheme.surfaceOf(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(MovexIcons.android, size: 15),
                  const SizedBox(width: 6),
                  Text(
                    state.remotePeer?.alias ?? s.pullApps,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPhotoGrid(
    BuildContext context,
    AppStrings s,
    GalleryState state,
    bool isDesktop,
  ) {
    if (state.isLoading) {
      return GridView.builder(
        padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 20),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 170,
          crossAxisSpacing: 6,
          mainAxisSpacing: 6,
        ),
        itemCount: 12,
        itemBuilder: (_, _) =>
            const ShimmerPlaceholder(height: 150, borderRadius: 10),
      );
    }

    if (state.errorMessage != null) {
      return EmptyStateView(
        icon: MovexIcons.warning,
        title: s.galleryTitle,
        subtitle: state.errorMessage!,
        accentColor: AppTheme.roseDanger,
        actionLabel: s.retry,
        onAction: () {
          if (state.remotePeer != null) {
            context.read<GalleryCubit>().loadPeerGallery(state.remotePeer!);
          } else {
            context.read<GalleryCubit>().loadLocalGallery();
          }
        },
      );
    }

    if (state.items.isEmpty) {
      return EmptyStateView(
        icon: MovexIcons.photos,
        title: s.noPhotosTitle,
        subtitle: s.noPhotosSubtitle,
        actionLabel: s.refresh,
        onAction: () => context.read<GalleryCubit>().loadLocalGallery(),
      );
    }

    final accent = AppTheme.accentOf(context);
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(
        isDesktop ? 28 : 20,
        2,
        isDesktop ? 28 : 20,
        24,
      ),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 170,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 1,
      ),
      itemCount: state.items.length,
      itemBuilder: (context, index) {
        final item = state.items[index];
        final selected = state.selectedIds.contains(item.id);

        return GestureDetector(
          onTap: () => context.read<GalleryCubit>().toggleSelection(item.id),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (state.remotePeer != null)
                  Image.network(
                    '${state.remotePeer!.baseUrl}/api/v1/gallery/thumb/${Uri.encodeComponent(item.id)}',
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: AppTheme.surfaceOf(context),
                      child: Icon(MovexIcons.imageBroken, size: 22),
                    ),
                  )
                else
                  Image.file(
                    File(item.path),
                    fit: BoxFit.cover,
                    cacheWidth: 340,
                    errorBuilder: (_, _, _) => Container(
                      color: AppTheme.surfaceOf(context),
                      child: Icon(MovexIcons.imageBroken, size: 22),
                    ),
                  ),
                if (selected)
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: accent, width: 2.5),
                      borderRadius: BorderRadius.circular(10),
                      color: accent.withValues(alpha: 0.14),
                    ),
                  ),
                PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? accent
                          : Colors.black.withValues(alpha: 0.45),
                      border: Border.all(color: Colors.white, width: 1.4),
                    ),
                    child: selected
                        ? const Icon(
                            MovexIcons.check,
                            size: 12,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAppsList(
    BuildContext context,
    AppStrings s,
    AppsState state,
    List<PeerDevice> allPeers,
    bool isDesktop,
  ) {
    final androidPeers =
        allPeers.where((p) => p.apkSupported || p.isAndroid).toList();

    if (state.isLoading) {
      return ListView(
        padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 20),
        children: const [
          ShimmerPlaceholder(height: 64),
          SizedBox(height: 8),
          ShimmerPlaceholder(height: 64),
          SizedBox(height: 8),
          ShimmerPlaceholder(height: 64),
        ],
      );
    }

    if (state.errorMessage != null) {
      return EmptyStateView(
        icon: MovexIcons.warning,
        title: s.appsTitle,
        subtitle: state.errorMessage!,
        accentColor: AppTheme.roseDanger,
        actionLabel: s.retry,
        onAction: () {
          if (state.remotePeer != null) {
            context.read<AppsCubit>().loadPeerApps(state.remotePeer!);
          } else {
            context.read<AppsCubit>().loadLocalApps();
          }
        },
      );
    }

    if (!state.isLocalAndroid && state.remotePeer == null) {
      return EmptyStateView(
        icon: MovexIcons.android,
        title: s.appsTitle,
        subtitle: s.desktopAppsNote,
        actionLabel: androidPeers.isNotEmpty
            ? s.pullApps
            : (allPeers.isNotEmpty ? s.pushApkToAndroid : null),
        onAction: androidPeers.isNotEmpty
            ? () => context.read<AppsCubit>().loadPeerApps(androidPeers.first)
            : (allPeers.isNotEmpty
                ? () => _pushApkFile(context, allPeers)
                : null),
      );
    }

    final filtered = state.filteredApps;
    if (filtered.isEmpty) {
      return EmptyStateView(
        icon: MovexIcons.library,
        title: s.noAppsFound,
        subtitle: s.searchApps,
      );
    }

    final accent = AppTheme.accentOf(context);
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        isDesktop ? 28 : 20,
        4,
        isDesktop ? 28 : 20,
        24,
      ),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        thickness: 0.6,
        indent: 68,
        color: AppTheme.hairlineOf(context),
      ),
      itemBuilder: (context, index) {
        final app = filtered[index];
        final selected = state.selectedPackages.contains(app.packageName);
        final iconBytes = state.icons[app.packageName];
        if (iconBytes == null) {
          context.read<AppsCubit>().ensureIcon(app.packageName);
        }

        return InkWell(
          onTap: () =>
              context.read<AppsCubit>().toggleSelection(app.packageName),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Checkbox(
                  value: selected,
                  onChanged: (_) =>
                      context.read<AppsCubit>().toggleSelection(app.packageName),
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: iconBytes != null
                      ? Image.memory(
                          iconBytes,
                          width: 42,
                          height: 42,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          width: 42,
                          height: 42,
                          color: AppTheme.surfaceOf(context),
                          child: Icon(
                            MovexIcons.android,
                            size: 20,
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              app.appName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ),
                          const SizedBox(width: 8),
                          SquareTag(
                            label: app.isSplitApk
                                ? s.splitApkBadge
                                : s.singleApkBadge,
                            accentColor: app.isSplitApk ? accent : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          'v${app.versionName} · ${AppStrings.formatBytes(app.totalSizeBytes)} · ${app.packageName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPhotoActionBar(
    BuildContext context,
    AppStrings s,
    GalleryState state,
    List<PeerDevice> peers,
  ) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: MovexCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          highlighted: true,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  s.t(
                    'تم تحديد ${state.selectedIds.length} صورة',
                    '${state.selectedIds.length} selected',
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (state.remotePeer != null)
                FilledButton.icon(
                  onPressed: state.isBusyAction
                      ? null
                      : () async {
                          final count = await context
                              .read<GalleryCubit>()
                              .pullRemoteSelected();
                          if (context.mounted) {
                            await context.read<InboxCubit>().refresh();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    s.t(
                                      'تم سحب $count صورة بنجاح',
                                      'Pulled $count photo(s)',
                                    ),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                  icon: Icon(MovexIcons.download, size: 17),
                  label: Text(s.pullSelected),
                )
              else
                FilledButton.icon(
                  onPressed: state.isBusyAction || peers.isEmpty
                      ? null
                      : () => _pickPeerAndSendPhotos(context, peers, s),
                  icon: Icon(MovexIcons.send, size: 17),
                  label: Text(s.sendCompressed),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppActionBar(
    BuildContext context,
    AppStrings s,
    AppsState state,
    List<PeerDevice> peers,
  ) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: MovexCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          highlighted: true,
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              if (state.remotePeer != null)
                FilledButton.icon(
                  onPressed: state.isBusyAction
                      ? null
                      : () async {
                          final count = await context
                              .read<AppsCubit>()
                              .pullSelectedFromRemotePeer();
                          if (context.mounted) {
                            await context.read<InboxCubit>().refresh();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    s.t(
                                      'تم سحب $count تطبيق إلى الوارد',
                                      'Pulled $count app(s) to Inbox',
                                    ),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                  icon: Icon(MovexIcons.download, size: 17),
                  label: Text(
                    '${s.pullSelected} (${state.selectedPackages.length})',
                  ),
                )
              else ...[
                FilledButton.icon(
                  onPressed: state.isBusyAction || peers.isEmpty
                      ? null
                      : () => _pickPeerAndSendApps(context, peers, s),
                  icon: Icon(MovexIcons.send, size: 17),
                  label: Text(
                    '${s.sendSelectedApps} (${state.selectedPackages.length})',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: state.isBusyAction
                      ? null
                      : () async {
                          await context
                              .read<AppsCubit>()
                              .exportSelectedToPortal();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(s.exportToPortal)),
                            );
                          }
                        },
                  icon: Icon(MovexIcons.qr, size: 17),
                  label: Text(s.exportToPortal),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickPeerAndSendPhotos(
    BuildContext context,
    List<PeerDevice> peers,
    AppStrings s,
  ) async {
    final target = peers.length == 1
        ? peers.first
        : await showDialog<PeerDevice>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: Text(s.sendCompressed),
              children: peers
                  .map(
                    (p) => SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, p),
                      child: Text('${p.alias} (${p.ipAddress})'),
                    ),
                  )
                  .toList(),
            ),
          );
    if (target != null && context.mounted) {
      await context.read<GalleryCubit>().sendLocalSelectedToPeer(target);
    }
  }

  Future<void> _pickPeerAndSendApps(
    BuildContext context,
    List<PeerDevice> peers,
    AppStrings s,
  ) async {
    final target = peers.length == 1
        ? peers.first
        : await showDialog<PeerDevice>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: Text(s.sendSelectedApps),
              children: peers
                  .map(
                    (p) => SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, p),
                      child: Text('${p.alias} (${p.ipAddress})'),
                    ),
                  )
                  .toList(),
            ),
          );
    if (target != null && context.mounted) {
      await context.read<AppsCubit>().sendSelectedToPeer(target);
    }
  }

  Future<void> _pushApkFile(
    BuildContext context,
    List<PeerDevice> peers,
  ) async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['apk', 'apks', 'xapk'],
    );
    if (picked.isEmpty || !context.mounted) return;
    final files = picked
        .map((f) => f.path)
        .whereType<String>()
        .map(File.new)
        .toList();
    if (files.isEmpty || peers.isEmpty) return;
    await context.read<AppsCubit>().pushApkFilesToPeer(files, peers.first);
  }
}

class _SegmentSwitcher extends StatelessWidget {
  const _SegmentSwitcher({
    required this.selectedIndex,
    required this.labels,
    required this.onChanged,
  });

  final int selectedIndex;
  final List<String> labels;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < labels.length; i++)
            InkWell(
              onTap: () => onChanged(i),
              borderRadius: BorderRadius.circular(8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: AppTheme.easeOutExpo,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: selectedIndex == i
                      ? AppTheme.interactiveOf(context)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  labels[i],
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontSize: 13,
                        fontWeight: selectedIndex == i
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: selectedIndex == i
                            ? Theme.of(context).colorScheme.onSurface
                            : Theme.of(context).textTheme.bodyMedium?.color,
                      ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompressPresetStrip extends StatelessWidget {
  const _CompressPresetStrip({
    required this.selected,
    required this.strings,
    required this.onSelect,
  });

  final CompressMode selected;
  final AppStrings strings;
  final ValueChanged<CompressMode> onSelect;

  @override
  Widget build(BuildContext context) {
    final presets = [
      (CompressMode.original, strings.compressOriginal),
      (CompressMode.balanced, strings.compressBalanced),
      (CompressMode.compact, strings.compressCompact),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final item in presets) ...[
            _QuietToggleChip(
              label: item.$2,
              selected: selected == item.$1,
              onTap: () => onSelect(item.$1),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _QuietToggleChip extends StatelessWidget {
  const _QuietToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: AppTheme.easeOutExpo,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.interactiveOf(context)
              : AppTheme.surfaceOf(context),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected
                    ? Theme.of(context).colorScheme.onSurface
                    : Theme.of(context).textTheme.bodyMedium?.color,
              ),
        ),
      ),
    );
  }
}
