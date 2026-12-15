import 'dart:io';

import 'package:flutter/services.dart';
import 'package:movex/core/constants/app_constants.dart';

/// Wraps the Android Foreground Service channel for keeping transfers alive in background.
class BackgroundTransferService {
  static const MethodChannel _channel = MethodChannel(
    AppConstants.foregroundChannelName,
  );

  DateTime _lastUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  bool _running = false;

  Future<void> startService({
    required String title,
    required String body,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('startService', {
        'title': title,
        'body': body,
      });
      _running = true;
    } catch (_) {
      // Safe fallback if notification permission or service is unavailable.
    }
  }

  Future<void> updateProgress({
    required String title,
    required String body,
    required int progress,
    required int max,
  }) async {
    if (!Platform.isAndroid) return;
    final now = DateTime.now();
    if (_running &&
        now.difference(_lastUpdate) < const Duration(milliseconds: 300) &&
        progress < max) {
      return;
    }
    _lastUpdate = now;
    try {
      await _channel.invokeMethod<void>('updateProgress', {
        'title': title,
        'body': body,
        'progress': progress,
        'max': max,
      });
      _running = true;
    } catch (_) {
      // Ignore platform channel failures during background updates.
    }
  }

  Future<void> stopService() async {
    if (!Platform.isAndroid || !_running) return;
    _running = false;
    try {
      await _channel.invokeMethod<void>('stopService');
    } catch (_) {
      // Ignore stop errors.
    }
  }
}
