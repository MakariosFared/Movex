import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movex/core/constants/app_constants.dart';
import 'package:movex/core/di/service_locator.dart';
import 'package:movex/core/l10n/app_strings.dart';
import 'package:movex/core/l10n/locale_cubit.dart';
import 'package:movex/core/services/device_identity_service.dart';
import 'package:movex/core/theme/app_theme.dart';
import 'package:movex/core/widgets/empty_state_view.dart';
import 'package:movex/core/widgets/hero_heading.dart';
import 'package:movex/core/widgets/movex_card.dart';
import 'package:movex/core/widgets/pressable_scale.dart';
import 'package:movex/core/widgets/shimmer_placeholder.dart';
import 'package:movex/core/widgets/square_tag.dart';
import 'package:movex/features/discovery/domain/entities/peer_device.dart';
import 'package:movex/features/discovery/presentation/cubit/discovery_cubit.dart';
import 'package:movex/features/transfer/domain/entities/transfer_task.dart';
import 'package:movex/features/transfer/presentation/cubit/transfer_cubit.dart';
import 'package:movex/features/trusted_devices/presentation/cubit/trusted_devices_cubit.dart';
import 'package:movex/features/web_portal/presentation/cubit/web_portal_cubit.dart';
import 'package:movex/core/theme/movex_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

class NearbyPage extends StatelessWidget {
  const NearbyPage({
    super.key,
    required this.isDesktop,
    required this.onOpenSettings,
    required this.onOpenLibrarySegment,
    required this.onOpenPeerGallery,
    required this.onOpenPeerApps,
  });

  final bool isDesktop;
  final VoidCallback onOpenSettings;
  final ValueChanged<int> onOpenLibrarySegment;
  final void Function(PeerDevice peer) onOpenPeerGallery;
  final void Function(PeerDevice peer) onOpenPeerApps;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(context.watch<LocaleCubit>().state);
    final discovery = context.watch<DiscoveryCubit>().state;
    final transferState = context.watch<TransferCubit>().state;
    final trustedState = context.watch<TrustedDevicesCubit>().state;
    final identity = sl<DeviceIdentityService>();
    final endpoint = discovery.lanIp != null
        ? '${discovery.lanIp}:${discovery.httpPort}'
        : null;

