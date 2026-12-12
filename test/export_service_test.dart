import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harmonymusic/services/export_service.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('hm_export_test_');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  Future<Directory?> fixedProvider(Directory dir) async => dir;

  test('resolveExportDirectory uses a configured path and creates it',
      () async {
    final configured = Directory('${temp.path}/nested/export');
    final service = ExportService(
      downloadsProvider: () => fixedProvider(temp),
      documentsProvider: () => fixedProvider(temp),
      isMobile: () => false,
    );

    final resolved = await service.resolveExportDirectory(configured.path);

    expect(resolved.path, configured.path);
    expect(await resolved.exists(), isTrue);
  });

  test('resolveExportDirectory falls back to Downloads on desktop', () async {
    final downloads = Directory('${temp.path}/downloads');
    await downloads.create();
    final service = ExportService(
      downloadsProvider: () => fixedProvider(downloads),
      documentsProvider: () async => null,
      isMobile: () => false,
    );

    final resolved =
        await service.resolveExportDirectory('/definitely/missing');

    expect(resolved.path, downloads.path);
  });

  test('resolveExportDirectory falls back to external storage on mobile',
      () async {
    final external = Directory('${temp.path}/external');
    await external.create();
    final service = ExportService(
      downloadsProvider: () async => null,
      documentsProvider: () async => null,
      externalProvider: () => fixedProvider(external),
      isMobile: () => true,
    );

    final resolved = await service.resolveExportDirectory(null);

    expect(resolved.path, external.path);
  });

  test('scanDownloadedFiles ignores subdirectories', () async {
    final downloads = Directory('${temp.path}/music');
    await downloads.create();
    await File('${downloads.path}/song.m4a').writeAsString('audio');
    await Directory('${downloads.path}/thumbnails').create();
    final service = ExportService();

    final files = service.scanDownloadedFiles(downloads.path);

    expect(files, hasLength(1));
    expect(files.first.path, endsWith('song.m4a'));
  });

  test(
      'exportFiles copies, renames clashes, skips missing and reports progress',
      () async {
    final sourceDir = Directory('${temp.path}/source');
    final destDir = Directory('${temp.path}/dest');
    await sourceDir.create();
    await destDir.create();

    final first = File('${sourceDir.path}/song.m4a')
      ..writeAsStringSync('first');
    final second = File('${sourceDir.path}/other.m4a')
      ..writeAsStringSync('second');
    // Same name already present at destination -> must not be overwritten.
    await File('${destDir.path}/song.m4a').writeAsString('original');

    final progress = <int>[];
    final service = ExportService();
    final outcome = await service.exportFiles(
      [first.path, '${sourceDir.path}/missing.m4a', second.path],
      destDir.path,
      onProgress: (done, total) => progress.add(done),
    );

    expect(outcome.exported, 2);
    expect(outcome.skipped, 1);
    expect(outcome.failed, 0);
    expect(progress, [1, 2, 3]);
    expect(await File('${destDir.path}/song.m4a').readAsString(), 'original');
    expect(await File('${destDir.path}/song (1).m4a').readAsString(), 'first');
    expect(await File('${destDir.path}/other.m4a').readAsString(), 'second');
  });
}
