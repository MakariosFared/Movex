import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:movex/features/app_manager/domain/entities/installed_app.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Packages single APKs directly or bundles Split APKs into `.apks` archives.
class ApkPackerService {
  /// Returns an installable/exportable file for [app].
  /// For Split APKs, bundles `base.apk`, all `split_*.apk`, and `movex_manifest.json`
  /// into a `.apks` ZIP archive inside a background isolate.
  Future<File> packApp(InstalledApp app, {Directory? outputDir}) async {
    if (!app.isSplitApk) {
      final baseFile = File(app.baseApkPath);
      if (!await baseFile.exists()) {
        throw FileSystemException('Base APK not found', app.baseApkPath);
      }
      return baseFile;
    }

    final tempBase = outputDir ?? await getTemporaryDirectory();
    final apksDir = Directory(p.join(tempBase.path, 'movex_apks'));
    if (!await apksDir.exists()) {
      await apksDir.create(recursive: true);
    }

    final targetPath = p.join(apksDir.path, app.exportFileName);
    final baseApkPath = app.baseApkPath;
    final splitPaths = List<String>.from(app.splitApkPaths);
    final manifestJson = jsonEncode({
      'format': 'movex-apks-v1',
      'packageName': app.packageName,
      'appName': app.appName,
      'versionName': app.versionName,
      'versionCode': app.versionCode,
      'splitCount': splitPaths.length,
    });

    await Isolate.run(() {
      final archive = Archive();
      final baseBytes = File(baseApkPath).readAsBytesSync();
      archive.addFile(ArchiveFile('base.apk', baseBytes.length, baseBytes));

      for (var i = 0; i < splitPaths.length; i++) {
        final splitFile = File(splitPaths[i]);
        if (!splitFile.existsSync()) continue;
        final name = p.basename(splitPaths[i]);
        final bytes = splitFile.readAsBytesSync();
        archive.addFile(ArchiveFile(name, bytes.length, bytes));
      }

      final manifestBytes = utf8.encode(manifestJson);
      archive.addFile(
        ArchiveFile('movex_manifest.json', manifestBytes.length, manifestBytes),
      );

      final encoded = ZipEncoder().encode(archive);
      File(targetPath).writeAsBytesSync(encoded, flush: true);
    });

    return File(targetPath);
  }
}
