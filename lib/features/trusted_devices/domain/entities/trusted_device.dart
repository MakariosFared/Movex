import 'package:equatable/equatable.dart';

/// Represents a peer device authorized to send files without manual confirmation.
class TrustedDevice extends Equatable {
  const TrustedDevice({
    required this.deviceId,
    required this.alias,
    required this.platform,
    required this.fingerprint,
    required this.trustedAt,
    this.autoAccept = true,
  });

  final String deviceId;
  final String alias;
  final String platform;
  final String fingerprint;
  final DateTime trustedAt;
  final bool autoAccept;

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'alias': alias,
        'platform': platform,
        'fingerprint': fingerprint,
        'trustedAt': trustedAt.toIso8601String(),
        'autoAccept': autoAccept,
      };

  factory TrustedDevice.fromJson(Map<String, dynamic> json) {
    return TrustedDevice(
      deviceId: json['deviceId'] as String? ?? '',
      alias: json['alias'] as String? ?? 'Unknown Device',
      platform: json['platform'] as String? ?? 'unknown',
      fingerprint: json['fingerprint'] as String? ?? '',
      trustedAt: DateTime.tryParse(json['trustedAt'] as String? ?? '') ??
          DateTime.now(),
      autoAccept: json['autoAccept'] as bool? ?? true,
    );
  }

  TrustedDevice copyWith({
    String? alias,
    String? platform,
    String? fingerprint,
    bool? autoAccept,
  }) {
    return TrustedDevice(
      deviceId: deviceId,
      alias: alias ?? this.alias,
      platform: platform ?? this.platform,
      fingerprint: fingerprint ?? this.fingerprint,
      trustedAt: trustedAt,
      autoAccept: autoAccept ?? this.autoAccept,
    );
  }

  @override
  List<Object?> get props => [
        deviceId,
        alias,
        platform,
        fingerprint,
        trustedAt,
        autoAccept,
      ];
}