    if (isDesktop) {
      return _buildDesktopLayout(
        context,
        s,
        discovery,
        transferState,
        trustedState,
        identity,
        endpoint,
      );
    }

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => context.read<DiscoveryCubit>().refresh(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            HeroHeading(
              title: s.navSend,
              trailing: IconButton(
                onPressed: onOpenSettings,
                tooltip: s.settings,
                icon: Icon(MovexIcons.settings, size: 22),
              ),
            ),
            const SizedBox(height: 6),
            _InlineDeviceStatusLine(
              alias: identity.deviceAlias,
              endpoint: endpoint,
              isOnline: discovery.serverRunning,
              copiedLabel: s.copied,
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: _QuickActionTile(
                    icon: MovexIcons.uploadFile,
                    label: s.pickFiles,
                    onTap: () => _handleQuickSendFiles(
                      context,
                      discovery.peers,
                      s,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickActionTile(
                    icon: MovexIcons.photos,
                    label: s.pickPhotos,
                    onTap: () => _handleQuickSendFiles(
                      context,
                      discovery.peers,
                      s,
                      fileType: FileType.media,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickActionTile(
                    icon: MovexIcons.library,
                    label: s.pickApps,
                    onTap: () => onOpenLibrarySegment(1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            _buildPeersSection(context, s, discovery, trustedState),
            if (transferState.tasks.isNotEmpty) ...[
              const SizedBox(height: 28),
              _buildActivitySection(context, s, transferState),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(
    BuildContext context,
    AppStrings s,
    DiscoveryState discovery,
    TransferState transferState,
    TrustedDevicesState trustedState,
    DeviceIdentityService identity,
    String? endpoint,
  ) {
    final portalUrl =
        discovery.portalUrl ?? 'http://127.0.0.1:${discovery.httpPort}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Left Column (60%): Editorial title + Big Send Drop Canvas + Nearby Devices
          Expanded(
            flex: 6,
            child: ListView(
              children: [
                HeroHeading(title: s.navSend),
                const SizedBox(height: 6),
                _InlineDeviceStatusLine(
                  alias: identity.deviceAlias,
                  endpoint: endpoint,
                  isOnline: discovery.serverRunning,
                  copiedLabel: s.copied,
                ),
                const SizedBox(height: 20),
                MovexCard(
                  padding: const EdgeInsets.all(24),
                  borderRadius: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: AppTheme.elevatedOf(context),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              MovexIcons.send,
                              size: 22,
                              color: AppTheme.accentOf(context),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.chooseFilesCta,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  s.radarSubtitle,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            onPressed: () => _handleQuickSendFiles(
                              context,
                              discovery.peers,
                              s,
                            ),
                            icon: Icon(MovexIcons.uploadFile, size: 17),
                            label: Text(s.pickFiles),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _handleQuickSendFiles(
                              context,
                              discovery.peers,
                              s,
                              fileType: FileType.media,
                            ),
                            icon: Icon(MovexIcons.photos, size: 17),
                            label: Text(s.pickPhotos),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => onOpenLibrarySegment(1),
                            icon: Icon(MovexIcons.library, size: 17),
                            label: Text(s.pickApps),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                _buildPeersSection(context, s, discovery, trustedState),
              ],
            ),
          ),
          const SizedBox(width: 24),
          // Right Column (40%): Soft Recessed Inspector (Quick QR + Live Activity)
          Expanded(
            flex: 4,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.sidebarOf(context),
                borderRadius: BorderRadius.circular(20),
              ),
              child: ListView(
                children: [
                  Text(
                    s.scanToConnect,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceOf(context),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: QrImageView(
                            data: portalUrl,
                            size: 82,
                            backgroundColor: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.navPortal,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                              const SizedBox(height: 4),
                              InkWell(
                                onTap: () {
                                  Clipboard.setData(
                                    ClipboardData(text: portalUrl),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('${s.copied}: $portalUrl'),
                                    ),
                                  );
                                },
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    portalUrl,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (transferState.tasks.isEmpty)
                    EmptyStateView(
                      icon: MovexIcons.arrowsSwap,
                      title: s.activeTransfers,
                      subtitle: s.noInboxSubtitle,
                    )
                  else
                    _buildActivitySection(context, s, transferState),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeersSection(
    BuildContext context,
    AppStrings s,
    DiscoveryState discovery,
    TrustedDevicesState trustedState,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                s.radarTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton(
              onPressed: () => _showManualIpDialog(context, s),
              child: Text(s.addManualPeer),
            ),
            IconButton(
              onPressed: () => context.read<DiscoveryCubit>().refresh(),
              tooltip: s.refresh,
              icon: Icon(MovexIcons.refresh, size: 18),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (discovery.isLoading) ...[
          const ShimmerPlaceholder(height: 68),
          const SizedBox(height: 8),
          const ShimmerPlaceholder(height: 68),
        ] else if (discovery.errorMessage != null)
          EmptyStateView(
            icon: MovexIcons.wifiOff,
            title: s.offlineServer,
            subtitle: discovery.errorMessage!,
            actionLabel: s.retry,
            accentColor: AppTheme.roseDanger,
            onAction: () => context.read<DiscoveryCubit>().init(),
          )
        else if (discovery.peers.isEmpty)
          EmptyStateView(
            icon: MovexIcons.radar,
            title: s.noPeersTitle,
            subtitle: s.noPeersSubtitle,
            actionLabel: s.refresh,
            onAction: () => context.read<DiscoveryCubit>().refresh(),
          )
        else
          Column(
            children: [
              for (var i = 0; i < discovery.peers.length; i++) ...[
                _PeerRow(
                  peer: discovery.peers[i],
                  isTrusted: trustedState.isTrusted(discovery.peers[i].deviceId),
                  strings: s,
                  onSendFiles: () =>
                      _pickAndSendFiles(context, discovery.peers[i]),
                  onPullGallery: () => onOpenPeerGallery(discovery.peers[i]),
                  onPullApps: () => onOpenPeerApps(discovery.peers[i]),
                  onToggleTrust: () => context
                      .read<TrustedDevicesCubit>()
                      .toggleTrustForPeer(discovery.peers[i]),
                ),
                if (i < discovery.peers.length - 1)
                  Divider(
                    height: 1,
                    thickness: 0.6,
                    indent: 64,
                    color: AppTheme.hairlineOf(context),
                  ),
              ],
            ],
          ),
      ],
    );
  }

  Widget _buildActivitySection(
    BuildContext context,
    AppStrings s,
    TransferState transferState,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                s.activeTransfers,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton(
              onPressed: () => context.read<TransferCubit>().clearFinished(),
              child: Text(s.clearFinished),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < transferState.tasks.length; i++) ...[
          _TransferRow(task: transferState.tasks[i], strings: s),
          if (i < transferState.tasks.length - 1)
            Divider(
              height: 1,
              thickness: 0.6,
              indent: 46,
              color: AppTheme.hairlineOf(context),
            ),
        ],
      ],
    );
  }

  Future<void> _handleQuickSendFiles(
    BuildContext context,
    List<PeerDevice> peers,
    AppStrings s, {
    FileType fileType = FileType.any,
  }) async {
    final result = await FilePicker.pickFiles(type: fileType);
    if (result.isEmpty || !context.mounted) return;
    final files = result
        .map((f) => f.path)
        .whereType<String>()
        .map(File.new)
        .toList();
    if (files.isEmpty) return;

    if (peers.isEmpty) {
      await context.read<WebPortalCubit>().shareFiles(files);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.t(
                'تمت مشاركة الملفات على بوابة الويب لعدم وجود أجهزة قريبة',
                'No peers nearby. Shared files to Web Portal instead.',
              ),
            ),
          ),
        );
      }
      return;
    }

    final target = peers.length == 1
        ? peers.first
        : await showModalBottomSheet<PeerDevice>(
            context: context,
            builder: (ctx) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.chooseTargetDevice,
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    for (final p in peers)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(MovexIcons.devices),
                        title: Text(p.alias),
                        subtitle: Text('${p.platform.toUpperCase()} · ${p.ipAddress}'),
                        onTap: () => Navigator.pop(ctx, p),
                      ),
                  ],
                ),
              ),
            ),
          );
    if (target != null && context.mounted) {
      await context.read<TransferCubit>().sendFiles(files, target);
    }
  }

  Future<void> _pickAndSendFiles(BuildContext context, PeerDevice peer) async {
    final result = await FilePicker.pickFiles();
    if (result.isEmpty || !context.mounted) return;
    final files = result
        .map((f) => f.path)
        .whereType<String>()
        .map(File.new)
        .toList();
    if (files.isEmpty) return;
    await context.read<TransferCubit>().sendFiles(files, peer);
  }

  Future<void> _showManualIpDialog(BuildContext context, AppStrings s) async {
    final ipCtrl = TextEditingController();
    final portCtrl = TextEditingController(
      text: AppConstants.defaultHttpPort.toString(),
    );
    String? err;
    var connecting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              title: Text(s.manualIpTitle),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: ipCtrl,
                      decoration: InputDecoration(
                        labelText: s.ipAddress,
                        hintText: '192.168.1.25',
                      ),
                      textDirection: TextDirection.ltr,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: portCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: s.portLabel),
                      textDirection: TextDirection.ltr,
                    ),
                    if (err != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        err!,
                        style: const TextStyle(color: AppTheme.roseDanger),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: connecting ? null : () => Navigator.pop(dialogCtx),
                  child: Text(s.cancel),
                ),
                FilledButton(
                  onPressed: connecting
                      ? null
                      : () async {
                          final ip = ipCtrl.text.trim();
                          final port = int.tryParse(portCtrl.text.trim()) ??
                              AppConstants.defaultHttpPort;
                          if (ip.isEmpty) return;
                          setState(() {
                            connecting = true;
                            err = null;
                          });
                          try {
                            await context
                                .read<DiscoveryCubit>()
                                .connectManual(ip, port);
                            if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                          } catch (e) {
                            setState(() {
                              connecting = false;
                              err = e.toString();
                            });
                          }
                        },
                  child: connecting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(s.connect),
                ),
              ],
            );
          },
        );
      },
    );

    ipCtrl.dispose();
    portCtrl.dispose();
  }
}

