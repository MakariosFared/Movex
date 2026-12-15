import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:movex/core/constants/app_constants.dart';
import 'package:movex/core/network/movex_local_server.dart';
import 'package:movex/features/discovery/domain/entities/peer_device.dart';
import 'package:movex/features/transfer/data/lan_http_transport.dart';
import 'package:movex/features/transfer/domain/entities/transfer_task.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

class PendingApprovalPrompt extends Equatable {
  const PendingApprovalPrompt({
    required this.request,
  });

  final IncomingTransferRequest request;

  @override
  List<Object?> get props => [request.transferId];
}

class TransferNotice extends Equatable {
  const TransferNotice({
    required this.id,
    required this.fileName,
    required this.isError,
    required this.isReceive,
    this.isCancelled = false,
    this.errorDetail,
  });

  final String id;
  final String fileName;
  final bool isError;
  final bool isReceive;
  final bool isCancelled;
  final String? errorDetail;

  @override
  List<Object?> get props => [
        id,
        fileName,
        isError,
        isReceive,
        isCancelled,
        errorDetail,
      ];
}

class TransferState extends Equatable {
  const TransferState({
    this.tasks = const [],
    this.pendingQueue = const [],
    this.lastNotice,
  });

  final List<TransferTask> tasks;
  final List<PendingApprovalPrompt> pendingQueue;
  final TransferNotice? lastNotice;

  PendingApprovalPrompt? get pendingPrompt =>
      pendingQueue.isEmpty ? null : pendingQueue.first;

  List<TransferTask> get activeTasks =>
      tasks.where((t) => t.status == TransferStatus.transferring).toList();

  TransferState copyWith({
    List<TransferTask>? tasks,
    List<PendingApprovalPrompt>? pendingQueue,
    TransferNotice? lastNotice,
  }) {
    return TransferState(
      tasks: tasks ?? this.tasks,
      pendingQueue: pendingQueue ?? this.pendingQueue,
      lastNotice: lastNotice ?? this.lastNotice,
    );
  }

  @override
  List<Object?> get props => [tasks, pendingQueue, lastNotice];
}

class TransferCubit extends Cubit<TransferState> {
  TransferCubit({
    required this._transport,
    required this._server,
    SharedPreferences? prefs,
  })  : _prefs = prefs,
        super(TransferState(tasks: _loadPersistedTasks(prefs)));

  static const String _historyKey = 'movex_transfer_history';

  final LanHttpTransport _transport;
  final MovexLocalServer _server;
  final SharedPreferences? _prefs;
  final Map<String, PeerDevice> _peerByTransfer = {};
  final Set<String> _inFlightSends = {};
  final Map<String, Completer<IncomingTransferDecision>> _approvalWaiters = {};
  StreamSubscription<TransferTask>? _serverSub;

