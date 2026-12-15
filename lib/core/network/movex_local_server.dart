import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:mime/mime.dart';
import 'package:movex/core/constants/app_constants.dart';
import 'package:movex/core/services/device_identity_service.dart';
import 'package:movex/features/app_manager/data/apk_manager_service.dart';
import 'package:movex/features/app_manager/data/apk_packer_service.dart';
import 'package:movex/features/gallery/data/gallery_scanner_service.dart';
import 'package:movex/features/gallery/data/image_compressor_service.dart';
import 'package:movex/features/gallery/domain/entities/compress_mode.dart';
import 'package:movex/features/smart_inbox/data/smart_inbox_router.dart';
import 'package:movex/features/transfer/domain/entities/transfer_task.dart';
import 'package:movex/features/trusted_devices/data/trusted_devices_repository.dart';
import 'package:movex/features/trusted_devices/domain/entities/trusted_device.dart';
import 'package:movex/features/web_portal/data/portal_share_registry.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class IncomingTransferRequest {
  const IncomingTransferRequest({
    required this.transferId,
    required this.senderDeviceId,
    required this.senderAlias,
    required this.senderPlatform,
    required this.senderFingerprint,
    required this.fileName,
    required this.fileSize,
  });

  final String transferId;
  final String senderDeviceId;
  final String senderAlias;
  final String senderPlatform;
  final String senderFingerprint;
  final String fileName;
  final int fileSize;
}

class IncomingTransferDecision {
  const IncomingTransferDecision({
    required this.accepted,
    this.trustSender = false,
  });

  final bool accepted;
  final bool trustSender;
}

class _StagingSession {
  _StagingSession({
    required this.transferId,
    required this.senderDeviceId,
    required this.senderAlias,
    required this.fileName,
    required this.fileSize,
    required this.chunkSize,
    required this.totalChunks,
    required this.expectedSha256,
    required this.receivedChunks,
    required this.partFilePath,
    required this.metaFilePath,
    required this.startedAt,
  });

  final String transferId;
  final String senderDeviceId;
  final String senderAlias;
  final String fileName;
  final int fileSize;
  final int chunkSize;
  final int totalChunks;
  final String? expectedSha256;
  final Set<int> receivedChunks;
  final String partFilePath;
  final String metaFilePath;
  final DateTime startedAt;
  int bytesWritten = 0;
  DateTime lastMetaFlush = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime lastProgressEmit = DateTime.fromMillisecondsSinceEpoch(0);

  RandomAccessFile? _raf;
  Future<void> _writeChain = Future<void>.value();

  /// Serializes random-access writes for parallel incoming chunks onto a single
  /// persistent file descriptor without per-chunk fsync overhead.
  Future<void> writeChunkAt(int offset, Uint8List bytes) {
    final next = _writeChain.then((_) async {
      var raf = _raf;
      if (raf == null) {
        final file = File(partFilePath);
        if (!await file.exists()) {
          await file.create(recursive: true);
        }
        raf = await file.open(mode: FileMode.append);
        _raf = raf;
      }
      await raf.setPosition(offset);
      await raf.writeFrom(bytes);
    });
    _writeChain = next.catchError((_) {});
    return next;
  }

  /// Serializes `.meta.json` checkpoint writes onto the session chain so
  /// parallel chunks never race on Windows/Android file handles.
  Future<void> writeMetaSnapshot() {
    final payload = jsonEncode(toJson());
    final next = _writeChain.then((_) async {
      await File(metaFilePath).writeAsString(payload, flush: false);
    });
    _writeChain = next.catchError((_) {});
    return next;
  }

  /// Flushes pending writes and closes the underlying file handle.
  Future<void> closeFile() async {
    await _writeChain;
    final raf = _raf;
    _raf = null;
    if (raf != null) {
      await raf.flush();
      await raf.close();
    }
  }

  Map<String, dynamic> toJson() => {
        'transferId': transferId,
        'senderDeviceId': senderDeviceId,
        'senderAlias': senderAlias,
        'fileName': fileName,
        'fileSize': fileSize,
        'chunkSize': chunkSize,
        'totalChunks': totalChunks,
        'expectedSha256': expectedSha256,
        'receivedChunks': receivedChunks.toList()..sort(),
        'partFilePath': partFilePath,
        'startedAt': startedAt.toIso8601String(),
      };

