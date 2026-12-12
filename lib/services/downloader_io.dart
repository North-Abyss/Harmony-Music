import 'dart:io';

import 'package:dio/dio.dart';

/// Result of a single song file download.
class SongFileDownloadResult {
  final String path;
  final int bytes;

  const SongFileDownloadResult({required this.path, required this.bytes});
}

/// Thin, testable wrapper around Dio's file download.
///
/// WHAT: Downloads [url] to [destinationPath] with the supplied headers,
/// reporting progress and returning the written byte count.
/// WHY: Keeps the HTTP part of song downloading independent of GetX/Hive so it
/// can be exercised against a local HTTP server in unit tests. Stream headers
/// (User-Agent/Referer/Cookie) are forwarded verbatim — omitting them is the
/// main reason YouTube stream URLs fail on mobile.
class SongFileDownloader {
  SongFileDownloader({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  Future<SongFileDownloadResult> download({
    required String url,
    required String destinationPath,
    Map<String, String> headers = const {},
    void Function(int count, int total)? onProgress,
  }) async {
    final file = File(destinationPath);
    if (await file.exists()) await file.delete();
    await file.parent.create(recursive: true);

    await _dio.download(
      url,
      destinationPath,
      options: Options(headers: headers),
      onReceiveProgress: onProgress,
    );

    return SongFileDownloadResult(
      path: destinationPath,
      bytes: await file.length(),
    );
  }
}