class _InlineDeviceStatusLine extends StatelessWidget {
  const _InlineDeviceStatusLine({
    required this.alias,
    required this.endpoint,
    required this.isOnline,
    required this.copiedLabel,
  });

  final String alias;
  final String? endpoint;
  final bool isOnline;
  final String copiedLabel;

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accentOf(context);
    final dotColor = isOnline ? accent : AppTheme.roseDanger;
    final text = endpoint != null ? '$alias · $endpoint' : alias;

    return InkWell(
      onTap: endpoint == null
          ? null
          : () {
              Clipboard.setData(ClipboardData(text: 'http://$endpoint'));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('$copiedLabel: $endpoint')),
              );
            },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: MovexCard(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
        borderRadius: 14,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeerRow extends StatelessWidget {
  const _PeerRow({
    required this.peer,
    required this.isTrusted,
    required this.strings,
    required this.onSendFiles,
    required this.onPullGallery,
    required this.onPullApps,
    required this.onToggleTrust,
  });

  final PeerDevice peer;
  final bool isTrusted;
  final AppStrings strings;
  final VoidCallback onSendFiles;
  final VoidCallback onPullGallery;
  final VoidCallback onPullApps;
  final VoidCallback onToggleTrust;

  IconData _platformIcon() {
    switch (peer.platform.toLowerCase()) {
      case 'android':
        return MovexIcons.phone;
      case 'ios':
        return MovexIcons.phone;
      case 'windows':
      case 'macos':
      case 'linux':
        return MovexIcons.laptop;
      default:
        return MovexIcons.devices;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accentOf(context);

    return PressableScale(
      onTap: onSendFiles,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppTheme.surfaceOf(context),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(_platformIcon(), size: 21),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          peer.alias,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      if (isTrusted) ...[
                        const SizedBox(width: 6),
                        Icon(
                          MovexIcons.verifiedFill,
                          size: 15,
                          color: accent,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      '${peer.platform.toUpperCase()} · ${peer.ipAddress}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(MovexIcons.more, size: 20),
              onSelected: (action) {
                switch (action) {
                  case 'send':
                    onSendFiles();
                  case 'gallery':
                    onPullGallery();
                  case 'apps':
                    onPullApps();
                  case 'trust':
                    onToggleTrust();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'send',
                  child: Text(strings.sendFiles),
                ),
                PopupMenuItem(
                  value: 'gallery',
                  child: Text(strings.pullGallery),
                ),
                if (peer.apkSupported || peer.isAndroid)
                  PopupMenuItem(
                    value: 'apps',
                    child: Text(strings.pullApps),
                  ),
                PopupMenuItem(
                  value: 'trust',
                  child: Text(
                    isTrusted ? strings.untrustDevice : strings.markTrusted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TransferRow extends StatelessWidget {
  const _TransferRow({
    required this.task,
    required this.strings,
  });

  final TransferTask task;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accentOf(context);
    final color = switch (task.status) {
      TransferStatus.completed => accent,
      TransferStatus.paused => AppTheme.amberWarning,
      TransferStatus.failed || TransferStatus.cancelled => AppTheme.roseDanger,
      _ => accent,
    };

    final pct = (task.progress * 100).round();
    final isSender = task.direction == TransferDirection.send;

    final statusBadgeLabel = switch (task.status) {
      TransferStatus.completed => strings.statusCompleted,
      TransferStatus.paused => strings.statusPaused,
      TransferStatus.cancelled => strings.statusCancelled,
      TransferStatus.failed => strings.statusFailed,
      _ => task.speedBytesPerSec > 0
          ? AppStrings.formatSpeed(task.speedBytesPerSec)
          : '$pct%',
    };
    final statusIcon = switch (task.status) {
      TransferStatus.completed => MovexIcons.check,
      TransferStatus.paused => MovexIcons.pause,
      TransferStatus.cancelled || TransferStatus.failed => MovexIcons.close,
      _ => isSender ? MovexIcons.arrowUp : MovexIcons.arrowDown,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  statusIcon,
                  color: color,
                  size: 17,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    Text(
                      '${task.peerAlias} · ${AppStrings.formatBytes(task.bytesTransferred)} / ${AppStrings.formatBytes(task.fileSize)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SquareTag(
                label: statusBadgeLabel,
                accentColor: color,
              ),
              if (isSender && task.status == TransferStatus.transferring)
                IconButton(
                  onPressed: () => context
                      .read<TransferCubit>()
                      .pauseTransfer(task.transferId),
                  tooltip: strings.pause,
                  icon: Icon(MovexIcons.pause, size: 18),
                ),
              if (isSender &&
                  (task.status == TransferStatus.paused ||
                      task.status == TransferStatus.failed))
                IconButton(
                  onPressed: () => context
                      .read<TransferCubit>()
                      .resumeTransfer(task.transferId),
                  tooltip: strings.resume,
                  icon: Icon(MovexIcons.play, size: 18),
                ),
              if (isSender && !task.isFinished)
                IconButton(
                  onPressed: () => context
                      .read<TransferCubit>()
                      .cancelTransfer(task.transferId),
                  tooltip: strings.cancel,
                  icon: Icon(MovexIcons.close, size: 18),
                ),
            ],
          ),
          if (task.status == TransferStatus.transferring ||
              task.status == TransferStatus.paused) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: task.progress,
                minHeight: 3,
                color: color,
                backgroundColor: AppTheme.interactiveOf(context),
              ),
            ),
          ],
          if (task.errorMessage != null) ...[
            const SizedBox(height: 6),
            Text(
              task.errorMessage!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppTheme.roseDanger),
            ),
          ],
        ],
      ),
    );
  }
}
