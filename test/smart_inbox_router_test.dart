import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movex/features/smart_inbox/data/smart_inbox_router.dart';
import 'package:movex/features/smart_inbox/domain/entities/inbox_category.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tempDir;
  late SmartInboxRouter router;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    router = SmartInboxRouter(prefs);
    tempDir = await Directory.systemTemp.createTemp('movex_inbox_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('categorizes all file extensions accurately including APK and Split-APK', () {
    expect(router.categorizeFileName('photo.jpg'), InboxCategory.pictures);
    expect(router.categorizeFileName('banner.WEBP'), InboxCategory.pictures);
    expect(router.categorizeFileName('clip.mp4'), InboxCategory.videos);
    expect(router.categorizeFileName('movie.mkv'), InboxCategory.videos);
    expect(router.categorizeFileName('app.apk'), InboxCategory.apks);
    expect(router.categorizeFileName('bundle.apks'), InboxCategory.apks);
    expect(router.categorizeFileName('game.xapk'), InboxCategory.apks);
    expect(router.categorizeFileName('invoice.pdf'), InboxCategory.documents);
    expect(router.categorizeFileName('notes.md'), InboxCategory.documents);
    expect(router.categorizeFileName('song.mp3'), InboxCategory.audio);
    expect(router.categorizeFileName('backup.zip'), InboxCategory.archives);
    expect(router.categorizeFileName('unknown.bin'), InboxCategory.other);
  });

  test('autoSort places files in category subfolders and numbers collisions', () async {
    final first = await router.resolveTargetFile(
      baseDir: tempDir,
      fileName: 'sample.apk',
      autoSort: true,
    );
    expect(first.path, endsWith('${Platform.pathSeparator}APKs${Platform.pathSeparator}sample.apk'));
    await first.writeAsString('apk1');

    final second = await router.resolveTargetFile(
      baseDir: tempDir,
      fileName: 'sample.apk',
      autoSort: true,
    );
    expect(second.path, endsWith('${Platform.pathSeparator}APKs${Platform.pathSeparator}sample (1).apk'));
    await second.writeAsString('apk2');

    final third = await router.resolveTargetFile(
      baseDir: tempDir,
      fileName: 'sample.apk',
      autoSort: true,
    );
    expect(third.path, endsWith('${Platform.pathSeparator}APKs${Platform.pathSeparator}sample (2).apk'));
  });

  test('autoSort disabled saves directly into baseDir', () async {
    final target = await router.resolveTargetFile(
      baseDir: tempDir,
      fileName: 'pic.png',
      autoSort: false,
    );
    expect(target.parent.path, tempDir.path);
  });
}
