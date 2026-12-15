import 'dart:async';
import 'dart:convert';

import 'package:movex/features/trusted_devices/domain/entities/trusted_device.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists trusted peer devices in SharedPreferences and broadcasts updates.
class TrustedDevicesRepository {
  TrustedDevicesRepository(this._prefs);

  static const _keyTrustedList = 'movex_trusted_devices';

  final SharedPreferences _prefs;
  final _changes = StreamController<List<TrustedDevice>>.broadcast();

  Stream<List<TrustedDevice>> get stream => _changes.stream;

  List<TrustedDevice> getAll() {
    final raw = _prefs.getString(_keyTrustedList);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(TrustedDevice.fromJson)
          .where((d) => d.deviceId.isNotEmpty)
          .toList()
        ..sort((a, b) => b.trustedAt.compareTo(a.trustedAt));
    } catch (_) {
      return const [];
    }
  }

  bool isTrusted(String deviceId) {
    if (deviceId.isEmpty) return false;
    return getAll().any((d) => d.deviceId == deviceId && d.autoAccept);
  }

  Future<void> trustDevice(TrustedDevice device) async {
    final items = getAll().where((d) => d.deviceId != device.deviceId).toList();
    items.insert(0, device);
    await _save(items);
  }

  Future<void> removeTrusted(String deviceId) async {
    final items = getAll().where((d) => d.deviceId != deviceId).toList();
    await _save(items);
  }

  Future<void> setAutoAccept(String deviceId, bool autoAccept) async {
    final items = getAll().map((d) {
      if (d.deviceId == deviceId) return d.copyWith(autoAccept: autoAccept);
      return d;
    }).toList();
    await _save(items);
  }

  Future<void> _save(List<TrustedDevice> items) async {
    await _prefs.setString(
      _keyTrustedList,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
    _changes.add(items);
  }

  Future<void> dispose() async {
    await _changes.close();
  }
}
