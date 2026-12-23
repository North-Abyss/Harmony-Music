import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harmonymusic/services/app_log_service.dart';
import 'package:harmonymusic/services/export_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('hm_log_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('ring buffer retains only the latest maxEntries lines', () {
    final logger = AppLogService(maxEntries: 3);
    logger.log('INFO', 'Test', 'first');
    logger.log('WARN', 'Test', 'second');
    logger.log('ERROR', 'Test', 'third');
    logger.log('INFO', 'Test', 'fourth');

    expect(logger.entries.length, 3);
    expect(logger.entries.first, contains('second'));
    expect(logger.entries.last, contains('fourth'));
  });

  test('init persists logs and exportLogs writes diagnostic file', () async {
    final supportDir = Directory('${tempDir.path}/support')..createSync();
    final exportDir = Directory('${tempDir.path}/export')..createSync();

    final logger = AppLogService(
      exportService: ExportService(
        downloadsProvider: () async => exportDir,
        documentsProvider: () async => exportDir,
        externalProvider: () async => exportDir,
        isMobile: () => false,
      ),
    );
    await logger.init(supportDir.path);
    logger.log('INFO', 'Downloader', 'Started playlist download');
    logger.log('ERROR', 'Downloader', '403 Forbidden on stream');

    final activeLog = File('${supportDir.path}/logs/harmony_music.log');
    expect(await activeLog.exists(), isTrue);
    expect(await activeLog.readAsString(), contains('403 Forbidden on stream'));

    final exported = await logger.exportLogs(
      targetDirectory: exportDir.path,
      appVersion: 'v1.13.5',
      now: DateTime(2026, 12, 22, 21, 30, 5),
    );
    expect(exported.path, endsWith('hm-logs-2026-12-22-21-30-05.log'));
    final content = await exported.readAsString();
    expect(content, contains('Harmony Music Diagnostic Logs'));
    expect(content, contains('App Version: v1.13.5'));
    expect(content, contains('Started playlist download'));
    expect(content, contains('403 Forbidden on stream'));

    await logger.clear();
    expect(logger.entries, isEmpty);
    expect(await activeLog.readAsString(), isEmpty);
  });
}
