import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:movex/core/constants/app_constants.dart';
import 'package:movex/core/services/background_transfer_service.dart';
import 'package:movex/core/services/device_identity_service.dart';
import 'package:movex/core/transport/transfer_transport.dart';
import 'package:movex/features/discovery/domain/entities/peer_device.dart';

class TransferPausedException implements Exception {
  const TransferPausedException();
}

class TransferCancelledException implements Exception {
  const TransferCancelledException();
}

/// High-throughput, resumable, parallel chunked LAN HTTP transport.
class LanHttpTransport implements TransferTransport {
  LanHttpTransport({
    required this._identity,
    required this._backgroundService,
    http.Client? client,
    this.verifySha256 = false,
    this.concurrency = AppConstants.parallelChunkConcurrency,
  })  : _client = client ?? http.Client(),
        _ioHttpClient = HttpClient()
          ..maxConnectionsPerHost = concurrency + 2
          ..connectionTimeout = const Duration(seconds: 12)
          ..idleTimeout = const Duration(seconds: 30)
          ..autoUncompress = false;

  final DeviceIdentityService _identity;
  final BackgroundTransferService _backgroundService;
  final http.Client _client;
  final HttpClient _ioHttpClient;

  /// When false (default Turbo mode), skips redundant SHA-256 hashing on LAN
  /// so transfers start immediately and saturate Wi-Fi bandwidth.
  final bool verifySha256;

  /// Number of concurrent pipelined chunk uploads per file.
  final int concurrency;

  final Set<String> _pausedIds = {};
  final Set<String> _cancelledIds = {};
  int _activeTransfers = 0;

  void dispose() {
    _client.close();
    _ioHttpClient.close(force: true);
  }

  @override
  String get id => 'lan_http';

  @override
  String get displayName => 'LAN HTTP Turbo';

  /// Generates a deterministic ID so resuming after pause or disconnect hits
  /// the exact staging checkpoint on the receiving peer.
  String buildDeterministicTransferId(
    File file,
    int fileSize,
    DateTime modified,
  ) {
    final seed =
        '${_identity.deviceId}|${file.path}|$fileSize|${modified.millisecondsSinceEpoch}';
    return sha256.convert(utf8.encode(seed)).toString().substring(0, 24);
  }

  @override
  Future<void> pauseTransfer(String transferId) async {
    _pausedIds.add(transferId);
  }

  @override
  Future<void> cancelTransfer(String transferId) async {
    _cancelledIds.add(transferId);
  }

  Future<void> notifyPeerPause(PeerDevice peer, String transferId) async {
    try {
      await _client
          .post(Uri.parse('${peer.baseUrl}/api/v1/transfers/$transferId/pause'))
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Best-effort peer status sync.
    }
  }

  Future<void> notifyPeerCancel(PeerDevice peer, String transferId) async {
    try {
      await _client
          .post(Uri.parse('${peer.baseUrl}/api/v1/transfers/$transferId/cancel'))
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Best-effort peer status sync.
    }
  }

  @override
  Future<TransportResult> sendFile({
    required String transferId,
    required File file,
    required String fileName,
    required PeerDevice peer,
    void Function(TransportProgress progress)? onProgress,
  }) async {
    _pausedIds.remove(transferId);
    _cancelledIds.remove(transferId);

    final fileSize = await file.length();
    final requestedChunkSize = AppConstants.optimalChunkSizeForFile(fileSize);
    final requestedTotalChunks =
        math.max(1, (fileSize / requestedChunkSize).ceil());

    _activeTransfers++;
    if (_activeTransfers == 1) {
      await _backgroundService.startService(
        title: 'Movex',
        body: 'Preparing $fileName...',
      );
    }

    try {
      String? fullSha;
      if (verifySha256) {
        fullSha = await _computeFileSha256InIsolate(file.path);
      }

      final initUri = Uri.parse('${peer.baseUrl}/api/v1/transfers/init');
      final initResp = await _client
          .post(
            initUri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'transferId': transferId,
              'senderDeviceId': _identity.deviceId,
              'senderAlias': _identity.deviceAlias,
              'senderPlatform': _identity.platformName,
              'senderFingerprint': _identity.fingerprint,
              'fileName': fileName,
              'fileSize': fileSize,
              'chunkSize': requestedChunkSize,
              'totalChunks': requestedTotalChunks,
              'sha256': ?fullSha,
            }),
          )
          .timeout(const Duration(seconds: 60));

      if (initResp.statusCode == 403) {
        throw const HttpException('Transfer declined by receiving device');
      }
      if (initResp.statusCode != 200) {
        throw HttpException(
          'Transfer init failed (${initResp.statusCode}): ${initResp.body}',
          uri: initUri,
        );
      }

      final initJson = jsonDecode(initResp.body) as Map<String, dynamic>;
      final rawChunkSize =
          (initJson['chunkSize'] as num?)?.toInt() ?? requestedChunkSize;
      final chunkSize = rawChunkSize.clamp(64 * 1024, 32 * 1024 * 1024);
      final totalChunks = math.max(1, (fileSize / chunkSize).ceil());
      final receivedChunks =
          (initJson['receivedChunks'] as List<dynamic>? ?? const [])
              .map((e) => (e as num).toInt())
              .toSet();

      final pendingIndices = <int>[
        for (var i = 0; i < totalChunks; i++)
          if (!receivedChunks.contains(i)) i,
      ];

      var bytesTransferred =
          math.min(fileSize, receivedChunks.length * chunkSize);
      var bytesSentThisRun = 0;
      final startedAt = DateTime.now();
      var lastProgressEmit = DateTime.fromMillisecondsSinceEpoch(0);