  static _StagingSession? fromFile(File metaFile) {
    if (!metaFile.existsSync()) return null;
    try {
      final map = jsonDecode(metaFile.readAsStringSync()) as Map<String, dynamic>;
      final chunks = (map['receivedChunks'] as List<dynamic>? ?? const [])
          .map((e) => (e as num).toInt())
          .toSet();
      final chunkSize = (map['chunkSize'] as num?)?.toInt() ?? AppConstants.chunkSizeBytes;
      final fileSize = (map['fileSize'] as num?)?.toInt() ?? 0;
      final session = _StagingSession(
        transferId: map['transferId'] as String,
        senderDeviceId: map['senderDeviceId'] as String? ?? 'web',
        senderAlias: map['senderAlias'] as String? ?? 'Web Browser',
        fileName: map['fileName'] as String,
        fileSize: fileSize,
        chunkSize: chunkSize,
        totalChunks: (map['totalChunks'] as num?)?.toInt() ?? 1,
        expectedSha256: map['expectedSha256'] as String?,
        receivedChunks: chunks,
        partFilePath: map['partFilePath'] as String,
        metaFilePath: metaFile.path,
        startedAt: DateTime.tryParse(map['startedAt'] as String? ?? '') ??
            DateTime.now(),
      );
      session.bytesWritten = math.min(fileSize, chunks.length * chunkSize);
      return session;
    } catch (_) {
      return null;
    }
  }
}

/// Embedded Shelf HTTP + WebSocket server powering LAN transfers, Zero-Install Web Portal,
/// Gallery Pull + Smart Compress, and Android APK extraction.
class MovexLocalServer {
  MovexLocalServer({
    required this._identity,
    required this._smartInbox,
    required this._trustedDevices,
    required this._portalShares,
    required this._galleryScanner,
    required this._imageCompressor,
    required this._apkManager,
    required this._apkPacker,
    this._portalHtmlOverride,
    this._stagingDirOverride,
  });

  final DeviceIdentityService _identity;
  final SmartInboxRouter _smartInbox;
  final TrustedDevicesRepository _trustedDevices;
  final PortalShareRegistry _portalShares;
  final GalleryScannerService _galleryScanner;
  final ImageCompressorService _imageCompressor;
  final ApkManagerService _apkManager;
  final ApkPackerService _apkPacker;
  final String? _portalHtmlOverride;
  final Directory? _stagingDirOverride;

  HttpServer? _server;
  int _port = AppConstants.defaultHttpPort;
  bool _portalEnabled = true;
  bool _pinRequired = false;
  String _pin = (1000 + math.Random.secure().nextInt(9000)).toString();
  String? _cachedPortalHtml;

  final Set<String> _validTokens = {};
  final Map<String, _StagingSession> _sessions = {};
  final Set<String> _completingIds = {};
  final List<WebSocketChannel> _wsClients = [];
  final _transferUpdates = StreamController<TransferTask>.broadcast();

  static final RegExp _validTransferIdPattern =
      RegExp(r'^[a-zA-Z0-9_\-]{1,128}$');
  static const int _minChunkSize = 64 * 1024;
  static const int _maxChunkSize = 32 * 1024 * 1024;

  Future<IncomingTransferDecision> Function(IncomingTransferRequest request)?
      onIncomingTransferRequest;
  void Function(String savedPath)? onTransferCompleted;

  bool get isRunning => _server != null;
  int get port => _port;
  bool get portalEnabled => _portalEnabled;
  bool get pinRequired => _pinRequired;
  String get pin => _pin;
  Stream<TransferTask> get transferUpdates => _transferUpdates.stream;

  void configurePortal({
    bool? portalEnabled,
    bool? pinRequired,
    String? pin,
  }) {
    if (portalEnabled != null) _portalEnabled = portalEnabled;
    if (pinRequired != null) _pinRequired = pinRequired;
    if (pin != null && pin.isNotEmpty) {
      _pin = pin;
      _validTokens.clear();
    }
    _broadcastWs({'type': 'server_config', 'portalEnabled': _portalEnabled});
  }

  String regeneratePin() {
    final rng = math.Random.secure();
    _pin = (1000 + rng.nextInt(9000)).toString();
    _validTokens.clear();
    return _pin;
  }

  Future<int> start({
    InternetAddress? bindAddress,
    int preferredPort = AppConstants.defaultHttpPort,
  }) async {
    if (_server != null) return _port;

    final handler = const Pipeline()
        .addMiddleware(_corsMiddleware())
        .addHandler(_buildRouter().call);

    final addr = bindAddress ?? InternetAddress.anyIPv4;
    try {
      _server = await shelf_io.serve(handler, addr, preferredPort);
    } on SocketException {
      _server = await shelf_io.serve(handler, addr, 0);
    }
    _server!.autoCompress = false;
    _port = _server!.port;
    return _port;
  }

