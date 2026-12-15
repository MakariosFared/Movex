import 'dart:io';

import 'package:movex/features/discovery/domain/entities/peer_device.dart';

/// Progress snapshot emitted by a [TransferTransport] during file transmission.
class TransportProgress {
  const TransportProgress({
    required this.transferId,
    required this.bytesTransferred,
    required this.totalBytes,
    required this.completedChunks,
    required this.totalChunks,
    required this.speedBytesPerSec,
  });

  final String transferId;
  final int bytesTransferred;
  final int totalBytes;
  final int completedChunks;
  final int totalChunks;
  final double speedBytesPerSec;
}

/// Result returned when a [TransferTransport] finishes sending a file.
class TransportResult {
  const TransportResult({
    required this.transferId,
    required this.sha256,
    this.savedPath,
  });

  final String transferId;
  final String sha256;
  final String? savedPath;
}

/// Abstract transport contract decoupling chunked transfers from the network medium.
/// Phase 2 transports (e.g., WebRTC Online P2P) implement this same interface.
abstract class TransferTransport {
  String get id;
  String get displayName;

  /// Sends [file] to [peer], reporting incremental progress via [onProgress].
  Future<TransportResult> sendFile({
    required String transferId,
    required File file,
    required String fileName,
    required PeerDevice peer,
    void Function(TransportProgress progress)? onProgress,
  });

  /// Requests pausing an active transfer so it can later be resumed from its checkpoint.
  Future<void> pauseTransfer(String transferId);

  /// Cancels an active or paused transfer.
  Future<void> cancelTransfer(String transferId);
}
