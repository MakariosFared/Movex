import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;
import 'package:movex/features/app_manager/data/apk_manager_service.dart';
import 'package:movex/features/app_manager/data/apk_packer_service.dart';
import 'package:movex/features/app_manager/domain/entities/installed_app.dart';
import 'package:movex/features/discovery/domain/entities/peer_device.dart';
import 'package:movex/features/smart_inbox/data/smart_inbox_router.dart';
import 'package:movex/features/transfer/presentation/cubit/transfer_cubit.dart';
import 'package:movex/features/web_portal/data/portal_share_registry.dart';
import 'package:path/path.dart' as p;

class AppsState extends Equatable {
  const AppsState({
    this.apps = const [],
    this.selectedPackages = const {},
    this.icons = const {},
    this.searchQuery = '',
    this.includeSystem = false,
    this.isLoading = false,
    this.isBusyAction = false,
    this.isLocalAndroid = false,
    this.remotePeer,
    this.errorMessage,
  });

  final List<InstalledApp> apps;
  final Set<String> selectedPackages;
  final Map<String, Uint8List> icons;
  final String searchQuery;
  final bool includeSystem;
  final bool isLoading;
  final bool isBusyAction;
  final bool isLocalAndroid;
  final PeerDevice? remotePeer;
  final String? errorMessage;

  List<InstalledApp> get filteredApps {
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return apps;
    return apps
        .where(
          (a) =>
              a.appName.toLowerCase().contains(q) ||
              a.packageName.toLowerCase().contains(q),
        )
        .toList();
  }

  AppsState copyWith({
    List<InstalledApp>? apps,
    Set<String>? selectedPackages,
    Map<String, Uint8List>? icons,
    String? searchQuery,
    bool? includeSystem,
    bool? isLoading,
    bool? isBusyAction,
    bool? isLocalAndroid,
    PeerDevice? remotePeer,
    bool clearRemotePeer = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AppsState(
      apps: apps ?? this.apps,
      selectedPackages: selectedPackages ?? this.selectedPackages,
      icons: icons ?? this.icons,
      searchQuery: searchQuery ?? this.searchQuery,
      includeSystem: includeSystem ?? this.includeSystem,
      isLoading: isLoading ?? this.isLoading,
      isBusyAction: isBusyAction ?? this.isBusyAction,
      isLocalAndroid: isLocalAndroid ?? this.isLocalAndroid,
      remotePeer: clearRemotePeer ? null : (remotePeer ?? this.remotePeer),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        apps,
        selectedPackages,
        icons,
        searchQuery,
        includeSystem,
        isLoading,
        isBusyAction,
        isLocalAndroid,
        remotePeer,
        errorMessage,
      ];
}

class AppsCubit extends Cubit<AppsState> {
  AppsCubit({
    required ApkManagerService apkManager,
    required this._apkPacker,
    required this._portalShares,
    required this._smartInbox,
    required this._transferCubit,
  })  : _apkManager = apkManager,
        super(AppsState(isLocalAndroid: apkManager.isSupportedPlatform));

  final ApkManagerService _apkManager;
  final ApkPackerService _apkPacker;
  final PortalShareRegistry _portalShares;
  final SmartInboxRouter _smartInbox;
  final TransferCubit _transferCubit;

  Future<void> loadLocalApps({bool? includeSystem}) async {
    final sys = includeSystem ?? state.includeSystem;
    if (!_apkManager.isSupportedPlatform) {
      emit(
        state.copyWith(
          isLocalAndroid: false,
          includeSystem: sys,
          clearRemotePeer: true,
          isLoading: false,
          apps: const [],
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        isLoading: true,
        includeSystem: sys,
        clearRemotePeer: true,
        clearError: true,
      ),
    );

    try {
      final apps = await _apkManager.listInstalledApps(includeSystem: sys);
      if (isClosed) return;
      emit(state.copyWith(apps: apps, isLoading: false, selectedPackages: const {}));
      _prefetchLocalIcons(apps.take(30));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isLoading: false, errorMessage: e.toString()));
    }
  }

  Future<void> loadPeerApps(PeerDevice peer, {bool? includeSystem}) async {
    final sys = includeSystem ?? state.includeSystem;
    emit(
      state.copyWith(
        isLoading: true,
        includeSystem: sys,
        remotePeer: peer,
        clearError: true,
      ),
    );

    try {
      final uri = Uri.parse('${peer.baseUrl}/api/v1/apps?system=$sys');
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) {
        throw HttpException('Failed to fetch peer apps (${res.statusCode})');
      }
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final list = (data['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(InstalledApp.fromRemoteJson)
          .toList();
      if (isClosed) return;
      emit(state.copyWith(apps: list, isLoading: false, selectedPackages: const {}));
      _prefetchRemoteIcons(peer, list.take(30));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isLoading: false, errorMessage: e.toString()));
    }
  }