  Future<void> stop() async {
    for (final session in _sessions.values) {
      await session.closeFile();
    }
    for (final client in List<WebSocketChannel>.from(_wsClients)) {
      await client.sink.close();
    }
    _wsClients.clear();
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> dispose() async {
    await stop();
    await _transferUpdates.close();
  }

  Router _buildRouter() {
    final router = Router();

    router.get('/', _handlePortalIndex);
    router.get('/api/v1/info', _handleInfo);
    router.post('/api/v1/auth/verify', _handleVerifyPin);

    router.post('/api/v1/transfers/init', _handleTransferInit);
    router.put('/api/v1/transfers/<id>/chunks/<index>', _handleTransferChunk);
    router.post('/api/v1/transfers/<id>/pause', _handleTransferPause);
    router.post('/api/v1/transfers/<id>/cancel', _handleTransferCancel);
    router.post('/api/v1/transfers/<id>/complete', _handleTransferComplete);

    router.get('/api/v1/portal/shared', _handlePortalSharedList);
    router.get('/api/v1/portal/download/<id>', _handlePortalDownload);

    router.get('/api/v1/gallery', _handleGalleryList);
    router.get('/api/v1/gallery/thumb/<id>', _handleGalleryThumb);
    router.get('/api/v1/gallery/download/<id>', _handleGalleryDownload);

    router.get('/api/v1/apps', _handleAppsList);
    router.get('/api/v1/apps/icon/<pkg>', _handleAppIcon);
    router.get('/api/v1/apps/download/<pkg>', _handleAppDownload);

    router.get('/ws', webSocketHandler((WebSocketChannel ws, String? _) {
      _wsClients.add(ws);
      ws.sink.add(jsonEncode({
        'type': 'hello',
        'alias': _identity.deviceAlias,
        'platform': _identity.platformName,
      }));
      ws.stream.listen(
        (_) {},
        onDone: () => _wsClients.remove(ws),
        onError: (_) => _wsClients.remove(ws),
      );
    }));

    return router;
  }

  Middleware _corsMiddleware() {
    return (Handler innerHandler) {
      return (Request request) async {
        if (request.method == 'OPTIONS') {
          return Response.ok('', headers: _corsHeaders);
        }
        final response = await innerHandler(request);
        return response.change(headers: _corsHeaders);
      };
    };
  }

  static const Map<String, String> _corsHeaders = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
    'Access-Control-Allow-Headers':
        'Origin, Content-Type, X-Movex-Token, X-Chunk-Sha256, Range',
  };

  bool _hasValidToken(Request request) {
    final headerToken = request.headers['x-movex-token'];
    final queryToken = request.url.queryParameters['token'];
    final token = headerToken ?? queryToken;
    return token != null && _validTokens.contains(token);
  }

  bool _isPortalAuthorized(Request request) {
    if (!_pinRequired) return true;
    return _hasValidToken(request);
  }

  Future<Response> _handlePortalIndex(Request request) async {
    if (!_portalEnabled) {
      return Response(
        403,
        body: 'Movex Web Portal is currently disabled on this device.',
        headers: {'Content-Type': 'text/plain; charset=utf-8'},
      );
    }
    _cachedPortalHtml ??= _portalHtmlOverride ??
        await rootBundle.loadString('assets/web_portal/index.html');
    return Response.ok(
      _cachedPortalHtml!,
      headers: {'Content-Type': 'text/html; charset=utf-8'},
    );
  }

  Response _handleInfo(Request request) {
    return _jsonOk({
      'protocol': AppConstants.protocolVersion,
      'deviceId': _identity.deviceId,
      'alias': _identity.deviceAlias,
      'platform': _identity.platformName,
      'fingerprint': _identity.fingerprint,
      'httpPort': _port,
      'portalEnabled': _portalEnabled,
      'pinRequired': _pinRequired,
      'apkSupported': _apkManager.isSupportedPlatform,
    });
  }

