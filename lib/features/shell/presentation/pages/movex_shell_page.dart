import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movex/core/constants/app_constants.dart';
import 'package:movex/core/di/service_locator.dart';
import 'package:movex/core/l10n/app_strings.dart';
import 'package:movex/core/l10n/locale_cubit.dart';
import 'package:movex/core/network/movex_local_server.dart';
import 'package:movex/core/services/device_identity_service.dart';
import 'package:movex/core/services/update_checker_service.dart';
import 'package:movex/core/theme/app_theme.dart';
import 'package:movex/core/widgets/movex_logo.dart';
import 'package:movex/core/widgets/square_tag.dart';
import 'package:movex/core/widgets/update_available_dialog.dart';
import 'package:movex/features/app_manager/presentation/cubit/apps_cubit.dart';
import 'package:movex/features/discovery/presentation/cubit/discovery_cubit.dart';
import 'package:movex/features/discovery/presentation/pages/nearby_page.dart';
import 'package:movex/features/gallery/presentation/cubit/gallery_cubit.dart';
import 'package:movex/features/library/presentation/pages/library_page.dart';
import 'package:movex/features/smart_inbox/presentation/cubit/inbox_cubit.dart';
import 'package:movex/features/smart_inbox/presentation/pages/smart_inbox_page.dart';
import 'package:movex/features/transfer/domain/entities/transfer_task.dart';
import 'package:movex/features/transfer/presentation/cubit/transfer_cubit.dart';
import 'package:movex/features/trusted_devices/presentation/pages/settings_trusted_page.dart';
import 'package:movex/features/web_portal/presentation/pages/web_portal_page.dart';
import 'package:movex/core/theme/movex_icons.dart';

class MovexShellPage extends StatefulWidget {
  const MovexShellPage({super.key});

  @override
  State<MovexShellPage> createState() => _MovexShellPageState();
}

class _MovexShellPageState extends State<MovexShellPage> {
  int _selectedIndex = 0;
  int _librarySegment = 0;
  String? _shownPromptId;

