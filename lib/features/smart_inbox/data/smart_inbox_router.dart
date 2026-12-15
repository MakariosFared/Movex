import 'dart:io';

import 'package:mime/mime.dart';
import 'package:movex/core/constants/app_constants.dart';
import 'package:movex/features/smart_inbox/domain/entities/inbox_category.dart';
import 'package:movex/features/smart_inbox/domain/entities/inbox_item.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Routes incoming files into category subfolders and scans Smart Inbox contents.
class SmartInboxRouter {
  SmartInboxRouter(this._prefs);

  static const _keyBaseDir = 'movex_inbox_base_dir';
  static const _keyAutoSort = 'movex_inbox_auto_sort';

  final SharedPreferences _prefs;

  static const Set<String> _imageExts = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif',
    '.bmp',
    '.heic',
    '.heif',
    '.svg',
    '.avif',
  };

  static const Set<String> _videoExts = {
    '.mp4',
    '.mov',
    '.mkv',
    '.avi',
    '.webm',
    '.flv',
    '.m4v',
    '.3gp',
  };

  static const Set<String> _apkExts = {'.apk', '.apks', '.xapk', '.aab'};

  static const Set<String> _documentExts = {
    '.pdf',
    '.doc',
    '.docx',
    '.xls',
    '.xlsx',
    '.ppt',
    '.pptx',
    '.txt',
    '.md',
    '.csv',
    '.json',
    '.xml',
    '.rtf',
    '.epub',
  };

  static const Set<String> _audioExts = {
    '.mp3',
    '.wav',
    '.aac',
    '.flac',
    '.ogg',
    '.m4a',
    '.opus',
    '.wma',
  };

  static const Set<String> _archiveExts = {
    '.zip',
    '.rar',
    '.7z',
    '.tar',
    '.gz',
    '.bz2',
    '.xz',
  };

  bool get autoSort => _prefs.getBool(_keyAutoSort) ?? true;

  Future<void> setAutoSort(bool value) async {
    await _prefs.setBool(_keyAutoSort, value);
  }

  /// Determines the [InboxCategory] for [fileName] via extension + MIME lookup.
  InboxCategory categorizeFileName(String fileName) {
    final ext = p.extension(fileName).toLowerCase();
    if (_apkExts.contains(ext)) return InboxCategory.apks;
    if (_imageExts.contains(ext)) return InboxCategory.pictures;
    if (_videoExts.contains(ext)) return InboxCategory.videos;
    if (_documentExts.contains(ext)) return InboxCategory.documents;
    if (_audioExts.contains(ext)) return InboxCategory.audio;
    if (_archiveExts.contains(ext)) return InboxCategory.archives;

    final mime = lookupMimeType(fileName) ?? '';
    if (mime.startsWith('image/')) return InboxCategory.pictures;
    if (mime.startsWith('video/')) return InboxCategory.videos;
    if (mime.startsWith('audio/')) return InboxCategory.audio;
    if (mime == 'application/vnd.android.package-archive') {
      return InboxCategory.apks;
    }
    if (mime.startsWith('text/') || mime == 'application/pdf') {
      return InboxCategory.documents;
    }
    return InboxCategory.other;
  }

  /// Resolves the target destination [File], creating category folder if [autoSort]
  /// is true and appending `(1)`, `(2)` on filename collisions.
  Future<File> resolveTargetFile({
    required Directory baseDir,
    required String fileName,
    required bool autoSort,
  }) async {
    final sanitized = sanitizeFileName(fileName);
    final category = categorizeFileName(sanitized);
    final targetDir = autoSort
        ? Directory(p.join(baseDir.path, category.folderName))
        : baseDir;

    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final baseName = p.basenameWithoutExtension(sanitized);
    final ext = p.extension(sanitized);
    var candidate = File(p.join(targetDir.path, sanitized));
    var counter = 1;
    while (await candidate.exists()) {
      candidate = File(p.join(targetDir.path, '$baseName ($counter)$ext'));
      counter++;
    }
    return candidate;
  }

  static const Set<String> _windowsReservedNames = {
    'CON', 'PRN', 'AUX', 'NUL',
    'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
    'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9',
  };

  /// Sanitizes user-supplied filenames against path traversal, dot segments,
  /// Windows reserved device names, or empty names.
  static String sanitizeFileName(String raw) {
    final base = p.basename(raw.replaceAll('\\', '/')).trim();
    var cleaned = base.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_');
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
      return 'movex_file';
    }
    final stem = p.basenameWithoutExtension(cleaned).toUpperCase();
    if (_windowsReservedNames.contains(stem)) {
      cleaned = '_$cleaned';
    }
    return cleaned;
  }

  /// Returns a writable staging directory for chunked `.part` and `.meta.json`
  /// files. Prefers staging inside the same mount point as [getBaseDirectory]
  /// so final `rename()` is an instant O(1) atomic move (zero extra copy on
  /// 800 MB+ videos), falling back to app temp cache if restricted.
  Future<Directory> getStagingDirectory({Directory? overrideBase}) async {
    if (overrideBase != null) {
      final stagingDir =
          Directory(p.join(overrideBase.path, AppConstants.stagingFolderName));
      if (!await stagingDir.exists()) {
        await stagingDir.create(recursive: true);
      }
      return stagingDir;
    }

    try {
      final baseDir = await getBaseDirectory();
      final sameMountStaging =
          Directory(p.join(baseDir.path, AppConstants.stagingFolderName));
      if (await _isDirectoryWritable(sameMountStaging)) {
        return sameMountStaging;
      }
    } catch (_) {
      // Fall back to app cache directory below.
    }

    final cacheBase = await getTemporaryDirectory();
    final stagingDir =
        Directory(p.join(cacheBase.path, AppConstants.stagingFolderName));
    if (!await stagingDir.exists()) {
      await stagingDir.create(recursive: true);
    }
    return stagingDir;
  }

  /// Returns true when [path] is inside Android app-private storage rather than
  /// the shared public `/storage/emulated/0/Download` directory.
  bool isAppPrivateAndroidPath(String path) =>
      Platform.isAndroid && !path.startsWith('/storage/emulated/0/Download');

  final Map<String, ({bool writable, DateTime checkedAt})> _writableCache = {};

  Future<bool> _isDirectoryWritable(Directory dir) async {
    final cached = _writableCache[dir.path];
    if (cached != null &&
        DateTime.now().difference(cached.checkedAt) <
            const Duration(seconds: 30)) {
      return cached.writable;
    }
    try {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final probe = File(
        p.join(dir.path, '.movex_probe_${DateTime.now().microsecondsSinceEpoch}'),
      );
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      _writableCache[dir.path] = (writable: true, checkedAt: DateTime.now());
      return true;
    } catch (_) {
      _writableCache[dir.path] = (writable: false, checkedAt: DateTime.now());
      return false;
    }
  }

  Future<Directory> getBaseDirectory() async {
    final custom = _prefs.getString(_keyBaseDir);
    if (custom != null && custom.trim().isNotEmpty) {
      final dir = Directory(custom);
      if (await _isDirectoryWritable(dir)) {
        return dir;
      }
    }
    return getDefaultBaseDirectory();
  }

  Future<void> setBaseDirectory(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    await _prefs.setString(_keyBaseDir, dir.path);
  }

  Future<Directory> getDefaultBaseDirectory() async {
    if (Platform.isAndroid) {
      final publicDownloadMovex = Directory('/storage/emulated/0/Download/Movex');
      if (await _isDirectoryWritable(publicDownloadMovex)) {
        return publicDownloadMovex;
      }
      try {
        final extDir = await getExternalStorageDirectory();
        if (extDir != null) {
          final extMovex = Directory(p.join(extDir.path, 'Movex'));
          if (await _isDirectoryWritable(extMovex)) {
            return extMovex;
          }
        }
      } catch (_) {}
      final docsDir = await getApplicationDocumentsDirectory();
      final docsMovex = Directory(p.join(docsDir.path, 'Movex'));
      if (!await docsMovex.exists()) {
        await docsMovex.create(recursive: true);
      }
      return docsMovex;
    }

    Directory? root;
    try {
      root = await getDownloadsDirectory();
    } catch (_) {
      root = null;
    }
    root ??= await getApplicationDocumentsDirectory();

    final movexDir = Directory(p.join(root.path, 'Movex'));
    if (!await movexDir.exists()) {
      await movexDir.create(recursive: true);
    }
    return movexDir;
  }

  /// Lists all received files in [baseDir], excluding internal `.movex_staging`.
  Future<List<InboxItem>> scanInbox(Directory baseDir) async {
    if (!await baseDir.exists()) return const [];
    final items = <InboxItem>[];
    await for (final entity in baseDir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final rel = p.relative(entity.path, from: baseDir.path);
      if (rel.startsWith(AppConstants.stagingFolderName) ||
          p.basename(entity.path).startsWith('.')) {
        continue;
      }
      try {
        final stat = await entity.stat();
        items.add(
          InboxItem(
            name: p.basename(entity.path),
            path: entity.path,
            category: categorizeFileName(entity.path),
            sizeBytes: stat.size,
            modifiedAt: stat.modified,
          ),
        );
      } catch (_) {
        // Skip unreadable files.
      }
    }
    items.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return items;
  }
}
