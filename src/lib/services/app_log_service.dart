import 'dart:collection';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'export_service.dart';

/// Cross-platform in-memory + rotating file logger with export support.
///
/// WHAT: Captures `INFO`, `WARN`, and `ERROR` entries (even in release builds)
/// in a bounded ring buffer and optionally appends them to a rotating log file
/// under the app's support directory.
/// WHY: Release builds previously dropped every `printINFO`/`printERROR` call,
/// making Android/Linux playlist download and playback issues impossible to
/// diagnose on-device without a USB cable and `adb logcat`.
class AppLogService {
  AppLogService({
    this.maxEntries = 2000,
    this.maxFileBytes = 1024 * 1024,
    ExportService? exportService,
  }) : _exportService = exportService ?? ExportService();

  static final AppLogService instance = AppLogService();

  final int maxEntries;
  final int maxFileBytes;
  final ExportService _exportService;

  final ListQueue<String> _entries = ListQueue<String>();
  File? _logFile;

  /// Configures persistent rotating file logging inside [directoryPath]/logs.
  Future<void> init(String directoryPath) async {
    try {
      final logsDir = Directory(p.join(directoryPath, 'logs'));
      if (!await logsDir.exists()) {
        await logsDir.create(recursive: true);
      }
      _logFile = File(p.join(logsDir.path, 'harmony_music.log'));
      if (await _logFile!.exists() &&
          await _logFile!.length() > maxFileBytes) {
        final previous = File(p.join(logsDir.path, 'harmony_music.log.old'));
        if (await previous.exists()) await previous.delete();
        await _logFile!.rename(previous.path);
      }
    } catch (_) {
      // Never break app startup if the filesystem is unavailable.
      _logFile = null;
    }
  }

  /// Records a single log entry in memory and (if initialized) appends to disk.
  void log(String level, String tag, dynamic message, {DateTime? timestamp}) {
    final ts = (timestamp ?? DateTime.now()).toIso8601String();
    final line = '[$ts] [$level] [$tag] $message';
    if (_entries.length >= maxEntries) {
      _entries.removeFirst();
    }
    _entries.addLast(line);

    final file = _logFile;
    if (file != null) {
      try {
        file.writeAsStringSync('$line\n', mode: FileMode.append, flush: false);
      } catch (_) {
        // Ignore transient I/O errors to keep logging non-fatal.
      }
    }
  }

  /// Snapshot of all currently buffered log lines.
  List<String> get entries => List<String>.unmodifiable(_entries);

  /// Clears in-memory log entries and truncates the active log file.
  Future<void> clear() async {
    _entries.clear();
    final file = _logFile;
    if (file != null && await file.exists()) {
      try {
        await file.writeAsString('');
      } catch (_) {}
    }
  }

  /// Formats the diagnostic header and all buffered/persisted log entries.
  String buildExportContent({String? appVersion}) {
    final header = StringBuffer()
      ..writeln('=== Harmony Music Diagnostic Logs ===')
      ..writeln('Exported: ${DateTime.now().toIso8601String()}')
      ..writeln('Platform: ${Platform.operatingSystem} '
          '(${Platform.operatingSystemVersion})')
      ..writeln('Dart: ${Platform.version}');
    if (appVersion != null && appVersion.trim().isNotEmpty) {
      header.writeln('App Version: $appVersion');
    }
    header.writeln('Buffered Entries: ${_entries.length}');
    header.writeln('=====================================');
    header.writeln();

    final body = _entries.isNotEmpty
        ? _entries.join('\n')
        : '(no log entries recorded yet)';
    return '$header$body\n';
  }

  /// Writes logs to `hm-logs-yyyy-MM-dd-HH-mm-ss.log` in a writable directory.
  ///
  /// Uses [targetDirectory] when provided, otherwise resolves the platform
  /// export directory via [ExportService]. Works on Android, iOS, Linux,
  /// Windows, and macOS.
  Future<File> exportLogs({
    String? targetDirectory,
    String? appVersion,
    DateTime? now,
  }) async {
    final dir = await _exportService.resolveExportDirectory(targetDirectory);
    final ts = now ?? DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final fileName = 'hm-logs-${ts.year}-${two(ts.month)}-${two(ts.day)}-'
        '${two(ts.hour)}-${two(ts.minute)}-${two(ts.second)}.log';
    final outFile = File(p.join(dir.path, fileName));
    await outFile.writeAsString(
      buildExportContent(appVersion: appVersion),
      encoding: const SystemEncoding(),
    );
    return outFile;
  }
}
