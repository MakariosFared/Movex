import 'dart:convert';
import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;
import 'package:movex/features/app_manager/data/apk_manager_service.dart';
import 'package:movex/features/discovery/domain/entities/peer_device.dart';
import 'package:movex/features/gallery/data/gallery_scanner_service.dart';
import 'package:movex/features/gallery/data/image_compressor_service.dart';
import 'package:movex/features/gallery/domain/entities/compress_mode.dart';
import 'package:movex/features/gallery/domain/entities/media_item.dart';
import 'package:movex/features/smart_inbox/data/smart_inbox_router.dart';
import 'package:movex/features/transfer/presentation/cubit/transfer_cubit.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class GalleryState extends Equatable {
  const GalleryState({
    this.items = const [],
    this.selectedIds = const {},
    this.compressMode = CompressMode.balanced,
    this.remotePeer,
    this.isLoading = false,
    this.isBusyAction = false,
    this.errorMessage,
  });

  final List<MediaItem> items;
  final Set<String> selectedIds;
  final CompressMode compressMode;
  final PeerDevice? remotePeer;
  final bool isLoading;
  final bool isBusyAction;
  final String? errorMessage;

  GalleryState copyWith({
    List<MediaItem>? items,
    Set<String>? selectedIds,
    CompressMode? compressMode,
    PeerDevice? remotePeer,
    bool clearRemotePeer = false,
    bool? isLoading,
    bool? isBusyAction,
    String? errorMessage,
    bool clearError = false,
  }) {
    return GalleryState(
      items: items ?? this.items,
      selectedIds: selectedIds ?? this.selectedIds,
      compressMode: compressMode ?? this.compressMode,
      remotePeer: clearRemotePeer ? null : (remotePeer ?? this.remotePeer),
      isLoading: isLoading ?? this.isLoading,
      isBusyAction: isBusyAction ?? this.isBusyAction,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        items,
        selectedIds,
        compressMode,
        remotePeer,
        isLoading,
        isBusyAction,
        errorMessage,
      ];
}

class GalleryCubit extends Cubit<GalleryState> {
  GalleryCubit({
    required this._scanner,
    required this._compressor,
    required this._smartInbox,
    required this._transferCubit,
    this.apkManager,
  }) : super(const GalleryState());

  final GalleryScannerService _scanner;
  final ImageCompressorService _compressor;
  final SmartInboxRouter _smartInbox;
  final TransferCubit _transferCubit;
  final ApkManagerService? apkManager;

  Future<void> loadLocalGallery() async {
    emit(state.copyWith(isLoading: true, clearRemotePeer: true, clearError: true));
    try {
      final items = await _scanner.scanPhotos();
      if (isClosed) return;
      emit(state.copyWith(items: items, isLoading: false, selectedIds: const {}));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isLoading: false, errorMessage: e.toString()));
    }
  }

  Future<void> loadPeerGallery(PeerDevice peer) async {
    emit(state.copyWith(isLoading: true, remotePeer: peer, clearError: true));
    try {
      final uri = Uri.parse('${peer.baseUrl}/api/v1/gallery');
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) {
        throw HttpException('Failed to load peer gallery (${res.statusCode})');
      }
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final list = (data['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MediaItem.fromRemoteJson)
          .toList();
      if (isClosed) return;
      emit(state.copyWith(items: list, isLoading: false, selectedIds: const {}));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isLoading: false, errorMessage: e.toString()));
    }
  }

  Future<void> addCustomFolder(String folderPath) async {
    await _scanner.addCustomFolder(folderPath);
    await loadLocalGallery();
  }

  void setCompressMode(CompressMode mode) {
    emit(state.copyWith(compressMode: mode));
  }

  void toggleSelection(String id) {
    final next = Set<String>.from(state.selectedIds);
    if (!next.add(id)) {
      next.remove(id);
    }
    emit(state.copyWith(selectedIds: next));
  }

  Future<void> sendLocalSelectedToPeer(PeerDevice peer) async {
    if (state.selectedIds.isEmpty) return;
    emit(state.copyWith(isBusyAction: true, clearError: true));
    try {
      final tempDir = await getTemporaryDirectory();
      final outDir = Directory(p.join(tempDir.path, 'movex_compressed'));
      if (!await outDir.exists()) await outDir.create(recursive: true);

      final files = <File>[];
      for (final id in state.selectedIds) {
        final item = state.items.where((m) => m.id == id).firstOrNull;
        if (item == null || item.path.isEmpty) continue;
        final src = File(item.path);
        if (state.compressMode == CompressMode.original) {
          files.add(src);
        } else {
          final compressed = await _compressor.compressFile(src, state.compressMode);
          final outName = '${p.basenameWithoutExtension(item.name)}.jpg';
          final outFile = File(p.join(outDir.path, outName));
          await outFile.writeAsBytes(compressed, flush: true);
          files.add(outFile);
        }
      }
      await _transferCubit.sendFiles(files, peer);
      if (isClosed) return;
      emit(state.copyWith(isBusyAction: false, selectedIds: const {}));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isBusyAction: false, errorMessage: e.toString()));
    }
  }

  Future<int> pullRemoteSelected() async {
    final peer = state.remotePeer;
    if (peer == null || state.selectedIds.isEmpty) return 0;
    emit(state.copyWith(isBusyAction: true, clearError: true));
    var count = 0;
    try {
      final baseDir = await _smartInbox.getBaseDirectory();
      for (final id in state.selectedIds) {
        final item = state.items.where((m) => m.id == id).firstOrNull;
        if (item == null) continue;
        final uri = Uri.parse(
          '${peer.baseUrl}/api/v1/gallery/download/${Uri.encodeComponent(id)}?mode=${state.compressMode.apiValue}',
        );
        final res = await http.get(uri);
        if (res.statusCode != 200) continue;
        final fileName = state.compressMode == CompressMode.original
            ? item.name
            : '${p.basenameWithoutExtension(item.name)}.jpg';
        final target = await _smartInbox.resolveTargetFile(
          baseDir: baseDir,
          fileName: fileName,
          autoSort: _smartInbox.autoSort,
        );
        await target.writeAsBytes(res.bodyBytes, flush: true);
        if (Platform.isAndroid && apkManager != null) {
          await apkManager!.exportToPublicStorage(
            sourcePath: target.path,
            fileName: p.basename(target.path),
            mimeType: state.compressMode == CompressMode.original
                ? item.mimeType
                : 'image/jpeg',
            category: 'pictures',
          );
        }
        count++;
      }
      if (isClosed) return count;
      emit(state.copyWith(isBusyAction: false, selectedIds: const {}));
      return count;
    } catch (e) {
      if (isClosed) return count;
      emit(state.copyWith(isBusyAction: false, errorMessage: e.toString()));
      return count;
    }
  }
}