  @override
  void initState() {
    super.initState();
    final transferCubit = context.read<TransferCubit>();
    final inboxCubit = context.read<InboxCubit>();
    transferCubit.bindServer(onFileReceived: (_) => inboxCubit.refresh());
    context.read<DiscoveryCubit>().init();
    context.read<InboxCubit>().refresh();
    context.read<AppsCubit>().loadLocalApps();
    context.read<GalleryCubit>().loadLocalGallery();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkForAppUpdate());
  }

  Future<void> _checkForAppUpdate() async {
    final release = await sl<UpdateCheckerService>().checkForUpdate();
    if (!mounted || release == null) return;
    final s = AppStrings(context.read<LocaleCubit>().state);
    await showUpdateAvailableDialog(context, release: release, strings: s);
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SettingsTrustedPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(context.watch<LocaleCubit>().state);
    final discovery = context.watch<DiscoveryCubit>().state;
    final transferState = context.watch<TransferCubit>().state;
    final identity = sl<DeviceIdentityService>();
    final activeTasks = transferState.activeTasks;

    final navItems = [
      (
        MovexIcons.send,
        MovexIcons.sendFill,
        s.navSend,
      ),
      (
        MovexIcons.qr,
        MovexIcons.qr,
        s.navPortal,
      ),
      (
        MovexIcons.library,
        MovexIcons.libraryFill,
        s.navLibrary,
      ),
      (
        MovexIcons.inbox,
        MovexIcons.inboxFill,
        s.navInbox,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 840;
        final pages = [
          NearbyPage(
            isDesktop: isWide,
            onOpenSettings: _openSettings,
            onOpenLibrarySegment: (segment) {
              setState(() {
                _librarySegment = segment;
                _selectedIndex = 2;
              });
            },
            onOpenPeerGallery: (peer) {
              context.read<GalleryCubit>().loadPeerGallery(peer);
              setState(() {
                _librarySegment = 0;
                _selectedIndex = 2;
              });
            },
            onOpenPeerApps: (peer) {
              context.read<AppsCubit>().loadPeerApps(peer);
              setState(() {
                _librarySegment = 1;
                _selectedIndex = 2;
              });
            },
          ),
          WebPortalPage(
            isDesktop: isWide,
            onOpenSettings: _openSettings,
          ),
          LibraryPage(
            isDesktop: isWide,
            selectedSegment: _librarySegment,
            onSegmentChanged: (seg) => setState(() => _librarySegment = seg),
            onOpenSettings: _openSettings,
          ),
          SmartInboxPage(
            isDesktop: isWide,
            onOpenSettings: _openSettings,
          ),
        ];

        return MultiBlocListener(
          listeners: [
            BlocListener<TransferCubit, TransferState>(
              listenWhen: (prev, curr) =>
                  prev.pendingPrompt?.request.transferId !=
                  curr.pendingPrompt?.request.transferId,
              listener: (context, state) {
                final prompt = state.pendingPrompt;
                if (prompt == null ||
                    _shownPromptId == prompt.request.transferId) {
                  return;
                }
                _shownPromptId = prompt.request.transferId;
                _showApprovalPrompt(context, prompt, s, isWide: isWide);
              },
            ),
            BlocListener<TransferCubit, TransferState>(
              listenWhen: (prev, curr) =>
                  prev.lastNotice?.id != curr.lastNotice?.id,
              listener: (context, state) {
                final notice = state.lastNotice;
                if (notice == null) return;
                final message = notice.isCancelled
                    ? '${s.transferCancelledNotice}: ${notice.fileName}'
                    : (notice.isError
                        ? s.t(
                            'تعذر نقل ${notice.fileName}',
                            'Transfer failed for ${notice.fileName}',
                          )
                        : (notice.isReceive
                            ? s.t(
                                'تم حفظ ${notice.fileName} في المعرض والوارد',
                                'Saved ${notice.fileName}',
                              )
                            : s.t(
                                'تم إرسال ${notice.fileName}',
                                'Sent ${notice.fileName}',
                              )));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(message),
                    backgroundColor: (notice.isCancelled || notice.isError)
                        ? AppTheme.roseDanger
                        : null,
                  ),
                );
              },
            ),
          ],
          child: Scaffold(
            body: isWide
                ? Row(
                    children: [
                      _DesktopSidebar(
                        selectedIndex: _selectedIndex,
                        navItems: navItems,
                        deviceAlias: identity.deviceAlias,
                        lanEndpoint: discovery.lanIp != null
                            ? '${discovery.lanIp}:${discovery.httpPort}'
                            : null,
                        isServerRunning: discovery.serverRunning,
                        strings: s,
                        onSelectIndex: (i) =>
                            setState(() => _selectedIndex = i),
                        onOpenSettings: _openSettings,
                      ),
                      Expanded(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1200),
                            child: IndexedStack(
                              index: _selectedIndex,
                              children: pages,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      Expanded(
                        child: IndexedStack(
                          index: _selectedIndex,
                          children: pages,
                        ),
                      ),
                      if (activeTasks.isNotEmpty)
                        _CompactTransferStrip(
                          task: activeTasks.first,
                          totalActive: activeTasks.length,
                          onTap: () => setState(() => _selectedIndex = 0),
                        ),
                      _MobileBottomBar(
                        selectedIndex: _selectedIndex,
                        navItems: navItems,
                        onSelect: (i) => setState(() => _selectedIndex = i),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Future<void> _showApprovalPrompt(
    BuildContext context,
    PendingApprovalPrompt prompt,
    AppStrings s, {
    required bool isWide,
  }) async {
    final req = prompt.request;
    final cubit = context.read<TransferCubit>();

    Widget buildContent(BuildContext ctx) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.elevatedOf(ctx),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  MovexIcons.download,
                  size: 21,
                  color: AppTheme.accentOf(ctx),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.incomingTransferTitle,
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    Text(
                      '${req.senderAlias} · ${req.senderPlatform.toUpperCase()}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.elevatedOf(ctx),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  req.fileName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(ctx).textTheme.bodyLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  AppStrings.formatBytes(req.fileSize),
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                if (req.senderFingerprint.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      req.senderFingerprint,
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(
                ctx,
                const IncomingTransferDecision(accepted: true),
              ),
              child: Text(s.accept),
            ),
          ),
          if (req.senderDeviceId != 'web-portal') ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(
                  ctx,
                  const IncomingTransferDecision(
                    accepted: true,
                    trustSender: true,
                  ),
                ),
                child: Text(s.acceptAndTrust),
              ),
            ),
          ],
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.pop(
                ctx,
                const IncomingTransferDecision(accepted: false),
              ),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.roseDanger,
              ),
              child: Text(s.decline),
            ),
          ),
        ],
      );
    }

    IncomingTransferDecision? decision;
    try {
      if (isWide) {
        decision = await showDialog<IncomingTransferDecision>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: buildContent(ctx),
              ),
            ),
          ),
        );
      } else {
        decision = await showModalBottomSheet<IncomingTransferDecision>(
          context: context,
          isDismissible: false,
          enableDrag: false,
          builder: (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: SingleChildScrollView(child: buildContent(ctx)),
            ),
          ),
        );
      }
    } finally {
      _shownPromptId = null;
    }

    if (decision != null && mounted) {
      cubit.respondToPrompt(
        transferId: req.transferId,
        accepted: decision.accepted,
        trustSender: decision.trustSender,
      );
    }
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.selectedIndex,
    required this.navItems,
    required this.deviceAlias,
    required this.lanEndpoint,
    required this.isServerRunning,
    required this.strings,
    required this.onSelectIndex,
    required this.onOpenSettings,
  });

  final int selectedIndex;
  final List<(IconData, IconData, String)> navItems;
  final String deviceAlias;
  final String? lanEndpoint;
  final bool isServerRunning;
  final AppStrings strings;
  final ValueChanged<int> onSelectIndex;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final sidebarBg = AppTheme.sidebarOf(context);
    final accent = AppTheme.accentOf(context);
    final activeBg = AppTheme.interactiveOf(context);
    final activeText = Theme.of(context).colorScheme.onSurface;
    final mutedText = Theme.of(context).textTheme.bodyMedium?.color;

    return Container(
      width: 228,
      color: sidebarBg,
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const MovexLogo(size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Movex',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const SquareTag(label: 'v${AppConstants.appVersion}'),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: ListView.separated(
              itemCount: navItems.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, index) {
                final active = selectedIndex == index;
                final item = navItems[index];
                return Material(
                  color: active ? activeBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: () => onSelectIndex(index),
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: AppTheme.easeOutExpo,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            active ? item.$2 : item.$1,
                            size: 19,
                            color: active ? activeText : mutedText,
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              item.$3,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyLarge
                                  ?.copyWith(
                                    fontSize: 14,
                                    fontWeight: active
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: active ? activeText : mutedText,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceOf(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isServerRunning ? accent : AppTheme.roseDanger,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        deviceAlias,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  ],
                ),
                if (lanEndpoint != null) ...[
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(
                        ClipboardData(text: 'http://$lanEndpoint'),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('${strings.copied}: $lanEndpoint'),
                        ),
                      );
                    },
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              lanEndpoint!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          Icon(
                            MovexIcons.copy,
                            size: 13,
                            color: mutedText,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: onOpenSettings,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      MovexIcons.settings,
                      size: 18,
                      color: mutedText,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        strings.settings,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileBottomBar extends StatelessWidget {
  const _MobileBottomBar({
    required this.selectedIndex,
    required this.navItems,
    required this.onSelect,
  });

  final int selectedIndex;
  final List<(IconData, IconData, String)> navItems;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barBg = isDark ? const Color(0xFF0D0D0D) : Colors.white;
    final activeColor = Theme.of(context).colorScheme.onSurface;
    final mutedColor = Theme.of(context).textTheme.bodySmall?.color;

    return Container(
      decoration: BoxDecoration(
        color: barBg,
        border: Border(
          top: BorderSide(
            color: AppTheme.hairlineOf(context),
            width: 0.6,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              for (var i = 0; i < navItems.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onSelect(i),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            selectedIndex == i
                                ? navItems[i].$2
                                : navItems[i].$1,
                            size: 21,
                            color: selectedIndex == i ? activeColor : mutedColor,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            navItems[i].$3,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: selectedIndex == i
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color:
                                  selectedIndex == i ? activeColor : mutedColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactTransferStrip extends StatelessWidget {
  const _CompactTransferStrip({
    required this.task,
    required this.totalActive,
    required this.onTap,
  });

  final TransferTask task;
  final int totalActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accentOf(context);
    final pct = (task.progress * 100).round();

    return Material(
      color: AppTheme.surfaceOf(context),
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: AppTheme.hairlineOf(context), width: 0.6),
            ),
          ),
          child: Row(
            children: [
              Icon(
                task.direction == TransferDirection.send
                    ? MovexIcons.arrowUp
                    : MovexIcons.arrowDown,
                size: 16,
                color: accent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  task.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontSize: 13,
                      ),
                ),
              ),
              const SizedBox(width: 10),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  '$pct%${totalActive > 1 ? ' (+${totalActive - 1})' : ''}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: accent,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
