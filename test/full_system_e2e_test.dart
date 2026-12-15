import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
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

/// Writes a deterministic binary file of [sizeBytes] using a 1 MB reusable
/// buffer to avoid excessive heap allocation on large benchmark payloads.
Future<void> _writeDeterministicFile(
  File file,
  int sizeBytes, {
  int seed = 1,
}) async {
  const blockSize = 1024 * 1024;
  final block = Uint8List(blockSize);
  final sink = file.openWrite();
  var written = 0;
  var blockIndex = 0;

  try {
    while (written < sizeBytes) {
      final toWrite = math.min(blockSize, sizeBytes - written);
      for (var i = 0; i < toWrite; i += 256) {
        block[i] = (seed + blockIndex + (i >> 8)) & 0xFF;
        if (i + 1 < toWrite) {
          block[i + 1] = ((blockIndex * 31 + seed) ^ (i & 0xFF)) & 0xFF;
        }
      }
      if (toWrite == blockSize) {
        sink.add(Uint8List.fromList(block));
      } else {
        sink.add(Uint8List.sublistView(block, 0, toWrite));
      }
      written += toWrite;
      blockIndex++;
    }
    await sink.flush();
  } finally {
    await sink.close();
  }
}

Future<String> _streamSha256(File file) async {
  final digest = await sha256.bind(file.openRead()).first;
  return digest.toString();
}

