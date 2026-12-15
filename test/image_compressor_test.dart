import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:movex/features/gallery/data/image_compressor_service.dart';
import 'package:movex/features/gallery/domain/entities/compress_mode.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late File sampleImage;
  late ImageCompressorService compressor;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('movex_img_test_');
    compressor = ImageCompressorService();

    // Generate a 2400x1600 textured photo-like PNG so lossless PNG stays large (>1 MB)
    // and lossy JPEG balanced/compact presets shrink cleanly.
    final rng = math.Random(7);
    final canvas = img.Image(width: 2400, height: 1600);
    for (var y = 0; y < canvas.height; y++) {
      for (var x = 0; x < canvas.width; x++) {
        final r = ((x * 255 ~/ canvas.width) + rng.nextInt(32)).clamp(0, 255);
        final g = ((y * 255 ~/ canvas.height) + rng.nextInt(32)).clamp(0, 255);
        final b = (((x ^ y) & 0x7F) + rng.nextInt(32)).clamp(0, 255);
        canvas.setPixelRgb(x, y, r, g, b);
      }
    }
    final pngBytes = Uint8List.fromList(img.encodePng(canvas));
    sampleImage = File(p.join(tempDir.path, 'large_sample.png'));
    await sampleImage.writeAsBytes(pngBytes, flush: true);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('compressFile respects original, balanced, and compact presets', () async {
    final originalBytes =
        await compressor.compressFile(sampleImage, CompressMode.original);
    final balancedBytes =
        await compressor.compressFile(sampleImage, CompressMode.balanced);
    final compactBytes =
        await compressor.compressFile(sampleImage, CompressMode.compact);

    expect(originalBytes.length, await sampleImage.length());
    expect(balancedBytes.length, lessThan(originalBytes.length));
    expect(compactBytes.length, lessThan(balancedBytes.length));

    final balancedDecoded = img.decodeImage(balancedBytes)!;
    final compactDecoded = img.decodeImage(compactBytes)!;
    expect(balancedDecoded.width, lessThanOrEqualTo(1920));
    expect(compactDecoded.width, lessThanOrEqualTo(1280));
  });
}