  static List<TransferTask> _loadPersistedTasks(SharedPreferences? prefs) {
    final raw = prefs?.getString(_historyKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => TransferTask.fromJson(Map<String, dynamic>.from(m)))
          .whereType<TransferTask>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void _persistTasks(List<TransferTask> tasks) {
    final prefs = _prefs;
    if (prefs == null) return;
    final trimmed = tasks.take(20).map((t) => t.toJson()).toList();
    unawaited(prefs.setString(_historyKey, jsonEncode(trimmed)));
  }

  void bindServer({void Function(String savedPath)? onFileReceived}) {
    _serverSub ??= _server.transferUpdates.listen((task) {
      if (isClosed) return;
      _upsertTask(
        task,
        persist: task.status != TransferStatus.transferring,
      );
      if (task.status == TransferStatus.completed &&
          task.direction == TransferDirection.receive) {
        emit(
          state.copyWith(
            lastNotice: TransferNotice(
              id: '${task.transferId}_done',
              fileName: task.fileName,
              isError: false,
              isReceive: true,
            ),
          ),
        );
      } else if (task.status == TransferStatus.cancelled &&
          task.direction == TransferDirection.receive) {
        emit(
          state.copyWith(
            lastNotice: TransferNotice(
              id: '${task.transferId}_cancel_${DateTime.now().millisecondsSinceEpoch}',
              fileName: task.fileName,
              isError: true,
              isReceive: true,
              isCancelled: true,
            ),
          ),
        );
      }
    });
    _server.onTransferCompleted = onFileReceived;
    _server.onIncomingTransferRequest = (req) {
      final completer = Completer<IncomingTransferDecision>();
      _approvalWaiters[req.transferId] = completer;
      if (!isClosed) {
        final nextQueue = List<PendingApprovalPrompt>.from(state.pendingQueue)
          ..add(PendingApprovalPrompt(request: req));
        emit(state.copyWith(pendingQueue: nextQueue));
      }
      return completer.future;
    };
  }

  void respondToPrompt({
    required String transferId,
    required bool accepted,
    bool trustSender = false,
  }) {
    String? trustedSenderId;
    final targetPrompt = state.pendingQueue
        .where((p) => p.request.transferId == transferId)
        .firstOrNull;
    if (accepted && trustSender && targetPrompt != null) {
      trustedSenderId = targetPrompt.request.senderDeviceId;
    }

    final waiter = _approvalWaiters.remove(transferId);
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete(
        IncomingTransferDecision(accepted: accepted, trustSender: trustSender),
      );
    }

    final remaining = <PendingApprovalPrompt>[];
    for (final item in state.pendingQueue) {
      if (item.request.transferId == transferId) continue;
      if (trustedSenderId != null &&
          item.request.senderDeviceId == trustedSenderId &&
          trustedSenderId != 'web-portal') {
        final queuedWaiter = _approvalWaiters.remove(item.request.transferId);
        if (queuedWaiter != null && !queuedWaiter.isCompleted) {
          queuedWaiter.complete(
            const IncomingTransferDecision(accepted: true, trustSender: true),
          );
        }
        continue;
      }
      remaining.add(item);
    }

    if (!isClosed) {
      emit(state.copyWith(pendingQueue: remaining));
    }
  }

  Future<void> sendFiles(List<File> files, PeerDevice peer) async {
    for (final file in files) {
      if (!await file.exists()) continue;
      final stat = await file.stat();
      final transferId =
          _transport.buildDeterministicTransferId(file, stat.size, stat.modified);
      if (_inFlightSends.contains(transferId)) continue;
      final fileName = p.basename(file.path);
      final chunkSize = AppConstants.optimalChunkSizeForFile(stat.size);
      final totalChunks =
          (stat.size / chunkSize).ceil().clamp(1, 1 << 30);

      _peerByTransfer[transferId] = peer;
      final initialTask = TransferTask(
        transferId: transferId,
        direction: TransferDirection.send,
        fileName: fileName,
        fileSize: stat.size,
        bytesTransferred: 0,
        totalChunks: totalChunks,
        completedChunks: 0,
        speedBytesPerSec: 0,
        status: TransferStatus.transferring,
        peerAlias: peer.alias,
        peerDeviceId: peer.deviceId,
        localFilePath: file.path,
      );
      _upsertTask(initialTask);

      unawaited(_runSend(initialTask, file, peer));
    }
  }

  Future<void> _runSend(TransferTask task, File file, PeerDevice peer) async {
    if (!_inFlightSends.add(task.transferId)) return;
    try {
      final result = await _transport.sendFile(
        transferId: task.transferId,
        file: file,
        fileName: task.fileName,
        peer: peer,
        onProgress: (p) {
          if (isClosed) return;
          final current = _findTask(task.transferId) ?? task;
          _upsertTask(
            current.copyWith(
              bytesTransferred: p.bytesTransferred,
              completedChunks: p.completedChunks,
              totalChunks: p.totalChunks,
              speedBytesPerSec: p.speedBytesPerSec,
              status: TransferStatus.transferring,
            ),
          );
        },
      );
      if (isClosed) return;
      final current = _findTask(task.transferId) ?? task;
      _upsertTask(
        current.copyWith(
          bytesTransferred: task.fileSize,
          completedChunks: task.totalChunks,
          speedBytesPerSec: 0,
          status: TransferStatus.completed,
          savedFilePath: result.savedPath,
          sha256: result.sha256,
        ),
      );
      emit(
        state.copyWith(
          lastNotice: TransferNotice(
            id: '${task.transferId}_sent',
            fileName: task.fileName,
            isError: false,
            isReceive: false,
          ),
        ),
      );
    } on TransferPausedException {
      if (isClosed) return;
      final current = _findTask(task.transferId) ?? task;
      _upsertTask(
        current.copyWith(status: TransferStatus.paused, speedBytesPerSec: 0),
      );
    } on TransferCancelledException {
      if (isClosed) return;
      final current = _findTask(task.transferId) ?? task;
      _upsertTask(
        current.copyWith(status: TransferStatus.cancelled, speedBytesPerSec: 0),
      );
    } catch (e) {
      if (isClosed) return;
      final current = _findTask(task.transferId) ?? task;
      _upsertTask(
        current.copyWith(
          status: TransferStatus.failed,
          speedBytesPerSec: 0,
          errorMessage: e.toString(),
        ),
      );
      emit(
        state.copyWith(
          lastNotice: TransferNotice(
            id: '${task.transferId}_err_${DateTime.now().millisecondsSinceEpoch}',
            fileName: task.fileName,
            isError: true,
            isReceive: false,
            errorDetail: e.toString(),
          ),
        ),
      );
    } finally {
      _inFlightSends.remove(task.transferId);
    }
  }

