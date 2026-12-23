import 'dart:io';

import 'package:dio/dio.dart';

/// Result of a single song file download.
class SongFileDownloadResult {
  final String path;
  final int bytes;

  const SongFileDownloadResult({required this.path, required this.bytes});
}

/// Thin, testable wrapper around Dio's file download with finite-range chunking.
///
/// WHAT: Downloads [url] to [destinationPath] with the supplied headers,
/// reporting progress and returning the written byte count. If the server
/// rejects an open-ended GET/range with HTTP 403 (as YouTube `googlevideo.com`
/// does for `VISIONOS` and `IOS` streams), automatically falls back to finite
/// `Range: bytes=start-end` chunks (HTTP 206).
class SongFileDownloader {
  SongFileDownloader({Dio? dio, this.chunkSizeBytes = 512 * 1024})
      : _dio = dio ?? Dio();

  final Dio _dio;
  final int chunkSizeBytes;

  Future<SongFileDownloadResult> download({
    required String url,
    required String destinationPath,
    Map<String, String> headers = const {},
    int? expectedBytes,
    void Function(int count, int total)? onProgress,
  }) async {
    final file = File(destinationPath);
    if (await file.exists()) await file.delete();
    await file.parent.create(recursive: true);

    try {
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
    } on DioException catch (error) {
      if (error.response?.statusCode != 403) rethrow;
      if (await file.exists()) await file.delete();
      return downloadChunked(
        url: url,
        destinationPath: destinationPath,
        headers: headers,
        expectedBytes: expectedBytes,
        onProgress: onProgress,
      );
    }
  }

  /// Downloads [url] sequentially using finite `Range: bytes=start-end` headers.
  Future<SongFileDownloadResult> downloadChunked({
    required String url,
    required String destinationPath,
    Map<String, String> headers = const {},
    int? expectedBytes,
    void Function(int count, int total)? onProgress,
  }) async {
    final file = File(destinationPath);
    if (await file.exists()) await file.delete();
    await file.parent.create(recursive: true);

    final cleanHeaders = Map<String, String>.from(headers)
      ..removeWhere((key, _) => key.toLowerCase() == 'range');

    final sink = file.openWrite(mode: FileMode.writeOnly);
    var offset = 0;
    int? totalBytes = (expectedBytes != null && expectedBytes > 0)
        ? expectedBytes
        : null;

    try {
      while (true) {
        final end = totalBytes != null
            ? ((offset + chunkSizeBytes - 1 < totalBytes - 1)
                ? offset + chunkSizeBytes - 1
                : totalBytes - 1)
            : offset + chunkSizeBytes - 1;

        final response = await _dio.get<List<int>>(
          url,
          options: Options(
            responseType: ResponseType.bytes,
            headers: {
              ...cleanHeaders,
              'Range': 'bytes=$offset-$end',
            },
            validateStatus: (status) =>
                status != null && (status == 200 || status == 206),
          ),
        );

        final data = response.data ?? const <int>[];
        if (data.isEmpty) break;
        sink.add(data);
        offset += data.length;

        final contentRange = response.headers.value('content-range');
        if (contentRange != null) {
          final slashIdx = contentRange.lastIndexOf('/');
          if (slashIdx != -1) {
            final parsedTotal =
                int.tryParse(contentRange.substring(slashIdx + 1).trim());
            if (parsedTotal != null && parsedTotal > 0) {
              totalBytes = parsedTotal;
            }
          }
        } else if (response.statusCode == 200) {
          totalBytes = offset;
        }

        if (onProgress != null && totalBytes != null && totalBytes > 0) {
          onProgress(offset, totalBytes);
        }

        if (totalBytes != null && offset >= totalBytes) break;
        if (response.statusCode == 200) break;
        if (data.length < (end - (offset - data.length) + 1)) break;
      }
      await sink.flush();
      await sink.close();
      return SongFileDownloadResult(
        path: destinationPath,
        bytes: await file.length(),
      );
    } catch (_) {
      await sink.close();
      if (await file.exists()) await file.delete();
      rethrow;
    }
  }
}