void main() {
  late Directory tempDir;
  late Directory inboxDir;
  late SharedPreferences prefs;
  late DeviceIdentityService identity;
  late SmartInboxRouter inboxRouter;
  late TrustedDevicesRepository trustedDevices;
  late PortalShareRegistry portalShares;
  late GalleryScannerService galleryScanner;
  late ImageCompressorService imageCompressor;
  late MovexLocalServer server;
  late int port;
  late String baseUrl;
  late PeerDevice localPeer;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('movex_full_e2e_');
    inboxDir = Directory(p.join(tempDir.path, 'inbox'));
    await inboxDir.create(recursive: true);

    SharedPreferences.setMockInitialValues({
      'movex_inbox_base_dir': inboxDir.path,
      'movex_inbox_auto_sort': true,
    });
    prefs = await SharedPreferences.getInstance();
    identity = DeviceIdentityService(prefs);
    await identity.init();

    inboxRouter = SmartInboxRouter(prefs);
    trustedDevices = TrustedDevicesRepository(prefs);
    portalShares = PortalShareRegistry();
    galleryScanner = GalleryScannerService(prefs, inboxRouter);
    imageCompressor = ImageCompressorService();
    final apkManager = ApkManagerService();
    final apkPacker = ApkPackerService();

    server = MovexLocalServer(
      identity: identity,
      smartInbox: inboxRouter,
      trustedDevices: trustedDevices,
      portalShares: portalShares,
      galleryScanner: galleryScanner,
      imageCompressor: imageCompressor,
      apkManager: apkManager,
      apkPacker: apkPacker,
      portalHtmlOverride: '<html><body>Movex Full E2E Portal</body></html>',
      stagingDirOverride: Directory(p.join(tempDir.path, 'staging')),
    );
    // Default to auto-accept; individual tests override when testing approval.
    server.onIncomingTransferRequest = (_) async =>
        const IncomingTransferDecision(accepted: true);

    port = await server.start(
      bindAddress: InternetAddress.loopbackIPv4,
      preferredPort: 0,
    );
    baseUrl = 'http://127.0.0.1:$port';
    localPeer = PeerDevice(
      deviceId: identity.deviceId,
      alias: identity.deviceAlias,
      platform: identity.platformName,
      ipAddress: '127.0.0.1',
      httpPort: port,
      fingerprint: identity.fingerprint,
      portalEnabled: true,
      lastSeen: DateTime.now(),
    );
  });

  tearDown(() async {
    await server.dispose();
    await trustedDevices.dispose();
    await portalShares.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  // =========================================================================
  // STAGE 1: Identity, Server Info & Trusted Devices
  // =========================================================================
  group('Stage 1: Identity, Server Info & Trusted Devices', () {
    test('/api/v1/info exposes device identity and reflects alias updates',
        () async {
      await identity.setDeviceAlias('Movex Lab Bench');

      final resp = await http.get(Uri.parse('$baseUrl/api/v1/info'));
      expect(resp.statusCode, 200);

      final info = jsonDecode(resp.body) as Map<String, dynamic>;
      expect(info['protocol'], AppConstants.protocolVersion);
      expect(info['deviceId'], identity.deviceId);
      expect(info['alias'], 'Movex Lab Bench');
      expect(info['platform'], identity.platformName);
      expect(info['fingerprint'], identity.fingerprint);
      expect(info['httpPort'], port);
      expect(info['portalEnabled'], isTrue);
      expect(info['pinRequired'], isFalse);
      expect(info['apkSupported'], isA<bool>());
    });

    test(
        'untrusted sender decline returns 403; trustSender persists and auto-accepts future transfers',
        () async {
      const untrustedId = 'peer-untrusted-001';
      const trustedId = 'peer-trusted-002';
      var promptCalls = 0;

      // 1) Decline untrusted sender -> 403
      server.onIncomingTransferRequest = (req) async {
        promptCalls++;
        expect(req.senderDeviceId, untrustedId);
        return const IncomingTransferDecision(accepted: false);
      };

      final declinedResp = await http.post(
        Uri.parse('$baseUrl/api/v1/transfers/init'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'transferId': 'stage1_decline_01',
          'senderDeviceId': untrustedId,
          'senderAlias': 'Stranger Phone',
          'senderPlatform': 'android',
          'senderFingerprint': 'AAAA-BBBB',
          'fileName': 'note.txt',
          'fileSize': 128,
        }),
      );
      expect(declinedResp.statusCode, 403);
      expect(jsonDecode(declinedResp.body)['status'], 'rejected');
      expect(promptCalls, 1);
      expect(trustedDevices.isTrusted(untrustedId), isFalse);

      // 2) Accept with trustSender: true -> persists in SharedPreferences
      promptCalls = 0;
      server.onIncomingTransferRequest = (req) async {
        promptCalls++;
        expect(req.senderDeviceId, trustedId);
        return const IncomingTransferDecision(
          accepted: true,
          trustSender: true,
        );
      };

      final acceptTrustResp = await http.post(
        Uri.parse('$baseUrl/api/v1/transfers/init'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'transferId': 'stage1_trust_01',
          'senderDeviceId': trustedId,
          'senderAlias': 'Trusted Laptop',
          'senderPlatform': 'windows',
          'senderFingerprint': '1111-2222',
          'fileName': 'doc.pdf',
          'fileSize': 1024,
        }),
      );
      expect(acceptTrustResp.statusCode, 200);
      expect(promptCalls, 1);
      expect(trustedDevices.isTrusted(trustedId), isTrue);

      // Verify persistence across repository re-instantiation on same prefs
      final reloadedRepo = TrustedDevicesRepository(prefs);
      expect(reloadedRepo.isTrusted(trustedId), isTrue);
      expect(
        reloadedRepo.getAll().any((d) => d.deviceId == trustedId),
        isTrue,
      );
      await reloadedRepo.dispose();

      // 3) Next transfer from trustedId auto-accepts WITHOUT triggering prompt
      promptCalls = 0;
      server.onIncomingTransferRequest = (_) async {
        promptCalls++;
        return const IncomingTransferDecision(accepted: false);
      };

      final autoAcceptResp = await http.post(
        Uri.parse('$baseUrl/api/v1/transfers/init'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'transferId': 'stage1_trust_02',
          'senderDeviceId': trustedId,
          'senderAlias': 'Trusted Laptop',
          'senderPlatform': 'windows',
          'senderFingerprint': '1111-2222',
          'fileName': 'doc2.pdf',
          'fileSize': 2048,
        }),
      );
      expect(autoAcceptResp.statusCode, 200);
      expect(promptCalls, 0);

      // 4) Disabling autoAccept restores prompt enforcement
      await trustedDevices.setAutoAccept(trustedId, false);
      expect(trustedDevices.isTrusted(trustedId), isFalse);

      final rePromptResp = await http.post(
        Uri.parse('$baseUrl/api/v1/transfers/init'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'transferId': 'stage1_trust_03',
          'senderDeviceId': trustedId,
          'senderAlias': 'Trusted Laptop',
          'senderPlatform': 'windows',
          'senderFingerprint': '1111-2222',
          'fileName': 'doc3.pdf',
          'fileSize': 512,
        }),
      );
      expect(rePromptResp.statusCode, 403);
      expect(promptCalls, 1);
    });
  });

  // =========================================================================
  // STAGE 2: Zero-Install Web Portal & PIN Auth
  // =========================================================================
  group('Stage 2: Zero-Install Web Portal & PIN Auth', () {
    test(
        'PIN disabled vs enabled auth flow, shared list, full & Range 206 downloads, and path traversal sanitization',
        () async {
      // Prepare a shared file (16 KB deterministic bytes)
      final sharedPayload = Uint8List.fromList(
        List<int>.generate(16384, (i) => (i * 7 + 13) & 0xFF),
      );
      final sharedFile = File(p.join(tempDir.path, 'portal_manual.bin'));
      await sharedFile.writeAsBytes(sharedPayload, flush: true);
      await portalShares.addFiles([sharedFile]);
      final sharedId = portalShares.items.single.id;

      // 1) Portal disabled -> 403
      server.configurePortal(portalEnabled: false);
      expect((await http.get(Uri.parse('$baseUrl/'))).statusCode, 403);
      expect(
        (await http.get(Uri.parse('$baseUrl/api/v1/portal/shared'))).statusCode,
        403,
      );

      // 2) Portal enabled, PIN disabled -> 200 without token
      server.configurePortal(portalEnabled: true, pinRequired: false);
      final htmlResp = await http.get(Uri.parse('$baseUrl/'));
      expect(htmlResp.statusCode, 200);
      expect(htmlResp.body, contains('Movex Full E2E Portal'));

      final openListResp =
          await http.get(Uri.parse('$baseUrl/api/v1/portal/shared'));
      expect(openListResp.statusCode, 200);

      // 3) PIN enabled -> 401 without token
      server.configurePortal(
        portalEnabled: true,
        pinRequired: true,
        pin: '7391',
      );
      expect(
        (await http.get(Uri.parse('$baseUrl/api/v1/portal/shared'))).statusCode,
        401,
      );
      expect(
        (await http.get(Uri.parse('$baseUrl/api/v1/portal/download/$sharedId')))
            .statusCode,
        401,
      );

      // Wrong PIN -> 401
      final badPinResp = await http.post(
        Uri.parse('$baseUrl/api/v1/auth/verify'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'pin': '0000'}),
      );
      expect(badPinResp.statusCode, 401);
      expect(jsonDecode(badPinResp.body)['verified'], isFalse);

      // Correct PIN -> 200 + token
      final goodPinResp = await http.post(
        Uri.parse('$baseUrl/api/v1/auth/verify'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'pin': '7391'}),
      );
      expect(goodPinResp.statusCode, 200);
      final authJson = jsonDecode(goodPinResp.body) as Map<String, dynamic>;
      expect(authJson['verified'], isTrue);
      final token = authJson['token'] as String;
      expect(token, isNotEmpty);

      // 4) Authorized /api/v1/portal/shared
      final listResp = await http.get(
        Uri.parse('$baseUrl/api/v1/portal/shared'),
        headers: {'X-Movex-Token': token},
      );
      expect(listResp.statusCode, 200);
      final items = (jsonDecode(listResp.body)['items'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(items.length, 1);
      expect(items.first['id'], sharedId);
      expect(items.first['name'], 'portal_manual.bin');
      expect(items.first['sizeBytes'], sharedPayload.length);

      // 5) Full download via token header
      final fullDownload = await http.get(
        Uri.parse('$baseUrl/api/v1/portal/download/$sharedId'),
        headers: {'X-Movex-Token': token},
      );
      expect(fullDownload.statusCode, 200);
      expect(fullDownload.headers['accept-ranges'], 'bytes');
      expect(fullDownload.bodyBytes, equals(sharedPayload));

      // 6) Partial content HTTP Range 206 via query token
      final rangeResp = await http.get(
        Uri.parse('$baseUrl/api/v1/portal/download/$sharedId?token=$token'),
        headers: {'Range': 'bytes=1000-2999'},
      );
      expect(rangeResp.statusCode, 206);
      expect(
        rangeResp.headers['content-range'],
        'bytes 1000-2999/${sharedPayload.length}',
      );
      expect(rangeResp.headers['content-length'], '2000');
      expect(rangeResp.bodyBytes, equals(sharedPayload.sublist(1000, 3000)));

      // Out-of-bounds Range -> 416
      final invalidRangeResp = await http.get(
        Uri.parse('$baseUrl/api/v1/portal/download/$sharedId'),
        headers: {
          'X-Movex-Token': token,
          'Range': 'bytes=99999-100500',
        },
      );
      expect(invalidRangeResp.statusCode, 416);

      // 7) Path traversal sanitization (unit + live transfer endpoint)
      expect(
        SmartInboxRouter.sanitizeFileName('../../etc/passwd'),
        'passwd',
      );
      expect(
        SmartInboxRouter.sanitizeFileName(r'..\..\Windows\System32\evil.exe'),
        'evil.exe',
      );
      expect(
        SmartInboxRouter.sanitizeFileName('   '),
        'movex_file',
      );

      final traversalBytes = utf8.encode('safe payload');
      final traversalSha = sha256.convert(traversalBytes).toString();
      const traversalId = 'stage2_traversal_01';

      final initTrav = await http.post(
        Uri.parse('$baseUrl/api/v1/transfers/init'),
        headers: {
          'Content-Type': 'application/json',
          'X-Movex-Token': token,
        },
        body: jsonEncode({
          'transferId': traversalId,
          'senderDeviceId': 'web-portal',
          'fileName': '../../../escaped_secret.txt',
          'fileSize': traversalBytes.length,
          'chunkSize': AppConstants.chunkSizeBytes,
          'totalChunks': 1,
          'sha256': traversalSha,
        }),
      );
      expect(initTrav.statusCode, 200);

      final putTrav = await http.put(
        Uri.parse('$baseUrl/api/v1/transfers/$traversalId/chunks/0'),
        headers: {
          'Content-Type': 'application/octet-stream',
          'X-Chunk-Sha256': traversalSha,
        },
        body: traversalBytes,
      );
      expect(putTrav.statusCode, 200);

      final completeTrav = await http.post(
        Uri.parse('$baseUrl/api/v1/transfers/$traversalId/complete'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'sha256': traversalSha}),
      );
      expect(completeTrav.statusCode, 200);
      final savedPath =
          (jsonDecode(completeTrav.body) as Map<String, dynamic>)['savedPath']
              as String;
      expect(p.isWithin(inboxDir.path, savedPath), isTrue);
      expect(p.basename(savedPath), 'escaped_secret.txt');
      expect(await File(savedPath).readAsBytes(), equals(traversalBytes));
    });
  });

  // =========================================================================
  // STAGE 3: Resumable Transfer, Pause/Resume & Tamper Rejection
  // =========================================================================
  group('Stage 3: Resumable Transfer, Pause/Resume & Tamper Rejection', () {
    test('corrupted chunk SHA-256 returns 400 and missing chunks on /complete returns 409',
        () async {
      const fileSize = 2621440; // 2.5 MB -> 3 chunks (1MB, 1MB, 0.5MB)
      final rng = math.Random(101);
      final payload = Uint8List.fromList(
        List<int>.generate(fileSize, (_) => rng.nextInt(256)),
      );
      final fullSha = sha256.convert(payload).toString();
      const transferId = 'stage3_tamper_01';

      final initResp = await http.post(
        Uri.parse('$baseUrl/api/v1/transfers/init'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'transferId': transferId,
          'senderDeviceId': 'sender-stage3',
          'senderAlias': 'Stage3 Sender',
          'senderPlatform': 'windows',
          'fileName': 'tamper_check.bin',
          'fileSize': fileSize,
          'chunkSize': AppConstants.chunkSizeBytes,
          'totalChunks': 3,
          'sha256': fullSha,
        }),
      );
      expect(initResp.statusCode, 200);

      // 1) Corrupted chunk SHA-256 -> 400
      final chunk0 = payload.sublist(0, AppConstants.chunkSizeBytes);
      final badChunkResp = await http.put(
        Uri.parse('$baseUrl/api/v1/transfers/$transferId/chunks/0'),
        headers: {
          'Content-Type': 'application/octet-stream',
          'X-Chunk-Sha256':
              '0000000000000000000000000000000000000000000000000000000000000000',
        },
        body: chunk0,
      );
      expect(badChunkResp.statusCode, 400);

      // 2) Upload valid chunk 0 only, then call /complete -> 409 Missing chunks
      final goodChunk0Resp = await http.put(
        Uri.parse('$baseUrl/api/v1/transfers/$transferId/chunks/0'),
        headers: {
          'Content-Type': 'application/octet-stream',
          'X-Chunk-Sha256': sha256.convert(chunk0).toString(),
        },
        body: chunk0,
      );
      expect(goodChunk0Resp.statusCode, 200);

      final earlyCompleteResp = await http.post(
        Uri.parse('$baseUrl/api/v1/transfers/$transferId/complete'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'sha256': fullSha}),
      );
      expect(earlyCompleteResp.statusCode, 409);
      expect(
        (jsonDecode(earlyCompleteResp.body)['error'] as String),
        contains('Missing chunks'),
      );
    });

    test(
        'pause and resume via LanHttpTransport completes cleanly with exact byte integrity',
        () async {
      // 10 MB file -> 10 x 1 MB chunks; concurrency=1 makes pause deterministic.
      const fileSize = 10 * 1024 * 1024;
      final sourceFile = File(p.join(tempDir.path, 'pause_resume_video.mp4'));
      await _writeDeterministicFile(sourceFile, fileSize, seed: 33);
      final expectedSha = await _streamSha256(sourceFile);

      final transport = LanHttpTransport(
        identity: identity,
        backgroundService: BackgroundTransferService(),
        verifySha256: true,
        concurrency: 1,
      );
      const transferId = 'stage3_pause_resume_01';
      var pausedTriggered = false;

      // Phase 1: Start transfer and pause after first progress callback.
      await expectLater(
        () => transport.sendFile(
          transferId: transferId,
          file: sourceFile,
          fileName: 'pause_resume_video.mp4',
          peer: localPeer,
          onProgress: (progress) {
            if (!pausedTriggered && progress.completedChunks >= 1) {
              pausedTriggered = true;
              unawaited(transport.pauseTransfer(transferId));
            }
          },
        ),
        throwsA(isA<TransferPausedException>()),
      );
      expect(pausedTriggered, isTrue);

      // Phase 2: Verify server checkpoint has partial receivedChunks (< 10).
      final probeInit = await http.post(
        Uri.parse('$baseUrl/api/v1/transfers/init'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'transferId': transferId,
          'senderDeviceId': identity.deviceId,
          'fileName': 'pause_resume_video.mp4',
          'fileSize': fileSize,
          'chunkSize': AppConstants.chunkSizeBytes,
          'totalChunks': 10,
          'sha256': expectedSha,
        }),
      );
      expect(probeInit.statusCode, 200);
      final receivedBeforeResume =
          (jsonDecode(probeInit.body)['receivedChunks'] as List<dynamic>)
              .cast<int>();
      expect(receivedBeforeResume, isNotEmpty);
      expect(receivedBeforeResume.length, lessThan(10));

      // Phase 3: Resume via LanHttpTransport and verify full integrity.
      final result = await transport.sendFile(
        transferId: transferId,
        file: sourceFile,
        fileName: 'pause_resume_video.mp4',
        peer: localPeer,
      );

      expect(result.sha256, expectedSha);
      expect(result.savedPath, isNotNull);
      final savedFile = File(result.savedPath!);
      expect(await savedFile.exists(), isTrue);
      expect(await savedFile.length(), fileSize);
      expect(await _streamSha256(savedFile), expectedSha);
    });
  });

  // =========================================================================
  // STAGE 4: Concurrent Multi-File Stress Test
  // =========================================================================
  group('Stage 4: Concurrent Multi-File Stress Test', () {
    test(
        'simultaneously sends 32 MB .mp4 + .jpg/.pdf/.apk with exact integrity, Smart Inbox sorting, and (1) collision renaming',
        () async {
      final videoFile = File(p.join(tempDir.path, 'stress_clip.mp4'));
      final photoFile = File(p.join(tempDir.path, 'stress_shot.jpg'));
      final docFile = File(p.join(tempDir.path, 'stress_report.pdf'));
      final apkFile = File(p.join(tempDir.path, 'stress_app.apk'));

      await _writeDeterministicFile(videoFile, 32 * 1024 * 1024, seed: 41);
      await _writeDeterministicFile(photoFile, 512 * 1024, seed: 42);
      await _writeDeterministicFile(docFile, 256 * 1024, seed: 43);
      await _writeDeterministicFile(apkFile, 1024 * 1024, seed: 44);

      final expectedHashes = await Future.wait([
        _streamSha256(videoFile),
        _streamSha256(photoFile),
        _streamSha256(docFile),
        _streamSha256(apkFile),
      ]);

      final transport = LanHttpTransport(
        identity: identity,
        backgroundService: BackgroundTransferService(),
      );

      // Fire all 4 transfers concurrently against MovexLocalServer
      final results = await Future.wait([
        transport.sendFile(
          transferId: 'stage4_video_01',
          file: videoFile,
          fileName: 'stress_clip.mp4',
          peer: localPeer,
        ),
        transport.sendFile(
          transferId: 'stage4_photo_01',
          file: photoFile,
          fileName: 'stress_shot.jpg',
          peer: localPeer,
        ),
        transport.sendFile(
          transferId: 'stage4_doc_01',
          file: docFile,
          fileName: 'stress_report.pdf',
          peer: localPeer,
        ),
        transport.sendFile(
          transferId: 'stage4_apk_01',
          file: apkFile,
          fileName: 'stress_app.apk',
          peer: localPeer,
        ),
      ]);

      final expectedFolders = ['Videos', 'Pictures', 'Documents', 'APKs'];
      final expectedSizes = [
        32 * 1024 * 1024,
        512 * 1024,
        256 * 1024,
        1024 * 1024,
      ];

      for (var i = 0; i < results.length; i++) {
        final savedPath = results[i].savedPath;
        expect(savedPath, isNotNull);
        final savedFile = File(savedPath!);
        expect(await savedFile.exists(), isTrue);
        expect(
          savedFile.path,
          contains(
            '${Platform.pathSeparator}${expectedFolders[i]}${Platform.pathSeparator}',
          ),
        );
        expect(await savedFile.length(), expectedSizes[i]);
        expect(await _streamSha256(savedFile), expectedHashes[i]);
      }

      // Collision renaming check: re-send stress_report.pdf -> stress_report (1).pdf
      final duplicateResult = await transport.sendFile(
        transferId: 'stage4_doc_collision_02',
        file: docFile,
        fileName: 'stress_report.pdf',
        peer: localPeer,
      );
      expect(duplicateResult.savedPath, isNotNull);
      final dupFile = File(duplicateResult.savedPath!);
      expect(await dupFile.exists(), isTrue);
      expect(p.basename(dupFile.path), 'stress_report (1).pdf');
      expect(
        dupFile.path,
        contains(
          '${Platform.pathSeparator}Documents${Platform.pathSeparator}',
        ),
      );
      expect(await _streamSha256(dupFile), expectedHashes[2]);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  // =========================================================================
  // STAGE 5: Gallery Pull + Smart Compress HTTP API
  // =========================================================================
  group('Stage 5: Gallery Pull + Smart Compress HTTP API', () {
    test(
        '/api/v1/gallery lists photo and /api/v1/gallery/download supports original, balanced, and compact JPEG compression',
        () async {
      final customGalleryDir = Directory(p.join(tempDir.path, 'custom_gallery'));
      await customGalleryDir.create(recursive: true);
      await galleryScanner.addCustomFolder(customGalleryDir.path);

      // Generate a real high-res 2400x1600 synthetic image with rich gradients
      // and patterns so JPEG compression produces significant size savings.
      const width = 2400;
      const height = 1600;
      final canvas = img.Image(width: width, height: height);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final r = (x * 255) ~/ width;
          final g = (y * 255) ~/ height;
          final b = ((x ^ y) + ((x * y) >> 7)) & 0xFF;
          canvas.setPixelRgb(x, y, r, g, b);
        }
      }
      final originalPngBytes = Uint8List.fromList(img.encodePng(canvas));
      final photoFile = File(
        p.join(customGalleryDir.path, 'stage5_highres_sample.png'),
      );
      await photoFile.writeAsBytes(originalPngBytes, flush: true);

      // 1) GET /api/v1/gallery
      final galleryResp = await http.get(Uri.parse('$baseUrl/api/v1/gallery'));
      expect(galleryResp.statusCode, 200);
      final galleryItems =
          (jsonDecode(galleryResp.body)['items'] as List<dynamic>)
              .cast<Map<String, dynamic>>();
      final targetItem = galleryItems.firstWhere(
        (item) => item['name'] == 'stage5_highres_sample.png',
      );
      final photoId = targetItem['id'] as String;
      expect(targetItem['sizeBytes'], originalPngBytes.length);

      // 2) mode=original -> exact unmodified PNG bytes
      final origResp = await http.get(
        Uri.parse('$baseUrl/api/v1/gallery/download/$photoId?mode=original'),
      );
      expect(origResp.statusCode, 200);
      expect(origResp.bodyBytes.length, originalPngBytes.length);
      expect(
        sha256.convert(origResp.bodyBytes).toString(),
        sha256.convert(originalPngBytes).toString(),
      );

      // 3) mode=balanced -> valid JPEG <= 1920px and smaller than original
      final balancedResp = await http.get(
        Uri.parse('$baseUrl/api/v1/gallery/download/$photoId?mode=balanced'),
      );
      expect(balancedResp.statusCode, 200);
      expect(balancedResp.headers['content-type'], 'image/jpeg');
      final balancedBytes = balancedResp.bodyBytes;
      expect(balancedBytes.length, lessThan(originalPngBytes.length));
      // JPEG SOI magic bytes: FF D8 FF
      expect(balancedBytes.sublist(0, 3), equals([0xFF, 0xD8, 0xFF]));
      final decodedBalanced = img.decodeImage(balancedBytes);
      expect(decodedBalanced, isNotNull);
      expect(
        math.max(decodedBalanced!.width, decodedBalanced.height),
        lessThanOrEqualTo(1920),
      );

      // 4) mode=compact -> valid JPEG <= 1280px and smaller than balanced
      final compactResp = await http.get(
        Uri.parse('$baseUrl/api/v1/gallery/download/$photoId?mode=compact'),
      );
      expect(compactResp.statusCode, 200);
      expect(compactResp.headers['content-type'], 'image/jpeg');
      final compactBytes = compactResp.bodyBytes;
      expect(compactBytes.length, lessThan(balancedBytes.length));
      expect(compactBytes.length, lessThan(originalPngBytes.length));
      expect(compactBytes.sublist(0, 3), equals([0xFF, 0xD8, 0xFF]));
      final decodedCompact = img.decodeImage(compactBytes);
      expect(decodedCompact, isNotNull);
      expect(
        math.max(decodedCompact!.width, decodedCompact.height),
        lessThanOrEqualTo(1280),
      );
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  // =========================================================================
  // STAGE 6: Multi-Size Speed Benchmarks (16 MB, 64 MB, 128 MB)
  // =========================================================================
  group('Stage 6: Multi-Size Speed Benchmarks', () {
    for (final sizeMB in const [16, 64, 128]) {
      test(
          'benchmark $sizeMB MB LAN transfer throughput with SHA-256 integrity',
          () async {
        final fileSize = sizeMB * 1024 * 1024;
        final fileName = 'benchmark_${sizeMB}mb.mp4';
        final sourceFile = File(p.join(tempDir.path, fileName));
        await _writeDeterministicFile(sourceFile, fileSize, seed: sizeMB);
        final expectedSha = await _streamSha256(sourceFile);

        final transport = LanHttpTransport(
          identity: identity,
          backgroundService: BackgroundTransferService(),
        );

        final sw = Stopwatch()..start();
        final result = await transport.sendFile(
          transferId: 'stage6_bench_${sizeMB}mb',
          file: sourceFile,
          fileName: fileName,
          peer: localPeer,
        );
        sw.stop();

        expect(result.savedPath, isNotNull);
        final savedFile = File(result.savedPath!);
        expect(await savedFile.exists(), isTrue);
        expect(await savedFile.length(), fileSize);
        final actualSha = await _streamSha256(savedFile);
        expect(actualSha, expectedSha);

        final elapsedMs = sw.elapsedMilliseconds;
        final seconds = math.max(0.001, elapsedMs / 1000.0);
        final mbPerSec = sizeMB / seconds;

        // ignore: avoid_print
        print(
          'STAGE6_BENCHMARK: size=${sizeMB}MB '
          'elapsedMs=$elapsedMs '
          'throughput=${mbPerSec.toStringAsFixed(2)} MB/s '
          'sha256=VERIFIED',
        );

        // Clean up large benchmark artifacts immediately.
        if (await sourceFile.exists()) await sourceFile.delete();
        if (await savedFile.exists()) await savedFile.delete();
      }, timeout: const Timeout(Duration(minutes: 3)));
    }
  });
}