      void emitProgress({bool force = false}) {
        final now = DateTime.now();
        if (!force &&
            now.difference(lastProgressEmit) <
                AppConstants.progressEmitInterval) {
          return;
        }
        lastProgressEmit = now;

        final elapsedSec = math.max(
          0.05,
          now.difference(startedAt).inMilliseconds / 1000.0,
        );
        final speed = bytesSentThisRun / elapsedSec;

        onProgress?.call(
          TransportProgress(
            transferId: transferId,
            bytesTransferred: bytesTransferred,
            totalBytes: fileSize,
            completedChunks: receivedChunks.length,
            totalChunks: totalChunks,
            speedBytesPerSec: speed,
          ),
        );

        final permille =
            ((bytesTransferred / math.max(1, fileSize)) * 1000).round().clamp(0, 1000);
        unawaited(
          _backgroundService.updateProgress(
            title: fileName,
            body: '${(permille / 10).round()}%',
            progress: permille,
            max: 1000,
          ),
        );
      }

      if (pendingIndices.isNotEmpty) {
        var cursor = 0;
        Object? abortError;
        final workerCount = math.min(
          math.max(1, concurrency),
          pendingIndices.length,
        );

        Future<void> runWorker() async {
          final raf = await file.open(mode: FileMode.read);
          try {
            while (abortError == null) {
              if (_cancelledIds.contains(transferId)) {
                abortError ??= const TransferCancelledException();
                return;
              }
              if (_pausedIds.contains(transferId)) {
                abortError ??= const TransferPausedException();
                return;
              }
              if (cursor >= pendingIndices.length) return;
              final index = pendingIndices[cursor++];

              final offset = index * chunkSize;
              final remaining = math.max(0, fileSize - offset);
              final toRead = math.min(chunkSize, remaining);
              await raf.setPosition(offset);
              final bytes = await raf.read(toRead);
              final chunkHash =
                  verifySha256 ? sha256.convert(bytes).toString() : null;

              try {
                await _uploadChunkWithRetry(
                  peer: peer,
                  transferId: transferId,
                  index: index,
                  bytes: bytes,
                  chunkSha256: chunkHash,
                );
              } catch (e) {
                abortError ??= e;
                return;
              }

              receivedChunks.add(index);
              bytesSentThisRun += bytes.length;
              bytesTransferred =
                  math.min(fileSize, bytesTransferred + bytes.length);
              emitProgress();
            }
          } finally {
            await raf.close();
          }
        }

        await Future.wait([
          for (var w = 0; w < workerCount; w++) runWorker(),
        ]);

        if (abortError != null) {
          throw abortError!;
        }
      }

      emitProgress(force: true);

      final completeUri =
          Uri.parse('${peer.baseUrl}/api/v1/transfers/$transferId/complete');
      final completeResp = await _client
          .post(
            completeUri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'sha256': ?fullSha,
            }),
          )
          .timeout(const Duration(seconds: 60));
      if (completeResp.statusCode != 200) {
        throw HttpException(
          'Transfer completion failed (${completeResp.statusCode}): ${completeResp.body}',
          uri: completeUri,
        );
      }

      final completeJson =
          jsonDecode(completeResp.body) as Map<String, dynamic>;
      return TransportResult(
        transferId: transferId,
        sha256: fullSha ?? (completeJson['sha256'] as String?) ?? '',
        savedPath: completeJson['savedPath'] as String?,
      );
    } finally {
      _pausedIds.remove(transferId);
      _cancelledIds.remove(transferId);
      _activeTransfers = math.max(0, _activeTransfers - 1);
      if (_activeTransfers == 0) {
        await _backgroundService.stopService();
      }
    }
  }

  Future<void> _uploadChunkWithRetry({
    required PeerDevice peer,
    required String transferId,
    required int index,
    required Uint8List bytes,
    String? chunkSha256,
  }) async {
    final uri = Uri.parse(
      '${peer.baseUrl}/api/v1/transfers/$transferId/chunks/$index',
    );
    Object? lastError;

    for (var attempt = 1; attempt <= AppConstants.maxChunkRetries; attempt++) {
      if (_cancelledIds.contains(transferId)) {
        throw const TransferCancelledException();
      }
      if (_pausedIds.contains(transferId)) {
        throw const TransferPausedException();
      }
      HttpClientRequest? req;
      try {
        req = await _ioHttpClient
            .putUrl(uri)
            .timeout(const Duration(seconds: 20));
        req.persistentConnection = true;
        req.bufferOutput = false;
        req.headers.set(HttpHeaders.contentTypeHeader, 'application/octet-stream');
        if (chunkSha256 != null) {
          req.headers.set('X-Chunk-Sha256', chunkSha256);
        }
        req.contentLength = bytes.length;
        req.add(bytes);

        final resp = await req.close().timeout(const Duration(seconds: 30));
        if (resp.statusCode == 200) {
          await resp.drain<void>();
          return;
        }
        final body = await resp.transform(utf8.decoder).join();
        lastError = HttpException(
          'Chunk $index failed (${resp.statusCode}): $body',
          uri: uri,
        );
      } catch (e) {
        try {
          req?.abort();
        } catch (_) {}
        lastError = e;
      }
      if (attempt < AppConstants.maxChunkRetries) {
        await Future<void>.delayed(AppConstants.maxTransferRetryWait);
      }
    }
    throw lastError ?? const HttpException('Chunk upload failed');
  }

  static Future<String> _computeFileSha256InIsolate(String filePath) {
    return Isolate.run(() async {
      final digest = await sha256.bind(File(filePath).openRead()).first;
      return digest.toString();
    });
  }
}