  Future<void> pauseTransfer(String transferId) async {
    await _transport.pauseTransfer(transferId);
    final peer = _peerByTransfer[transferId];
    if (peer != null) {
      unawaited(_transport.notifyPeerPause(peer, transferId));
    }
    final task = _findTask(transferId);
    if (task != null && !isClosed) {
      _upsertTask(
        task.copyWith(status: TransferStatus.paused, speedBytesPerSec: 0),
        persist: true,
      );
    }
  }

  Future<void> resumeTransfer(String transferId) async {
    if (_inFlightSends.contains(transferId)) return;
    final task = _findTask(transferId);
    final peer = _peerByTransfer[transferId];
    if (task == null || peer == null || task.localFilePath == null) return;
    if (task.status != TransferStatus.paused &&
        task.status != TransferStatus.failed) {
      return;
    }
    final file = File(task.localFilePath!);
    if (!await file.exists()) return;
    _upsertTask(
      task.copyWith(status: TransferStatus.transferring, clearError: true),
    );
    unawaited(_runSend(task, file, peer));
  }

  Future<void> cancelTransfer(String transferId) async {
    await _transport.cancelTransfer(transferId);
    final peer = _peerByTransfer[transferId];
    if (peer != null) {
      unawaited(_transport.notifyPeerCancel(peer, transferId));
    }
    final task = _findTask(transferId);
    if (task != null && !isClosed) {
      _upsertTask(
        task.copyWith(status: TransferStatus.cancelled, speedBytesPerSec: 0),
        persist: true,
      );
      emit(
        state.copyWith(
          lastNotice: TransferNotice(
            id: '${task.transferId}_cancel_${DateTime.now().millisecondsSinceEpoch}',
            fileName: task.fileName,
            isError: true,
            isReceive: task.direction == TransferDirection.receive,
            isCancelled: true,
          ),
        ),
      );
    }
  }

  void clearFinished() {
    if (isClosed) return;
    for (final t in state.tasks) {
      if (t.isFinished) _peerByTransfer.remove(t.transferId);
    }
    final activeOnly = state.tasks.where((t) => !t.isFinished).toList();
    _persistTasks(activeOnly);
    emit(state.copyWith(tasks: activeOnly));
  }

  TransferTask? _findTask(String id) {
    for (final t in state.tasks) {
      if (t.transferId == id) return t;
    }
    return null;
  }

  void _upsertTask(TransferTask task, {bool persist = false}) {
    if (isClosed) return;
    final list = List<TransferTask>.from(state.tasks);
    final idx = list.indexWhere((t) => t.transferId == task.transferId);
    final prevStatus = idx >= 0 ? list[idx].status : null;
    if (idx >= 0) {
      list[idx] = task;
    } else {
      list.insert(0, task);
    }
    if (persist || prevStatus != task.status) {
      _persistTasks(list);
    }
    emit(state.copyWith(tasks: list));
  }

  @override
  Future<void> close() async {
    _server.onIncomingTransferRequest = null;
    _server.onTransferCompleted = null;
    for (final waiter in _approvalWaiters.values) {
      if (!waiter.isCompleted) {
        waiter.complete(const IncomingTransferDecision(accepted: false));
      }
    }
    _approvalWaiters.clear();
    await _serverSub?.cancel();
    return super.close();
  }
}
