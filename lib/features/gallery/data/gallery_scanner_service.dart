import 'dart:convert';
import 'dart:io';

import 'package:mime/mime.dart';
import 'package:movex/features/gallery/domain/entities/media_item.dart';
import 'package:movex/features/smart_inbox/data/smart_inbox_router.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

/// Scans local gallery folders for photos (and optionally videos) safely.
class GalleryScannerService {
  GalleryScannerService(this._prefs, this._inboxRouter);

  static const _keyCustomFolders = 'movex_gallery_custom_folders';
  static const Set<String> _photoExts = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.bmp',
    '.heic',
    '.heif',
  };

  final SharedPreferences _prefs;
  final SmartInboxRouter _inboxRouter;
  final Map<String, MediaItem> _indexById = {};

  List<String> get customFolders =>
      _prefs.getStringList(_keyCustomFolders) ?? const [];

  Future<void> addCustomFolder(String path) async {
    final current = List<String>.from(customFolders);
    if (!current.contains(path)) {
      current.add(path);
      await _prefs.setStringList(_keyCustomFolders, current);
    }
  }

  MediaItem? findById(String id) => _indexById[id];

  /// Scans candidate gallery directories and returns newest items first.
  Future<List<MediaItem>> scanPhotos({int limit = 250}) async {
    final dirs = await _candidateDirectories();
    final seenPaths = <String>{};
    final items = <MediaItem>[];

    for (final dir in dirs) {
      if (!await dir.exists()) continue;
      try {
        await for (final entity in dir.list(recursive: true, followLinks: false)) {
          if (entity is! File) continue;
          final ext = p.extension(entity.path).toLowerCase();
          if (!_photoExts.contains(ext)) continue;
          if (!seenPaths.add(entity.path)) continue;

          try {
            final stat = await entity.stat();
            if (stat.size <= 0) continue;
            final id = base64UrlEncode(utf8.encode(entity.path));
            final item = MediaItem(
              id: id,
              name: p.basename(entity.path),
              path: entity.path,
              sizeBytes: stat.size,
              modifiedAt: stat.modified,
              mimeType: lookupMimeType(entity.path) ?? 'image/jpeg',
              isVideo: false,
            );
            items.add(item);
            _indexById[id] = item;
          } catch (_) {
            // Skip inaccessible file.
          }
          if (items.length >= limit) break;
        }
      } catch (_) {
        // Gracefully ignore permission-denied directories.
      }
      if (items.length >= limit) break;
    }

    items.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return items;
  }

  Future<List<Directory>> _candidateDirectories() async {
    final dirs = <Directory>[];
    for (final custom in customFolders) {
      dirs.add(Directory(custom));
    }

    if (Platform.isAndroid) {
      dirs.addAll([
        Directory('/storage/emulated/0/DCIM/Camera'),
        Directory('/storage/emulated/0/Pictures'),
        Directory('/storage/emulated/0/Screenshots'),
      ]);
    } else {
      final home =
          Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        dirs.add(Directory(p.join(home, 'Pictures')));
      }
    }

    final inboxDir = await _inboxRouter.getBaseDirectory();
    dirs.add(Directory(p.join(inboxDir.path, 'Pictures')));
    return dirs;
  }
}