  void setSearchQuery(String query) {
    emit(state.copyWith(searchQuery: query));
  }

  void toggleSelection(String packageName) {
    final next = Set<String>.from(state.selectedPackages);
    if (!next.add(packageName)) {
      next.remove(packageName);
    }
    emit(state.copyWith(selectedPackages: next));
  }

  Future<void> sendSelectedToPeer(PeerDevice peer) async {
    if (state.selectedPackages.isEmpty) return;
    emit(state.copyWith(isBusyAction: true, clearError: true));
    try {
      final files = <File>[];
      for (final pkg in state.selectedPackages) {
        final app = state.apps.where((a) => a.packageName == pkg).firstOrNull;
        if (app == null) continue;
        files.add(await _apkPacker.packApp(app));
      }
      await _transferCubit.sendFiles(files, peer);
      if (isClosed) return;
      emit(state.copyWith(isBusyAction: false, selectedPackages: const {}));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isBusyAction: false, errorMessage: e.toString()));
    }
  }

  Future<void> exportSelectedToPortal() async {
    if (state.selectedPackages.isEmpty) return;
    emit(state.copyWith(isBusyAction: true, clearError: true));
    try {
      final files = <File>[];
      for (final pkg in state.selectedPackages) {
        final app = state.apps.where((a) => a.packageName == pkg).firstOrNull;
        if (app == null) continue;
        files.add(await _apkPacker.packApp(app));
      }
      await _portalShares.addFiles(files);
      if (isClosed) return;
      emit(state.copyWith(isBusyAction: false, selectedPackages: const {}));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isBusyAction: false, errorMessage: e.toString()));
    }
  }

  Future<int> pullSelectedFromRemotePeer() async {
    final peer = state.remotePeer;
    if (peer == null || state.selectedPackages.isEmpty) return 0;
    emit(state.copyWith(isBusyAction: true, clearError: true));
    var count = 0;
    try {
      final baseDir = await _smartInbox.getBaseDirectory();
      for (final pkg in state.selectedPackages) {
        final app = state.apps.where((a) => a.packageName == pkg).firstOrNull;
        if (app == null) continue;
        final uri = Uri.parse(
          '${peer.baseUrl}/api/v1/apps/download/${Uri.encodeComponent(pkg)}',
        );
        final res = await http.get(uri);
        if (res.statusCode != 200) continue;
        final target = await _smartInbox.resolveTargetFile(
          baseDir: baseDir,
          fileName: app.exportFileName,
          autoSort: _smartInbox.autoSort,
        );
        await target.writeAsBytes(res.bodyBytes, flush: true);
        count++;
      }
      if (isClosed) return count;
      emit(state.copyWith(isBusyAction: false, selectedPackages: const {}));
      return count;
    } catch (e) {
      if (isClosed) return count;
      emit(state.copyWith(isBusyAction: false, errorMessage: e.toString()));
      return count;
    }
  }

  Future<void> ensureIcon(String packageName) async {
    if (state.icons.containsKey(packageName)) return;
    Uint8List? bytes;
    if (state.remotePeer != null) {
      try {
        final uri = Uri.parse(
          '${state.remotePeer!.baseUrl}/api/v1/apps/icon/${Uri.encodeComponent(packageName)}',
        );
        final res = await http.get(uri).timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) bytes = res.bodyBytes;
      } catch (_) {}
    } else if (_apkManager.isSupportedPlatform) {
      bytes = await _apkManager.getAppIcon(packageName);
    }
    if (bytes != null && bytes.isNotEmpty && !isClosed) {
      final updated = Map<String, Uint8List>.from(state.icons);
      updated[packageName] = bytes;
      emit(state.copyWith(icons: updated));
    }
  }

  void _prefetchLocalIcons(Iterable<InstalledApp> list) {
    for (final app in list) {
      ensureIcon(app.packageName);
    }
  }

  void _prefetchRemoteIcons(PeerDevice peer, Iterable<InstalledApp> list) {
    for (final app in list) {
      ensureIcon(app.packageName);
    }
  }

  Future<void> pushApkFilesToPeer(List<File> files, PeerDevice peer) async {
    final valid = files
        .where(
          (f) => const {'.apk', '.apks', '.xapk'}
              .contains(p.extension(f.path).toLowerCase()),
        )
        .toList();
    if (valid.isNotEmpty) {
      await _transferCubit.sendFiles(valid, peer);
    }
  }
}
