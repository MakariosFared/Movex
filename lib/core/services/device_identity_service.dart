import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Persists and exposes the local device identity used in discovery and pairing.
class DeviceIdentityService {
  DeviceIdentityService(this._prefs);

  static const _keyDeviceId = 'movex_device_id';
  static const _keyDeviceAlias = 'movex_device_alias';

  final SharedPreferences _prefs;
  late String _deviceId;
  late String _deviceAlias;
  late String _fingerprint;

  String get deviceId => _deviceId;
  String get deviceAlias => _deviceAlias;
  String get fingerprint => _fingerprint;

  String get platformName {
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isLinux) return 'linux';
    return 'unknown';
  }

  /// Initializes or loads the persisted device ID, alias, and SHA-256 fingerprint.
  Future<void> init() async {
    var storedId = _prefs.getString(_keyDeviceId);
    if (storedId == null || storedId.isEmpty) {
      storedId = const Uuid().v4();
      await _prefs.setString(_keyDeviceId, storedId);
    }
    _deviceId = storedId;

    var storedAlias = _prefs.getString(_keyDeviceAlias);
    if (storedAlias == null || storedAlias.trim().isEmpty) {
      storedAlias = _defaultAlias();
      await _prefs.setString(_keyDeviceAlias, storedAlias);
    }
    _deviceAlias = storedAlias;

    final digest = sha256.convert(utf8.encode(_deviceId)).toString().toUpperCase();
    _fingerprint = '${digest.substring(0, 4)}-${digest.substring(4, 8)}';
  }

  /// Updates and persists the user-visible device alias.
  Future<void> setDeviceAlias(String alias) async {
    final cleaned = alias.trim();
    if (cleaned.isEmpty) return;
    _deviceAlias = cleaned;
    await _prefs.setString(_keyDeviceAlias, cleaned);
  }

  String _defaultAlias() {
    try {
      final host = Platform.localHostname.trim();
      if (host.isNotEmpty) return host;
    } catch (_) {
      // Fallback below if localHostname is unavailable.
    }
    return 'Movex ${platformName.toUpperCase()}';
  }
}
