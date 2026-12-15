import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:movex/core/constants/app_constants.dart';
import 'package:movex/core/network/lan_ip_helper.dart';
import 'package:movex/core/services/device_identity_service.dart';
import 'package:movex/features/discovery/domain/entities/peer_device.dart';

/// UDP broadcast discovery service + manual IP peer verification.
class UdpDiscoveryService {
  UdpDiscoveryService(this._identity);

  final DeviceIdentityService _identity;

  final Map<String, PeerDevice> _peers = {};
  final _controller = StreamController<List<PeerDevice>>.broadcast();

  RawDatagramSocket? _socket;
  Timer? _beaconTimer;
  Timer? _pruneTimer;
  int _httpPort = AppConstants.defaultHttpPort;
  bool _portalEnabled = true;
  bool _running = false;

  Stream<List<PeerDevice>> get peersStream => _controller.stream;
  List<PeerDevice> get currentPeers => _sortedPeers();

  void updateServerState({required int httpPort, required bool portalEnabled}) {
    _httpPort = httpPort;
    _portalEnabled = portalEnabled;
    if (_running) {
      unawaited(_sendBeacon());
    }
  }

  Future<void> start({
    required int httpPort,
    bool portalEnabled = true,
  }) async {
    _httpPort = httpPort;
    _portalEnabled = portalEnabled;
    if (_running) return;
    _running = true;

    try {
      _socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        AppConstants.discoveryPort,
        reuseAddress: true,
        reusePort: !Platform.isWindows,
      );
      _socket!.broadcastEnabled = true;
      _socket!.listen(_onSocketEvent, onError: (_) {});
    } catch (_) {
      // Even if UDP port binding fails (e.g., restricted network), manual IP still works.
    }

    _beaconTimer = Timer.periodic(
      AppConstants.beaconInterval,
      (_) => unawaited(_sendBeacon()),
    );
    _pruneTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _pruneExpired(),
    );
    await _sendBeacon();
  }

  Future<void> refreshNow() async {
    await _sendBeacon();
    _pruneExpired();
  }

  Future<void> _sendBeacon() async {
    final socket = _socket;
    if (socket == null) return;
    final payload = utf8.encode(
      jsonEncode({
        'protocol': AppConstants.protocolVersion,
        'deviceId': _identity.deviceId,
        'alias': _identity.deviceAlias,
        'platform': _identity.platformName,
        'httpPort': _httpPort,
        'fingerprint': _identity.fingerprint,
        'portalEnabled': _portalEnabled,
        'apkSupported': Platform.isAndroid,
      }),
    );

    final targets = await LanIpHelper.getBroadcastTargets();
    for (final target in targets) {
      try {
        socket.send(payload, target, AppConstants.discoveryPort);
      } catch (_) {
        // Ignore individual interface send errors.
      }
    }
  }

  void _onSocketEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final dg = _socket?.receive();
    if (dg == null) return;

    try {
      final map = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
      if (map['protocol'] != AppConstants.protocolVersion) return;
      final peerId = map['deviceId'] as String?;
      if (peerId == null || peerId.isEmpty || peerId == _identity.deviceId) {
        return;
      }

      final peer = PeerDevice(
        deviceId: peerId,
        alias: (map['alias'] as String?)?.trim().isNotEmpty == true
            ? map['alias'] as String
            : 'Movex Device',
        platform: map['platform'] as String? ?? 'unknown',
        ipAddress: dg.address.address,
        httpPort: (map['httpPort'] as num?)?.toInt() ?? AppConstants.defaultHttpPort,
        fingerprint: map['fingerprint'] as String? ?? '',
        portalEnabled: map['portalEnabled'] as bool? ?? true,
        apkSupported: (map['apkSupported'] as bool?) ??
            ((map['platform'] as String?)?.toLowerCase() == 'android'),
        lastSeen: DateTime.now(),
        isManual: _peers[peerId]?.isManual ?? false,
      );
      _peers[peerId] = peer;
      _emitPeers();
    } catch (_) {
      // Ignore malformed UDP packets.
    }
  }

  /// Contacts a remote Movex HTTP server directly by [ip] and [port] and adds it.
  Future<PeerDevice> addManualPeer(String ip, int port) async {
    final cleanedIp = ip.trim();
    final uri = Uri.parse('http://$cleanedIp:$port/api/v1/info');
    final resp = await http.get(uri).timeout(const Duration(seconds: 5));
    if (resp.statusCode != 200) {
      throw HttpException('Server returned HTTP ${resp.statusCode}', uri: uri);
    }
    final map = jsonDecode(resp.body) as Map<String, dynamic>;
    final peerId = map['deviceId'] as String? ?? '$cleanedIp:$port';
    if (peerId == _identity.deviceId) {
      throw const FormatException('Cannot add this device itself as a peer');
    }

    final peer = PeerDevice(
      deviceId: peerId,
      alias: map['alias'] as String? ?? cleanedIp,
      platform: map['platform'] as String? ?? 'unknown',
      ipAddress: cleanedIp,
      httpPort: (map['httpPort'] as num?)?.toInt() ?? port,
      fingerprint: map['fingerprint'] as String? ?? '',
      portalEnabled: map['portalEnabled'] as bool? ?? true,
      apkSupported: map['apkSupported'] as bool? ?? false,
      lastSeen: DateTime.now(),
      isManual: true,
    );
    _peers[peer.deviceId] = peer;
    _emitPeers();
    return peer;
  }

  void _pruneExpired() {
    final cutoff = DateTime.now().subtract(AppConstants.peerExpiryDuration);
    final before = _peers.length;
    _peers.removeWhere((_, peer) => !peer.isManual && peer.lastSeen.isBefore(cutoff));
    if (_peers.length != before) {
      _emitPeers();
    }
  }

  void _emitPeers() {
    if (!_controller.isClosed) {
      _controller.add(_sortedPeers());
    }
  }

  List<PeerDevice> _sortedPeers() {
    final list = _peers.values.toList();
    list.sort((a, b) => a.alias.toLowerCase().compareTo(b.alias.toLowerCase()));
    return list;
  }

  Future<void> dispose() async {
    _running = false;
    _beaconTimer?.cancel();
    _pruneTimer?.cancel();
    _socket?.close();
    await _controller.close();
  }
}
