import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:movex/features/gallery/domain/entities/compress_mode.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Pure-isolate image compression and thumbnail generation service.
class ImageCompressorService {
  /// Compresses [input] according to [mode] inside a background isolate.
  /// For [CompressMode.original], returns the exact unmodified file bytes.
  Future<Uint8List> compressFile(File input, CompressMode mode) async {
    final rawBytes = await input.readAsBytes();
    if (mode == CompressMode.original) {
      return rawBytes;
    }
    final maxDimension = mode == CompressMode.balanced ? 1920 : 1280;
    final quality = mode == CompressMode.balanced ? 82 : 68;
    return compressBytes(
      rawBytes,
      maxDimension: maxDimension,
      quality: quality,
    );
  }

  /// Compresses raw encoded image bytes inside [Isolate.run].
  Future<Uint8List> compressBytes(
    Uint8List rawBytes, {
    required int maxDimension,
    required int quality,
  }) async {
    return Isolate.run(() {
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) {
        return rawBytes;
      }
      final oriented = img.bakeOrientation(decoded);
      final longest =
          oriented.width > oriented.height ? oriented.width : oriented.height;
      final resized = longest > maxDimension
          ? (oriented.width >= oriented.height
              ? img.copyResize(
                  oriented,
                  width: maxDimension,
                  interpolation: img.Interpolation.average,
                )
              : img.copyResize(
                  oriented,
                  height: maxDimension,
                  interpolation: img.Interpolation.average,
                ))
          : oriented;
      final encoded = img.encodeJpg(resized, quality: quality);
      return Uint8List.fromList(encoded);
    });
  }

  /// Generates and caches a 320px JPEG thumbnail for [input] in temp directory.
  Future<Uint8List> generateThumbnail(
    File input, {
    int maxWidth = 320,
    Directory? cacheDir,
  }) async {
    final stat = await input.stat();
    final hashKey = sha256
        .convert(
          utf8.encode('${input.path}|${stat.size}|${stat.modified.millisecondsSinceEpoch}'),
        )
        .toString()
        .substring(0, 24);

    final baseDir = cacheDir ?? await getTemporaryDirectory();
    final thumbDir = Directory(p.join(baseDir.path, 'movex_thumbs'));
    if (!await thumbDir.exists()) {
      await thumbDir.create(recursive: true);
    }
    final thumbFile = File(p.join(thumbDir.path, '$hashKey.jpg'));
    if (await thumbFile.exists()) {
      return thumbFile.readAsBytes();
    }

    final rawBytes = await input.readAsBytes();
    final thumbBytes = await compressBytes(
      rawBytes,
      maxDimension: maxWidth,
      quality: 72,
    );
    try {
      await thumbFile.writeAsBytes(thumbBytes, flush: false);
    } catch (_) {
      // Cache write failure should not prevent returning the thumbnail.
    }
    return thumbBytes;
  }
}
