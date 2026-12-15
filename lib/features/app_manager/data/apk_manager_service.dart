import 'dart:io';

import 'package:flutter/services.dart';
import 'package:movex/core/constants/app_constants.dart';
import 'package:movex/features/app_manager/domain/entities/installed_app.dart';

/// Platform channel wrapper for listing, extracting, and installing Android APKs.
class ApkManagerService {
  static const MethodChannel _channel = MethodChannel(AppConstants.appChannelName);

  final Map<String, Uint8List> _iconCache = {};
  List<InstalledApp> _cachedApps = const [];

  bool get isSupportedPlatform => Platform.isAndroid;

  List<InstalledApp> get cachedApps => _cachedApps;

  Future<List<InstalledApp>> listInstalledApps({
    bool includeSystem = false,
  }) async {
    if (!Platform.isAndroid) {
      return const [];
    }
    final result = await _channel.invokeMethod<List<dynamic>>(
      'listInstalledApps',
      {'includeSystem': includeSystem},
    );
    final apps = (result ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map(InstalledApp.fromMap)
        .where((app) => app.packageName.isNotEmpty)
        .toList()
      ..sort((a, b) => a.appName.toLowerCase().compareTo(b.appName.toLowerCase()));
    _cachedApps = apps;
    return apps;
  }

  InstalledApp? findByPackage(String packageName) {
    for (final app in _cachedApps) {
      if (app.packageName == packageName) return app;
    }
    return null;
  }

  Future<Uint8List?> getAppIcon(String packageName) async {
    if (!Platform.isAndroid) return null;
    if (_iconCache.containsKey(packageName)) {
      return _iconCache[packageName];
    }
    try {
      final bytes = await _channel.invokeMethod<Uint8List>(
        'getAppIcon',
        {'packageName': packageName},
      );
      if (bytes != null && bytes.isNotEmpty) {
        _iconCache[packageName] = bytes;
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<bool> installApk(String filePath) async {
    if (!Platform.isAndroid) return false;
    final ok = await _channel.invokeMethod<bool>(
      'installApk',
      {'filePath': filePath},
    );
    return ok ?? false;
  }

  /// Copies a received file into Android's public MediaStore (Gallery / Downloads/Movex)
  /// without requiring MANAGE_EXTERNAL_STORAGE on Android 10+.
  Future<bool> exportToPublicStorage({
    required String sourcePath,
    required String fileName,
    required String mimeType,
    required String category,
  }) async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'exportToPublicStorage',
        {
          'sourcePath': sourcePath,
          'fileName': fileName,
          'mimeType': mimeType,
          'category': category,
        },
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}
