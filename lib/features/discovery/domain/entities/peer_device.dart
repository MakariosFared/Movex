import 'package:equatable/equatable.dart';

/// Represents a discovered or manually added Movex device on the local network.
class PeerDevice extends Equatable {
  const PeerDevice({
    required this.deviceId,
    required this.alias,
    required this.platform,
    required this.ipAddress,
    required this.httpPort,
    required this.fingerprint,
    required this.portalEnabled,
    required this.lastSeen,
    this.isManual = false,
    this.apkSupported = false,
  });

  final String deviceId;
  final String alias;
  final String platform;
  final String ipAddress;
  final int httpPort;
  final String fingerprint;
  final bool portalEnabled;
  final DateTime lastSeen;
  final bool isManual;
  final bool apkSupported;

  String get baseUrl => 'http://$ipAddress:$httpPort';

  bool get isAndroid => platform.toLowerCase() == 'android';

  PeerDevice copyWith({
    String? alias,
    String? platform,
    String? ipAddress,
    int? httpPort,
    String? fingerprint,
    bool? portalEnabled,
    DateTime? lastSeen,
    bool? isManual,
    bool? apkSupported,
  }) {
    return PeerDevice(
      deviceId: deviceId,
      alias: alias ?? this.alias,
      platform: platform ?? this.platform,
      ipAddress: ipAddress ?? this.ipAddress,
      httpPort: httpPort ?? this.httpPort,
      fingerprint: fingerprint ?? this.fingerprint,
      portalEnabled: portalEnabled ?? this.portalEnabled,
      lastSeen: lastSeen ?? this.lastSeen,
      isManual: isManual ?? this.isManual,
      apkSupported: apkSupported ?? this.apkSupported,
    );
  }

  @override
  List<Object?> get props => [
        deviceId,
        alias,
        platform,
        ipAddress,
        httpPort,
        fingerprint,
        portalEnabled,
        isManual,
        apkSupported,
      ];
}
