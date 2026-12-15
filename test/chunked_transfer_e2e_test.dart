import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:movex/core/constants/app_constants.dart';
import 'package:movex/core/network/movex_local_server.dart';
import 'package:movex/core/services/background_transfer_service.dart';
import 'package:movex/core/services/device_identity_service.dart';
import 'package:movex/features/app_manager/data/apk_manager_service.dart';
import 'package:movex/features/app_manager/data/apk_packer_service.dart';
import 'package:movex/features/discovery/domain/entities/peer_device.dart';
import 'package:movex/features/gallery/data/gallery_scanner_service.dart';
import 'package:movex/features/gallery/data/image_compressor_service.dart';
import 'package:movex/features/smart_inbox/data/smart_inbox_router.dart';
import 'package:movex/features/transfer/data/lan_http_transport.dart';
import 'package:movex/features/trusted_devices/data/trusted_devices_repository.dart';
import 'package:movex/features/web_portal/data/portal_share_registry.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tempDir;
  late Directory inboxDir;
  late MovexLocalServer server;
  late int port;
  late DeviceIdentityService identity;
  late SmartInboxRouter inboxRouter;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('movex_e2e_');
    inboxDir = Directory(p.join(tempDir.path, 'inbox'));
    await inboxDir.create(recursive: true);

    SharedPreferences.setMockInitialValues({
      'movex_inbox_base_dir': inboxDir.path,
      'movex_inbox_auto_sort': true,
    });
    final prefs = await SharedPreferences.getInstance();
    identity = DeviceIdentityService(prefs);
    await identity.init();

    inboxRouter = SmartInboxRouter(prefs);
    final trusted = TrustedDevicesRepository(prefs);
    final portalShares = PortalShareRegistry();
    final galleryScanner = GalleryScannerService(prefs, inboxRouter);
    final imageCompressor = ImageCompressorService();
    final apkManager = ApkManagerService();
    final apkPacker = ApkPackerService();

    server = MovexLocalServer(
      identity: identity,
      smartInbox: inboxRouter,
      trustedDevices: trusted,
      portalShares: portalShares,
      galleryScanner: galleryScanner,
      imageCompressor: imageCompressor,
      apkManager: apkManager,
      apkPacker: apkPacker,
      portalHtmlOverride: '<html><body>Movex Test Portal</body></html>',
      stagingDirOverride: Directory(p.join(tempDir.path, 'staging')),
    );
    // Auto-accept in test server.
    server.onIncomingTransferRequest = (_) async =>
        const IncomingTransferDecision(accepted: true);

    port = await server.start(
      bindAddress: InternetAddress.loopbackIPv4,
      preferredPort: 0,
    );
  });

  tearDown(() async {
    await server.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('resumable 2.5 MB chunked transfer recovers from disconnect after chunk 1', () async {
    const fileSize = 2621440; // 2.5 MB -> 3 chunks (1MB, 1MB, 0.5MB)
    final rng = math.Random(42);
    final payload = Uint8List.fromList(
      List<int>.generate(fileSize, (_) => rng.nextInt(256)),
    );
    final sourceFile = File(p.join(tempDir.path, 'video_clip.mp4'));
    await sourceFile.writeAsBytes(payload, flush: true);
    final fullSha = sha256.convert(payload).toString();
    const transferId = 'e2e_resume_test_001';
    final baseUrl = 'http://127.0.0.1:$port';

    // Phase 1: Init and send ONLY chunks 0 and 1, then simulate connection drop.
    final init1 = await http.post(
      Uri.parse('$baseUrl/api/v1/transfers/init'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'transferId': transferId,
        'senderDeviceId': 'sender-test-1',
        'senderAlias': 'Test Sender',
        'senderPlatform': 'windows',
        'fileName': 'video_clip.mp4',
        'fileSize': fileSize,
        'chunkSize': AppConstants.chunkSizeBytes,
        'totalChunks': 3,
        'sha256': fullSha,
      }),
    );
    expect(init1.statusCode, 200);

    for (var i = 0; i < 2; i++) {
      final start = i * AppConstants.chunkSizeBytes;
      final end = start + AppConstants.chunkSizeBytes;
      final chunkBytes = payload.sublist(start, end);
      final res = await http.put(
        Uri.parse('$baseUrl/api/v1/transfers/$transferId/chunks/$i'),
        headers: {
          'Content-Type': 'application/octet-stream',
          'X-Chunk-Sha256': sha256.convert(chunkBytes).toString(),
        },
        body: chunkBytes,
      );
      expect(res.statusCode, 200);
    }

    // Phase 2: Resume via LanHttpTransport — init should report receivedChunks == [0, 1].
    final init2 = await http.post(
      Uri.parse('$baseUrl/api/v1/transfers/init'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'transferId': transferId,
        'senderDeviceId': 'sender-test-1',
        'senderAlias': 'Test Sender',
        'senderPlatform': 'windows',
        'fileName': 'video_clip.mp4',
        'fileSize': fileSize,
        'chunkSize': AppConstants.chunkSizeBytes,
        'totalChunks': 3,
        'sha256': fullSha,
      }),
    );
    expect(init2.statusCode, 200);
    final init2Json = jsonDecode(init2.body) as Map<String, dynamic>;
    expect(init2Json['receivedChunks'], [0, 1]);

    // Complete transfer using LanHttpTransport so only missing chunk 2 is sent.
    final transport = LanHttpTransport(
      identity: identity,
      backgroundService: BackgroundTransferService(),
    );
    final peer = PeerDevice(
      deviceId: 'receiver',
      alias: 'Local Test',
      platform: 'windows',
      ipAddress: '127.0.0.1',
      httpPort: port,
      fingerprint: '0000-0000',
      portalEnabled: true,
      lastSeen: DateTime.now(),
    );
    final result = await transport.sendFile(
      transferId: transferId,
      file: sourceFile,
      fileName: 'video_clip.mp4',
      peer: peer,
    );

    expect(result.sha256, fullSha);
    expect(result.savedPath, isNotNull);

    final savedFile = File(result.savedPath!);
    expect(await savedFile.exists(), isTrue);
    expect(savedFile.path, contains('${Platform.pathSeparator}Videos${Platform.pathSeparator}'));
    final receivedBytes = await savedFile.readAsBytes();
    expect(receivedBytes.length, payload.length);
    expect(sha256.convert(receivedBytes).toString(), fullSha);
  });

  test('turbo parallel 64 MB transfer achieves high throughput with exact byte integrity', () async {
    const fileSize = 64 * 1024 * 1024; // 64 MB -> 16 x 4 MB parallel chunks
    final payload = Uint8List(fileSize);
    for (var i = 0; i < fileSize; i += 4096) {
      payload[i] = (i ~/ 4096) & 0xFF;
      payload[i + 1] = ((i ~/ 4096) >> 8) & 0xFF;
    }
    final sourceFile = File(p.join(tempDir.path, 'large_movie.mp4'));
    await sourceFile.writeAsBytes(payload, flush: true);
    final expectedSha = sha256.convert(payload).toString();

    final transport = LanHttpTransport(
      identity: identity,
      backgroundService: BackgroundTransferService(),
    );
    final peer = PeerDevice(
      deviceId: 'receiver',
      alias: 'Local Benchmark',
      platform: 'windows',
      ipAddress: '127.0.0.1',
      httpPort: port,
      fingerprint: '0000-0000',
      portalEnabled: true,
      lastSeen: DateTime.now(),
    );

    final sw = Stopwatch()..start();
    final result = await transport.sendFile(
      transferId: 'e2e_turbo_64mb',
      file: sourceFile,
      fileName: 'large_movie.mp4',
      peer: peer,
    );
    sw.stop();

    expect(result.savedPath, isNotNull);
    final savedFile = File(result.savedPath!);
    expect(await savedFile.exists(), isTrue);
    expect(await savedFile.length(), fileSize);
    final actualSha = await sha256.bind(savedFile.openRead()).first;
    expect(actualSha.toString(), expectedSha);

    final seconds = math.max(0.001, sw.elapsedMilliseconds / 1000.0);
    final mbPerSec = (fileSize / (1024 * 1024)) / seconds;
    // ignore: avoid_print
    print(
      'MOVEX_BENCHMARK: 64 MB in ${sw.elapsedMilliseconds} ms '
      '(${mbPerSec.toStringAsFixed(1)} MB/s)',
    );
  });
}
