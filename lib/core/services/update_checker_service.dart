import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:movex/core/constants/app_constants.dart';
import 'package:movex/features/app_manager/data/apk_manager_service.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.version,
    required this.tagName,
    required this.releaseNotes,
    required this.htmlUrl,
    this.downloadUrl,
    this.assetName,
    this.assetSizeBytes = 0,
  });

  final String version;
  final String tagName;
  final String releaseNotes;
  final String htmlUrl;
  final String? downloadUrl;
  final String? assetName;
  final int assetSizeBytes;
}

/// Checks GitHub Releases for newer Movex versions and handles direct
/// in-app APK updates on Android or browser download on desktop platforms.
class UpdateCheckerService {
  UpdateCheckerService(
    this._prefs,
    this._apkManager, {
    http.Client? client,
  }) : _client = client ?? http.Client();

  static const String _skippedVersionKey = 'movex_skipped_update_version';
  static const Set<String> _allowedDownloadHosts = {
    'github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
  };

  final SharedPreferences _prefs;
  final ApkManagerService _apkManager;
  final http.Client _client;

  void dispose() => _client.close();

  static bool isTrustedReleaseUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    return _allowedDownloadHosts.contains(host) ||
        host.endsWith('.githubusercontent.com');
  }

  /// Compares semantic versions like `v1.0.1` vs `1.0.0` or `1.10.0` vs `1.2.0`.
  static bool isNewerVersion(String remoteVersion, String currentVersion) {
    final remote = _parseVersionParts(remoteVersion);
    final current = _parseVersionParts(currentVersion);
    if (remote.isEmpty || current.isEmpty) return false;

    final maxLen =
        remote.length > current.length ? remote.length : current.length;
    for (var i = 0; i < maxLen; i++) {
      final r = i < remote.length ? remote[i] : 0;
      final c = i < current.length ? current[i] : 0;
      if (r != c) return r > c;
    }
    return false;
  }

  static List<int> _parseVersionParts(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    cleaned = cleaned.split('+').first.split('-').first;
    final segments = cleaned.split('.');
    final parsed = <int>[];
    for (final seg in segments) {
      final value = int.tryParse(seg.trim());
      if (value == null) return const [];
      parsed.add(value);
    }
    return parsed;
  }

  /// Selects the best GitHub Release asset for the current operating system.
  static ({String url, String name, int size})? pickBestAsset(
    List<dynamic> assets, {
    required bool isAndroid,
    required bool isWindows,
  }) {
    final entries = assets
        .whereType<Map<dynamic, dynamic>>()
        .map(
          (a) => (
            name: (a['name'] as String? ?? '').trim(),
            url: (a['browser_download_url'] as String? ?? '').trim(),
            size: (a['size'] as num?)?.toInt() ?? 0,
          ),
        )
        .where((a) => a.name.isNotEmpty && a.url.isNotEmpty)
        .toList();

    if (entries.isEmpty) return null;

    if (isAndroid) {
      final arm64 = entries.where(
        (e) =>
            e.name.toLowerCase().endsWith('.apk') &&
            e.name.toLowerCase().contains('arm64'),
      );
      if (arm64.isNotEmpty) return arm64.first;

      final universal = entries.where(
        (e) =>
            e.name.toLowerCase().endsWith('.apk') &&
            e.name.toLowerCase().contains('universal'),
      );
      if (universal.isNotEmpty) return universal.first;

      final anyApk = entries.where(
        (e) => e.name.toLowerCase().endsWith('.apk'),
      );
      if (anyApk.isNotEmpty) return anyApk.first;
    }

    if (isWindows) {
      final winZip = entries.where(
        (e) =>
            e.name.toLowerCase().contains('windows') &&
            (e.name.toLowerCase().endsWith('.zip') ||
                e.name.toLowerCase().endsWith('.exe')),
      );
      if (winZip.isNotEmpty) return winZip.first;

      final anyZip = entries.where(
        (e) => e.name.toLowerCase().endsWith('.zip'),
      );
      if (anyZip.isNotEmpty) return anyZip.first;
    }

    return null;
  }

  Future<void> skipVersion(String version) async {
    await _prefs.setString(_skippedVersionKey, version);
  }

  /// Checks GitHub Releases API silently. Returns `null` when up to date,
  /// skipped (if [respectSkipped] is true), or offline.
  Future<AppReleaseInfo?> checkForUpdate({
    bool respectSkipped = true,
    String currentVersion = AppConstants.appVersion,
  }) async {
    try {
      final resp = await _client
          .get(
            Uri.parse(AppConstants.githubLatestReleaseApi),
            headers: {
              'Accept': 'application/vnd.github+json',
              'User-Agent': '${AppConstants.appName}/$currentVersion',
            },
          )
          .timeout(const Duration(seconds: 8));

      if (resp.statusCode != 200) return null;

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      if (json['draft'] == true || json['prerelease'] == true) {
        return null;
      }

      final tagName = (json['tag_name'] as String? ?? '').trim();
      if (tagName.isEmpty) return null;

      final normalizedVersion =
          tagName.startsWith('v') || tagName.startsWith('V')
              ? tagName.substring(1)
              : tagName;

      if (!isNewerVersion(normalizedVersion, currentVersion)) {
        return null;
      }

      if (respectSkipped &&
          _prefs.getString(_skippedVersionKey) == normalizedVersion) {
        return null;
      }

      final assets = json['assets'] as List<dynamic>? ?? const [];
      final best = pickBestAsset(
        assets,
        isAndroid: Platform.isAndroid,
        isWindows: Platform.isWindows,
      );

      final htmlUrl = (json['html_url'] as String? ?? '').trim();
      final notes = (json['body'] as String? ?? '').trim();

      return AppReleaseInfo(
        version: normalizedVersion,
        tagName: tagName,
        releaseNotes: notes,
        htmlUrl: htmlUrl.isNotEmpty ? htmlUrl : AppConstants.githubReleasesUrl,
        downloadUrl: best?.url,
        assetName: best?.name,
        assetSizeBytes: best?.size ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  /// Downloads the APK asset directly into temp storage and launches Android's
  /// package installer. Returns `true` if installer launched successfully.
  Future<bool> downloadAndInstallAndroidApk(
    AppReleaseInfo release, {
    void Function(double progress)? onProgress,
  }) async {
    if (!Platform.isAndroid) return false;
    final url = release.downloadUrl;
    if (url == null || !isTrustedReleaseUrl(url)) return false;

    final ioClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await ioClient.getUrl(Uri.parse(url));
      request.headers.set(
        HttpHeaders.userAgentHeader,
        '${AppConstants.appName}/${AppConstants.appVersion}',
      );
      final response = await request.close();
      if (response.statusCode != 200) return false;

      final totalBytes = response.contentLength > 0
          ? response.contentLength
          : release.assetSizeBytes;

      final tempDir = await getTemporaryDirectory();
      final apkPath = p.join(
        tempDir.path,
        'movex_update_${release.version.replaceAll(RegExp(r"[^0-9a-zA-Z._-]"), "_")}.apk',
      );
      final file = File(apkPath);
      final sink = file.openWrite();

      var received = 0;
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          if (totalBytes > 0) {
            onProgress?.call((received / totalBytes).clamp(0.0, 1.0));
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      onProgress?.call(1.0);
      return await _apkManager.installApk(apkPath);
    } catch (_) {
      return false;
    } finally {
      ioClient.close();
    }
  }

  /// Opens a trusted GitHub HTTPS release URL in the system browser on desktop.
  Future<bool> openExternalUrl(String url) async {
    if (!isTrustedReleaseUrl(url)) return false;
    try {
      if (Platform.isWindows) {
        await Process.start(
          'rundll32',
          ['url.dll,FileProtocolHandler', url],
          runInShell: false,
        );
        return true;
      }
      if (Platform.isMacOS) {
        await Process.start('open', [url]);
        return true;
      }
      if (Platform.isLinux) {
        await Process.start('xdg-open', [url]);
        return true;
      }
    } catch (_) {
      return false;
    }
    return false;
  }
}
