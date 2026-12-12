import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Result of a batch export operation.
///
/// WHAT: Counts successful/skipped/failed copies and keeps human-readable
/// reasons for each failure so the caller can report them without throwing.
/// WHY: Export used to copy files one-by-one on the UI thread with no error
/// handling; on desktop an Android-only default path made every copy fail
/// silently. A value result makes both progress and failure observable.
class ExportOutcome {
  final int exported;
  final int skipped;
  final List<String> errors;

  const ExportOutcome({
    required this.exported,
    this.skipped = 0,
    this.errors = const [],
  });

  int get failed => errors.length;
  int get total => exported + skipped + failed;
  bool get isFullySuccessful => errors.isEmpty && skipped == 0;
}

/// Exception thrown when no usable export directory can be resolved.
class ExportDirectoryException implements Exception {
  final String message;
  const ExportDirectoryException(this.message);

  @override
  String toString() => 'ExportDirectoryException: $message';
}

/// Platform-aware service for exporting downloaded songs.
///
/// WHAT: Resolves an export directory per platform, scans the app download
/// directory and copies files with conflict-safe names and per-file progress.
/// WHY: Keeps mobile and desktop behaviour identical and keeps GetX/UI out of
/// the file-copy logic so it can be unit tested with temporary directories.
class ExportService {
  ExportService({
    Future<Directory?> Function()? downloadsProvider,
    Future<Directory?> Function()? documentsProvider,
    Future<Directory?> Function()? externalProvider,
    bool Function()? isMobile,
  })  : _downloadsProvider = downloadsProvider ?? getDownloadsDirectory,
        _documentsProvider =
            documentsProvider ?? getApplicationDocumentsDirectory,
        _externalProvider = externalProvider ?? getExternalStorageDirectory,
        _isMobile = isMobile ?? _defaultIsMobile;

  final Future<Directory?> Function() _downloadsProvider;
  final Future<Directory?> Function() _documentsProvider;
  final Future<Directory?> Function() _externalProvider;
  final bool Function() _isMobile;

  static bool _defaultIsMobile() =>
      Platform.isAndroid || Platform.isIOS || Platform.isFuchsia;

  /// Returns a usable export directory, preferring the user's saved choice.
  ///
  /// WHAT: Uses [configuredPath] when it exists or can be created; otherwise
  /// falls back to Downloads (desktop) or external storage/documents (mobile).
  /// WHY: A hardcoded `/storage/emulated/0/Music` only exists on Android and
  /// made the desktop export silently copy into a non-existent path.
  Future<Directory> resolveExportDirectory([String? configuredPath]) async {
    final configured = configuredPath?.trim() ?? '';
    if (configured.isNotEmpty && configured != '/') {
      final candidate = Directory(configured);
      if (await candidate.exists()) return candidate;
      try {
        await candidate.create(recursive: true);
        return candidate;
      } catch (_) {
        // Fall through to a platform default below.
      }
    }

    Directory? fallback;
    if (_isMobile()) {
      fallback = await _safeCall(_externalProvider);
      fallback ??= await _safeCall(_documentsProvider);
    } else {
      fallback = await _safeCall(_downloadsProvider);
      fallback ??= await _safeCall(_documentsProvider);
    }

    if (fallback == null) {
      throw const ExportDirectoryException(
        'Could not resolve a writable export directory',
      );
    }
    if (!await fallback.exists()) {
      await fallback.create(recursive: true);
    }
    return fallback;
  }

  Future<Directory?> _safeCall(Future<Directory?> Function() provider) async {
    try {
      return await provider();
    } catch (_) {
      return null;
    }
  }

  /// Lists the exported/downloaded files inside [downloadDirectory].
  ///
  /// WHAT: Returns only regular files, ignoring nested directories.
  /// WHY: The old scanner passed directory entities to `File.copy`, which
  /// threw on any subfolder and aborted the whole export.
  List<FileSystemEntity> scanDownloadedFiles(String downloadDirectory) {
    final dir = Directory(downloadDirectory);
    if (!dir.existsSync()) return const [];
    return dir.listSync(recursive: false).whereType<File>().toList(
          growable: false,
        );
  }

  /// Copies [sourcePaths] into [destinationPath] without overwriting files.
  ///
  /// WHAT: Skips missing sources, appends ` (1)`, ` (2)` etc. on name clashes,
  /// and reports progress after each file. Never throws for a single bad file.
  /// WHY: Desktop and mobile both need the same predictable, non-destructive
  /// behaviour and a progress value that starts at 0 (not -1).
  Future<ExportOutcome> exportFiles(
    Iterable<String> sourcePaths,
    String destinationPath, {
    void Function(int done, int total)? onProgress,
  }) async {
    final destination = Directory(destinationPath);
    if (!await destination.exists()) {
      await destination.create(recursive: true);
    }

    final sources = sourcePaths.toList(growable: false);
    final errors = <String>[];
    var exported = 0;
    var skipped = 0;
    var processed = 0;

    for (final sourcePath in sources) {
      try {
        final source = File(sourcePath);
        if (!await source.exists()) {
          skipped++;
        } else {
          final name = await _uniqueName(destination, p.basename(sourcePath));
          await source.copy(p.join(destination.path, name));
          exported++;
        }
      } catch (error) {
        errors.add('$sourcePath: $error');
      }
      processed++;
      onProgress?.call(processed, sources.length);
    }

    return ExportOutcome(
      exported: exported,
      skipped: skipped,
      errors: errors,
    );
  }

  Future<String> _uniqueName(Directory destination, String baseName) async {
    var name = baseName;
    var counter = 1;
    final extension = p.extension(baseName);
    final stem = p.basenameWithoutExtension(baseName);
    while (await File(p.join(destination.path, name)).exists()) {
      name = '$stem ($counter)$extension';
      counter++;
    }
    return name;
  }
}
