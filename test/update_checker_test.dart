import 'package:flutter_test/flutter_test.dart';
import 'package:movex/core/services/update_checker_service.dart';

void main() {
  group('UpdateCheckerService.isNewerVersion', () {
    test('detects patch, minor, and major upgrades', () {
      expect(UpdateCheckerService.isNewerVersion('v1.0.1', '1.0.0'), isTrue);
      expect(UpdateCheckerService.isNewerVersion('1.1.0', '1.0.9'), isTrue);
      expect(UpdateCheckerService.isNewerVersion('v2.0.0', '1.9.9'), isTrue);
      expect(UpdateCheckerService.isNewerVersion('1.10.0', '1.2.0'), isTrue);
    });

    test('returns false for equal or older versions', () {
      expect(UpdateCheckerService.isNewerVersion('v1.0.0', '1.0.0'), isFalse);
      expect(UpdateCheckerService.isNewerVersion('1.0.0', '1.0.1'), isFalse);
      expect(UpdateCheckerService.isNewerVersion('0.9.9', '1.0.0'), isFalse);
      expect(UpdateCheckerService.isNewerVersion('invalid', '1.0.0'), isFalse);
    });
  });

  group('UpdateCheckerService.pickBestAsset', () {
    final sampleAssets = [
      {
        'name': 'Movex-v1.0.1-Android-universal.apk',
        'browser_download_url': 'https://example.com/universal.apk',
        'size': 57000000,
      },
      {
        'name': 'Movex-v1.0.1-Android-arm64.apk',
        'browser_download_url': 'https://example.com/arm64.apk',
        'size': 19700000,
      },
      {
        'name': 'Movex-v1.0.1-Windows-x64.zip',
        'browser_download_url': 'https://example.com/windows.zip',
        'size': 12700000,
      },
    ];

    test('prefers arm64 APK on Android', () {
      final asset = UpdateCheckerService.pickBestAsset(
        sampleAssets,
        isAndroid: true,
        isWindows: false,
      );
      expect(asset?.name, 'Movex-v1.0.1-Android-arm64.apk');
      expect(asset?.url, 'https://example.com/arm64.apk');
    });

    test('picks Windows zip on Windows', () {
      final asset = UpdateCheckerService.pickBestAsset(
        sampleAssets,
        isAndroid: false,
        isWindows: true,
      );
      expect(asset?.name, 'Movex-v1.0.1-Windows-x64.zip');
      expect(asset?.url, 'https://example.com/windows.zip');
    });
  });

  group('UpdateCheckerService.isTrustedReleaseUrl', () {
    test('allows GitHub HTTPS release URLs and rejects unsafe schemes/hosts', () {
      expect(
        UpdateCheckerService.isTrustedReleaseUrl(
          'https://github.com/MakariosFared/Movex/releases/latest',
        ),
        isTrue,
      );
      expect(
        UpdateCheckerService.isTrustedReleaseUrl(
          'https://objects.githubusercontent.com/github-production-release-asset/movex.apk',
        ),
        isTrue,
      );
      expect(
        UpdateCheckerService.isTrustedReleaseUrl('http://github.com/evil.apk'),
        isFalse,
      );
      expect(
        UpdateCheckerService.isTrustedReleaseUrl('file:///C:/Windows/System32/calc.exe'),
        isFalse,
      );
      expect(
        UpdateCheckerService.isTrustedReleaseUrl('https://evil.example.com/movex.apk'),
        isFalse,
      );
    });
  });
}