  Future<Response> _handleVerifyPin(Request request) async {
    try {
      final body = jsonDecode(await request.readAsString()) as Map<String, dynamic>;
      final supplied = (body['pin'] as String? ?? '').trim();
      if (!_pinRequired || supplied == _pin) {
        final token = const Uuid().v4();
        _validTokens.add(token);
        return _jsonOk({'verified': true, 'token': token});
      }
      return Response(
        401,
        body: jsonEncode({'verified': false, 'error': 'Invalid PIN'}),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return _jsonError(400, 'Invalid request body: $e');
    }
  }

  Future<Response> _handleTransferInit(Request request) async {
    try {
      final body = jsonDecode(await request.readAsString()) as Map<String, dynamic>;
      final rawId = (body['transferId'] as String? ?? '').trim();
      final transferId = rawId.isNotEmpty
          ? rawId.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_')
          : const Uuid().v4();
      final senderDeviceId = body['senderDeviceId'] as String? ?? 'web-portal';
      final senderAlias = body['senderAlias'] as String? ?? 'Web Browser';
      final senderPlatform = body['senderPlatform'] as String? ?? 'web';
      final senderFingerprint = body['senderFingerprint'] as String? ?? '';
      final fileName =
          SmartInboxRouter.sanitizeFileName(body['fileName'] as String? ?? 'file');
      final fileSize = (body['fileSize'] as num?)?.toInt() ?? 0;
      final chunkSize =
          (body['chunkSize'] as num?)?.toInt() ?? AppConstants.chunkSizeBytes;
      if (fileSize < 0) {
        return _jsonError(400, 'Invalid fileSize');
      }
      if (chunkSize < _minChunkSize || chunkSize > _maxChunkSize) {
        return _jsonError(400, 'Invalid chunkSize');
      }
      final totalChunks = (body['totalChunks'] as num?)?.toInt() ??
          math.max(1, (fileSize / chunkSize).ceil());
      if (totalChunks < 1) {
        return _jsonError(400, 'Invalid totalChunks');
      }
      final expectedSha256 = body['sha256'] as String?;

      final stagingDir = _stagingDirOverride ?? await _smartInbox.getStagingDirectory();
      if (!await stagingDir.exists()) {
        await stagingDir.create(recursive: true);
      }
      final metaFile = File(p.join(stagingDir.path, '$transferId.meta.json'));
      final partFile = File(p.join(stagingDir.path, '$transferId.part'));

      var session = _sessions[transferId] ?? _StagingSession.fromFile(metaFile);

      if (session == null) {
        // Check authorization / approval for new transfers.
        final isTrusted = _trustedDevices.isTrusted(senderDeviceId);
        final isWebToken = _hasValidToken(request);
        final isWebPortalGuest =
            senderDeviceId == 'web-portal' && _portalEnabled && !_pinRequired;

        if (!isTrusted && !isWebToken && !isWebPortalGuest) {
          if (onIncomingTransferRequest != null) {
            final pendingTask = TransferTask(
              transferId: transferId,
              direction: TransferDirection.receive,
              fileName: fileName,
              fileSize: fileSize,
              bytesTransferred: 0,
              totalChunks: totalChunks,
              completedChunks: 0,
              speedBytesPerSec: 0,
              status: TransferStatus.pendingApproval,
              peerAlias: senderAlias,
              peerDeviceId: senderDeviceId,
            );
            _emitTransfer(pendingTask);

            final decision = await onIncomingTransferRequest!(
              IncomingTransferRequest(
                transferId: transferId,
                senderDeviceId: senderDeviceId,
                senderAlias: senderAlias,
                senderPlatform: senderPlatform,
                senderFingerprint: senderFingerprint,
                fileName: fileName,
                fileSize: fileSize,
              ),
            );
            if (!decision.accepted) {
              _emitTransfer(
                pendingTask.copyWith(status: TransferStatus.cancelled),
              );
              return Response(
                403,
                body: jsonEncode({'status': 'rejected'}),
                headers: {'Content-Type': 'application/json'},
              );
            }
            if (decision.trustSender && senderDeviceId != 'web-portal') {
              await _trustedDevices.trustDevice(
                TrustedDevice(
                  deviceId: senderDeviceId,
                  alias: senderAlias,
                  platform: senderPlatform,
                  fingerprint: senderFingerprint,
                  trustedAt: DateTime.now(),
                  autoAccept: true,
                ),
              );
            }
          }
        }

        if (!await partFile.exists()) {
          await partFile.create(recursive: true);
        }
        session = _StagingSession(
          transferId: transferId,
          senderDeviceId: senderDeviceId,
          senderAlias: senderAlias,
          fileName: fileName,
          fileSize: fileSize,
          chunkSize: chunkSize,
          totalChunks: totalChunks,
          expectedSha256: expectedSha256,
          receivedChunks: <int>{},
          partFilePath: partFile.path,
          metaFilePath: metaFile.path,
          startedAt: DateTime.now(),
        );
        await metaFile.writeAsString(jsonEncode(session.toJson()), flush: true);
      }

      _sessions[transferId] = session;
      return _jsonOk({
        'transferId': transferId,
        'status': 'accepted',
        'chunkSize': session.chunkSize,
        'receivedChunks': session.receivedChunks.toList()..sort(),
      });
    } catch (e) {
      return _jsonError(400, 'Transfer init failed: $e');
    }
  }

  Future<Response> _handleTransferChunk(
    Request request,
    String id,
    String indexStr,
  ) async {
    if (!_validTransferIdPattern.hasMatch(id)) {
      return _jsonError(400, 'Invalid transfer ID');
    }
    if (_completingIds.contains(id)) {
      return _jsonError(409, 'Transfer is already completing');
    }
    final index = int.tryParse(indexStr);
    if (index == null || index < 0) {
      return _jsonError(400, 'Invalid chunk index');
    }

    var session = _sessions[id];
    if (session == null) {
      final stagingDir =
          _stagingDirOverride ?? await _smartInbox.getStagingDirectory();
      final metaFile = File(p.join(stagingDir.path, '$id.meta.json'));
      if (!p.isWithin(stagingDir.path, metaFile.path)) {
        return _jsonError(400, 'Invalid transfer ID');
      }
      session = _StagingSession.fromFile(metaFile);
      if (session != null) _sessions[id] = session;
    }
    if (session == null) {
      return _jsonError(404, 'Transfer session not found');
    }
    if (index >= session.totalChunks) {
      return _jsonError(400, 'Chunk index out of bounds');
    }

    final maxAllowedBytes = math.max(session.chunkSize, _minChunkSize);
    final builder = BytesBuilder(copy: false);
    await for (final part in request.read()) {
      builder.add(part);
      if (builder.length > maxAllowedBytes) {
        return _jsonError(413, 'Chunk exceeds allowed chunkSize');
      }
    }
    final bytes = builder.takeBytes();

    final expectedChunkHash = request.headers['x-chunk-sha256'];
    if (expectedChunkHash != null && expectedChunkHash.isNotEmpty) {
      final actualHash = sha256.convert(bytes).toString();
      if (actualHash != expectedChunkHash) {
        return _jsonError(400, 'Chunk SHA-256 mismatch at index $index');
      }
    }

    await session.writeChunkAt(index * session.chunkSize, bytes);

    final isNewChunk = session.receivedChunks.add(index);
    if (isNewChunk) {
      session.bytesWritten = math.min(
        session.fileSize,
        session.bytesWritten + bytes.length,
      );
    }

    final now = DateTime.now();
    final isFinalChunk = session.receivedChunks.length >= session.totalChunks;

    if (isFinalChunk ||
        now.difference(session.lastMetaFlush) >=
            AppConstants.metaFlushInterval) {
      session.lastMetaFlush = now;
      await session.writeMetaSnapshot();
    }

    if (isFinalChunk ||
        now.difference(session.lastProgressEmit) >=
            AppConstants.progressEmitInterval) {
      session.lastProgressEmit = now;
      final elapsedSec = math.max(
        0.05,
        now.difference(session.startedAt).inMilliseconds / 1000.0,
      );
      final speed = session.bytesWritten / elapsedSec;

      _emitTransfer(
        TransferTask(
          transferId: session.transferId,
          direction: TransferDirection.receive,
          fileName: session.fileName,
          fileSize: session.fileSize,
          bytesTransferred: session.bytesWritten,
          totalChunks: session.totalChunks,
          completedChunks: session.receivedChunks.length,
          speedBytesPerSec: speed,
          status: TransferStatus.transferring,
          peerAlias: session.senderAlias,
          peerDeviceId: session.senderDeviceId,
        ),
      );
    }

    return _jsonOk({
      'transferId': session.transferId,
      'index': index,
      'receivedCount': session.receivedChunks.length,
    });
  }

  Future<Response> _handleTransferPause(Request request, String id) async {
    if (!_validTransferIdPattern.hasMatch(id)) {
      return _jsonError(400, 'Invalid transfer ID');
    }
    final session = _sessions[id];
    if (session == null) {
      return _jsonOk({'status': 'paused', 'transferId': id});
    }
    await session.writeMetaSnapshot();
    await session.closeFile();
    _emitTransfer(
      TransferTask(
        transferId: session.transferId,
        direction: TransferDirection.receive,
        fileName: session.fileName,
        fileSize: session.fileSize,
        bytesTransferred: session.bytesWritten,
        totalChunks: session.totalChunks,
        completedChunks: session.receivedChunks.length,
        speedBytesPerSec: 0,
        status: TransferStatus.paused,
        peerAlias: session.senderAlias,
        peerDeviceId: session.senderDeviceId,
      ),
    );
    return _jsonOk({'status': 'paused', 'transferId': id});
  }

  Future<Response> _handleTransferCancel(Request request, String id) async {
    if (!_validTransferIdPattern.hasMatch(id)) {
      return _jsonError(400, 'Invalid transfer ID');
    }
    final session = _sessions.remove(id);
    if (session != null) {
      await session.closeFile();
      try {
        final partFile = File(session.partFilePath);
        if (await partFile.exists()) await partFile.delete();
        final metaFile = File(session.metaFilePath);
        if (await metaFile.exists()) await metaFile.delete();
      } catch (_) {}
      _emitTransfer(
        TransferTask(
          transferId: session.transferId,
          direction: TransferDirection.receive,
          fileName: session.fileName,
          fileSize: session.fileSize,
          bytesTransferred: session.bytesWritten,
          totalChunks: session.totalChunks,
          completedChunks: session.receivedChunks.length,
          speedBytesPerSec: 0,
          status: TransferStatus.cancelled,
          peerAlias: session.senderAlias,
          peerDeviceId: session.senderDeviceId,
        ),
      );
    }
    return _jsonOk({'status': 'cancelled', 'transferId': id});
  }

  Future<Response> _handleTransferComplete(Request request, String id) async {
    if (!_validTransferIdPattern.hasMatch(id)) {
      return _jsonError(400, 'Invalid transfer ID');
    }
    if (!_completingIds.add(id)) {
      return _jsonError(409, 'Transfer completion already in progress');
    }
    try {
      var session = _sessions[id];
      if (session == null) {
        final stagingDir =
            _stagingDirOverride ?? await _smartInbox.getStagingDirectory();
        final metaFile = File(p.join(stagingDir.path, '$id.meta.json'));
        if (!p.isWithin(stagingDir.path, metaFile.path)) {
          return _jsonError(400, 'Invalid transfer ID');
        }
        session = _StagingSession.fromFile(metaFile);
      }
      if (session == null) {
        return _jsonError(404, 'Transfer session not found');
      }

      if (session.fileSize > 0 &&
          session.receivedChunks.length < session.totalChunks) {
        return _jsonError(
          409,
          'Missing chunks (${session.receivedChunks.length}/${session.totalChunks})',
        );
      }

      String? bodySha;
      try {
        final raw = await request.readAsString();
        if (raw.trim().isNotEmpty) {
          final json = jsonDecode(raw) as Map<String, dynamic>;
          bodySha = json['sha256'] as String?;
        }
      } catch (_) {
        // Optional body.
      }

      await session.closeFile();

      final expectedSha = bodySha ?? session.expectedSha256;
      final partFile = File(session.partFilePath);
      if (!await partFile.exists()) {
        return _jsonError(500, 'Staged file missing');
      }

      if (expectedSha != null && expectedSha.isNotEmpty) {
        final actualSha = await _hashFileInIsolate(partFile.path);
        if (actualSha != expectedSha) {
          return _jsonError(422, 'Full file SHA-256 verification failed');
        }
      }

      final baseDir = await _smartInbox.getBaseDirectory();
      final targetFile = await _smartInbox.resolveTargetFile(
        baseDir: baseDir,
        fileName: session.fileName,
        autoSort: _smartInbox.autoSort,
      );

      try {
        await partFile.rename(targetFile.path);
      } on FileSystemException {
        await partFile.copy(targetFile.path);
        await partFile.delete();
      }

      final metaFile = File(session.metaFilePath);
      if (await metaFile.exists()) {
        await metaFile.delete();
      }
      _sessions.remove(id);

      if (Platform.isAndroid) {
        final categoryEnum = _smartInbox.categorizeFileName(targetFile.path);
        final category = categoryEnum.folderName.toLowerCase();
        final isGalleryMedia = category == 'pictures' ||
            category == 'videos' ||
            category == 'audio';
        if (isGalleryMedia || _smartInbox.isAppPrivateAndroidPath(targetFile.path)) {
          final mime = _resolveMediaMimeType(targetFile.path, category);
          Future<void> exportFuture() async {
            try {
              await _apkManager.exportToPublicStorage(
                sourcePath: targetFile.path,
                fileName: p.basename(targetFile.path),
                mimeType: mime,
                category: category,
              );
            } catch (_) {
              // Best-effort MediaStore export; file is already saved in Smart Inbox.
            }
          }

          if (session.fileSize <= 25 * 1024 * 1024) {
            await exportFuture();
          } else {
            unawaited(exportFuture());
          }
        }
      }

      final completedTask = TransferTask(
        transferId: session.transferId,
        direction: TransferDirection.receive,
        fileName: session.fileName,
        fileSize: session.fileSize,
        bytesTransferred: session.fileSize,
        totalChunks: session.totalChunks,
        completedChunks: session.totalChunks,
        speedBytesPerSec: 0,
        status: TransferStatus.completed,
        peerAlias: session.senderAlias,
        peerDeviceId: session.senderDeviceId,
        savedFilePath: targetFile.path,
        sha256: expectedSha,
      );
      _emitTransfer(completedTask);
      onTransferCompleted?.call(targetFile.path);

      return _jsonOk({
        'status': 'completed',
        'fileName': p.basename(targetFile.path),
        'savedPath': targetFile.path,
        if (expectedSha != null && expectedSha.isNotEmpty) 'sha256': expectedSha,
      });
    } finally {
      _completingIds.remove(id);
    }
  }

  static String _resolveMediaMimeType(String filePath, String category) {
    final ext = p.extension(filePath).toLowerCase();
    const explicit = <String, String>{
      '.heic': 'image/heic',
      '.heif': 'image/heif',
      '.webp': 'image/webp',
      '.avif': 'image/avif',
      '.mkv': 'video/x-matroska',
      '.m4v': 'video/x-m4v',
      '.avi': 'video/x-msvideo',
      '.flac': 'audio/flac',
      '.opus': 'audio/opus',
      '.m4a': 'audio/mp4',
    };
    if (explicit.containsKey(ext)) return explicit[ext]!;
    final detected = lookupMimeType(filePath);
    if (detected != null && detected.isNotEmpty) return detected;
    return switch (category) {
      'pictures' => 'image/jpeg',
      'videos' => 'video/mp4',
      'audio' => 'audio/mpeg',
      _ => 'application/octet-stream',
    };
  }

  Response _handlePortalSharedList(Request request) {
    if (!_portalEnabled) return _jsonError(403, 'Web Portal disabled');
    if (!_isPortalAuthorized(request)) return _jsonError(401, 'PIN required');

    return _jsonOk({
      'items': _portalShares.items.map((e) => e.toJson()).toList(),
    });
  }

  Future<Response> _handlePortalDownload(Request request, String id) async {
    if (!_portalEnabled) return _jsonError(403, 'Web Portal disabled');
    if (!_isPortalAuthorized(request)) return _jsonError(401, 'PIN required');

    final item = _portalShares.findById(id);
    if (item == null) return _jsonError(404, 'Shared file not found');
    final file = File(item.path);
    if (!await file.exists()) return _jsonError(404, 'File missing on disk');

    return _serveFileWithRange(request, file, item.name, item.mimeType);
  }

  Future<Response> _handleGalleryList(Request request) async {
    if (!_isPortalAuthorized(request)) return _jsonError(401, 'PIN required');
    final items = await _galleryScanner.scanPhotos();
    return _jsonOk({
      'items': items.map((e) => e.toJson()).toList(),
    });
  }

  Future<Response> _handleGalleryThumb(Request request, String id) async {
    if (!_isPortalAuthorized(request)) return _jsonError(401, 'PIN required');
    var item = _galleryScanner.findById(id);
    if (item == null) {
      await _galleryScanner.scanPhotos();
      item = _galleryScanner.findById(id);
    }
    if (item == null) return _jsonError(404, 'Media item not found');
    final file = File(item.path);
    if (!await file.exists()) return _jsonError(404, 'File missing');

    final thumbBytes = await _imageCompressor.generateThumbnail(file);
    return Response.ok(
      thumbBytes,
      headers: {
        'Content-Type': 'image/jpeg',
        'Cache-Control': 'public, max-age=3600',
      },
    );
  }

  Future<Response> _handleGalleryDownload(Request request, String id) async {
    if (!_isPortalAuthorized(request)) return _jsonError(401, 'PIN required');
    var item = _galleryScanner.findById(id);
    if (item == null) {
      await _galleryScanner.scanPhotos();
      item = _galleryScanner.findById(id);
    }
    if (item == null) return _jsonError(404, 'Media item not found');
    final file = File(item.path);
    if (!await file.exists()) return _jsonError(404, 'File missing');

    final mode = CompressMode.fromApiValue(request.url.queryParameters['mode']);
    if (mode == CompressMode.original) {
      return _serveFileWithRange(request, file, item.name, item.mimeType);
    }

    final compressed = await _imageCompressor.compressFile(file, mode);
    final downloadName = '${p.basenameWithoutExtension(item.name)}.jpg';
    return Response.ok(
      compressed,
      headers: {
        'Content-Type': 'image/jpeg',
        'Content-Length': compressed.length.toString(),
        'Content-Disposition':
            'attachment; filename="${Uri.encodeComponent(downloadName)}"',
      },
    );
  }

  Future<Response> _handleAppsList(Request request) async {
    if (!_isPortalAuthorized(request)) return _jsonError(401, 'PIN required');
    if (!_apkManager.isSupportedPlatform) {
      return _jsonOk({'supported': false, 'items': const []});
    }
    final includeSystem = request.url.queryParameters['system'] == 'true';
    final apps = await _apkManager.listInstalledApps(includeSystem: includeSystem);
    return _jsonOk({
      'supported': true,
      'items': apps.map((a) => a.toApiJson()).toList(),
    });
  }

  Future<Response> _handleAppIcon(Request request, String pkg) async {
    if (!_isPortalAuthorized(request)) return _jsonError(401, 'PIN required');
    final bytes = await _apkManager.getAppIcon(Uri.decodeComponent(pkg));
    if (bytes == null || bytes.isEmpty) {
      return _jsonError(404, 'App icon not found');
    }
    return Response.ok(
      bytes,
      headers: {
        'Content-Type': 'image/png',
        'Cache-Control': 'public, max-age=86400',
      },
    );
  }

  Future<Response> _handleAppDownload(Request request, String pkg) async {
    if (!_isPortalAuthorized(request)) return _jsonError(401, 'PIN required');
    if (!_apkManager.isSupportedPlatform) {
      return _jsonError(400, 'APK extraction is only supported on Android');
    }

    final decodedPkg = Uri.decodeComponent(pkg);
    var app = _apkManager.findByPackage(decodedPkg);
    if (app == null) {
      await _apkManager.listInstalledApps(includeSystem: true);
      app = _apkManager.findByPackage(decodedPkg);
    }
    if (app == null) {
      return _jsonError(404, 'App not found: $decodedPkg');
    }

    final packedFile = await _apkPacker.packApp(app);
    return _serveFileWithRange(
      request,
      packedFile,
      app.exportFileName,
      app.isSplitApk
          ? 'application/zip'
          : 'application/vnd.android.package-archive',
    );
  }

  Future<Response> _serveFileWithRange(
    Request request,
    File file,
    String downloadName,
    String mimeType,
  ) async {
    final totalLength = await file.length();
    final rangeHeader = request.headers['range'];
    final encodedName = Uri.encodeComponent(downloadName);

    if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
      if (totalLength == 0) {
        return Response(
          416,
          headers: {'Content-Range': 'bytes */0'},
        );
      }
      final spec = rangeHeader.substring(6).split('-');
      int start;
      int end;
      if (spec.length == 2 && spec[0].isEmpty && spec[1].isNotEmpty) {
        // RFC 9110 suffix range: bytes=-500
        final suffix = int.tryParse(spec[1]);
        if (suffix == null || suffix <= 0) {
          return Response(
            416,
            headers: {'Content-Range': 'bytes */$totalLength'},
          );
        }
        start = math.max(0, totalLength - suffix);
        end = totalLength - 1;
      } else {
        final parsedStart = int.tryParse(spec[0]);
        final parsedEnd = (spec.length > 1 && spec[1].isNotEmpty)
            ? int.tryParse(spec[1])
            : (totalLength - 1);
        if (parsedStart == null || parsedEnd == null || parsedStart < 0) {
          return Response(
            416,
            headers: {'Content-Range': 'bytes */$totalLength'},
          );
        }
        start = parsedStart;
        end = parsedEnd;
      }

      if (start < 0 || start >= totalLength || start > end) {
        return Response(
          416,
          headers: {'Content-Range': 'bytes */$totalLength'},
        );
      }

      final clampedEnd = math.min(end, totalLength - 1);
      final contentLength = clampedEnd - start + 1;
      return Response(
        206,
        body: file.openRead(start, clampedEnd + 1),
        headers: {
          'Content-Type': mimeType,
          'Content-Length': contentLength.toString(),
          'Content-Range': 'bytes $start-$clampedEnd/$totalLength',
          'Accept-Ranges': 'bytes',
          'Content-Disposition': 'attachment; filename="$encodedName"',
        },
      );
    }

    return Response.ok(
      file.openRead(),
      headers: {
        'Content-Type': mimeType,
        'Content-Length': totalLength.toString(),
        'Accept-Ranges': 'bytes',
        'Content-Disposition': 'attachment; filename="$encodedName"',
      },
    );
  }

  void _emitTransfer(TransferTask task) {
    if (!_transferUpdates.isClosed) {
      _transferUpdates.add(task);
    }
    _broadcastWs({'type': 'transfer_update', 'task': task.toJson()});
  }

  void _broadcastWs(Map<String, dynamic> event) {
    if (_wsClients.isEmpty) return;
    final payload = jsonEncode(event);
    for (final client in List<WebSocketChannel>.from(_wsClients)) {
      try {
        client.sink.add(payload);
      } catch (_) {
        _wsClients.remove(client);
      }
    }
  }

  static Future<String> _hashFileInIsolate(String filePath) {
    return Isolate.run(() async {
      final digest = await sha256.bind(File(filePath).openRead()).first;
      return digest.toString();
    });
  }

  Response _jsonOk(Map<String, dynamic> data) {
    return Response.ok(
      jsonEncode(data),
      headers: {'Content-Type': 'application/json; charset=utf-8'},
    );
  }

  Response _jsonError(int status, String message) {
    return Response(
      status,
      body: jsonEncode({'error': message}),
      headers: {'Content-Type': 'application/json; charset=utf-8'},
    );
  }
}
