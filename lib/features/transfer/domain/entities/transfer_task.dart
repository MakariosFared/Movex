import 'package:equatable/equatable.dart';

enum TransferDirection { send, receive }

enum TransferStatus {
  pendingApproval,
  transferring,
  paused,
  completed,
  failed,
  cancelled,
}

/// Immutable state model for a single resumable chunked file transfer.
class TransferTask extends Equatable {
  const TransferTask({
    required this.transferId,
    required this.direction,
    required this.fileName,
    required this.fileSize,
    required this.bytesTransferred,
    required this.totalChunks,
    required this.completedChunks,
    required this.speedBytesPerSec,
    required this.status,
    required this.peerAlias,
    required this.peerDeviceId,
    this.localFilePath,
    this.savedFilePath,
    this.errorMessage,
    this.sha256,
  });

  final String transferId;
  final TransferDirection direction;
  final String fileName;
  final int fileSize;
  final int bytesTransferred;
  final int totalChunks;
  final int completedChunks;
  final double speedBytesPerSec;
  final TransferStatus status;
  final String peerAlias;
  final String peerDeviceId;
  final String? localFilePath;
  final String? savedFilePath;
  final String? errorMessage;
  final String? sha256;

  double get progress =>
      fileSize <= 0 ? (status == TransferStatus.completed ? 1.0 : 0.0) : (bytesTransferred / fileSize).clamp(0.0, 1.0);

  bool get isActive =>
      status == TransferStatus.transferring ||
      status == TransferStatus.pendingApproval;

  bool get isFinished =>
      status == TransferStatus.completed ||
      status == TransferStatus.failed ||
      status == TransferStatus.cancelled;

  TransferTask copyWith({
    int? bytesTransferred,
    int? totalChunks,
    int? completedChunks,
    double? speedBytesPerSec,
    TransferStatus? status,
    String? savedFilePath,
    String? errorMessage,
    bool clearError = false,
    String? sha256,
  }) {
    return TransferTask(
      transferId: transferId,
      direction: direction,
      fileName: fileName,
      fileSize: fileSize,
      bytesTransferred: bytesTransferred ?? this.bytesTransferred,
      totalChunks: totalChunks ?? this.totalChunks,
      completedChunks: completedChunks ?? this.completedChunks,
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      status: status ?? this.status,
      peerAlias: peerAlias,
      peerDeviceId: peerDeviceId,
      localFilePath: localFilePath,
      savedFilePath: savedFilePath ?? this.savedFilePath,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      sha256: sha256 ?? this.sha256,
    );
  }

  Map<String, dynamic> toJson() => {
        'transferId': transferId,
        'direction': direction.name,
        'fileName': fileName,
        'fileSize': fileSize,
        'bytesTransferred': bytesTransferred,
        'totalChunks': totalChunks,
        'completedChunks': completedChunks,
        'speedBytesPerSec': speedBytesPerSec,
        'status': status.name,
        'peerAlias': peerAlias,
        'peerDeviceId': peerDeviceId,
        'localFilePath': localFilePath,
        'savedFilePath': savedFilePath,
        'errorMessage': errorMessage,
        'sha256': sha256,
      };

  static TransferTask? fromJson(Map<String, dynamic> map) {
    try {
      final rawStatus = map['status'] as String? ?? 'completed';
      var status = TransferStatus.values.firstWhere(
        (s) => s.name == rawStatus,
        orElse: () => TransferStatus.completed,
      );
      // If the app was closed mid-transfer, restore as paused so UI is honest.
      if (status == TransferStatus.transferring ||
          status == TransferStatus.pendingApproval) {
        status = TransferStatus.paused;
      }
      final rawDir = map['direction'] as String? ?? 'receive';
      final direction = TransferDirection.values.firstWhere(
        (d) => d.name == rawDir,
        orElse: () => TransferDirection.receive,
      );
      return TransferTask(
        transferId: map['transferId'] as String? ?? '',
        direction: direction,
        fileName: map['fileName'] as String? ?? 'file',
        fileSize: (map['fileSize'] as num?)?.toInt() ?? 0,
        bytesTransferred: (map['bytesTransferred'] as num?)?.toInt() ?? 0,
        totalChunks: (map['totalChunks'] as num?)?.toInt() ?? 1,
        completedChunks: (map['completedChunks'] as num?)?.toInt() ?? 0,
        speedBytesPerSec: 0,
        status: status,
        peerAlias: map['peerAlias'] as String? ?? '',
        peerDeviceId: map['peerDeviceId'] as String? ?? '',
        localFilePath: map['localFilePath'] as String?,
        savedFilePath: map['savedFilePath'] as String?,
        errorMessage: map['errorMessage'] as String?,
        sha256: map['sha256'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  List<Object?> get props => [
        transferId,
        direction,
        fileName,
        fileSize,
        bytesTransferred,
        totalChunks,
        completedChunks,
        speedBytesPerSec,
        status,
        peerAlias,
        peerDeviceId,
        localFilePath,
        savedFilePath,
        errorMessage,
        sha256,
      ];
}
