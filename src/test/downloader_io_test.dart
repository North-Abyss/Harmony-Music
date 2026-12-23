import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harmonymusic/services/downloader.dart';
import 'package:harmonymusic/services/downloader_io.dart';

void main() {
  test(
      'forwards stream headers, overwrites stale partial file and reports bytes',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final seenHeaders = <String, String>{};
    server.listen((request) {
      seenHeaders['user-agent'] = request.headers.value('user-agent') ?? '';
      seenHeaders['referer'] = request.headers.value('referer') ?? '';
      request.response.headers.contentType = ContentType.binary;
      request.response.add(utf8.encode('audio-bytes'));
      request.response.close();
    });

    final temp = await Directory.systemTemp.createTemp('hm_download_test_');
    final path = '${temp.path}/song.m4a.part';
    await File(path).writeAsString('stale partial data');

    final progress = <int>[];
    final result = await SongFileDownloader().download(
      url: 'http://${server.address.host}:${server.port}/audio',
      destinationPath: path,
      headers: {
        'User-Agent': 'TestAgent',
        'Referer': 'https://www.youtube.com/',
      },
      onProgress: (count, total) => progress.add(count),
    );

    expect(result.bytes, utf8.encode('audio-bytes').length);
    expect(await File(path).readAsString(), 'audio-bytes');
    expect(seenHeaders['user-agent'], 'TestAgent');
    expect(seenHeaders['referer'], 'https://www.youtube.com/');
    expect(progress, isNotEmpty);

    await server.close();
    await temp.delete(recursive: true);
  });

  test('isCurrentSong compares by media id, not object identity', () {
    final downloader = Downloader();
    const playing =
        MediaItem(id: 'same-id', title: 'A', album: 'Album', artist: 'Artist');
    downloader.currentSong = playing;

    const rebuilt =
        MediaItem(id: 'same-id', title: 'A', album: 'Album', artist: 'Artist');
    const other =
        MediaItem(id: 'other-id', title: 'B', album: 'Album', artist: 'Artist');

    expect(downloader.isCurrentSong(playing), isTrue);
    expect(downloader.isCurrentSong(rebuilt), isTrue);
    expect(downloader.isCurrentSong(other), isFalse);
  });

  test('a failed download leaves no stale partial file behind', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      request.response.statusCode = HttpStatus.internalServerError;
      request.response.close();
    });

    final temp = await Directory.systemTemp.createTemp('hm_download_fail_');
    final path = '${temp.path}/song.m4a.part';
    await File(path).writeAsString('stale partial data');

    await expectLater(
      SongFileDownloader().download(
        url: 'http://${server.address.host}:${server.port}/audio',
        destinationPath: path,
      ),
      throwsA(anything),
    );
    expect(await File(path).exists(), isFalse);

    await server.close();
    await temp.delete(recursive: true);
  });

  test('falls back to finite-range HTTP 206 chunks when server returns 403',
      () async {
    final payload = List<int>.generate(2500, (i) => i % 251);
    final seenRanges = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      final range = request.headers.value('range');
      if (range == null || !RegExp(r'^bytes=\d+-\d+$').hasMatch(range)) {
        request.response.statusCode = HttpStatus.forbidden;
        request.response.close();
        return;
      }
      seenRanges.add(range);
      final parts = range.substring(6).split('-');
      final start = int.parse(parts[0]);
      final rawEnd = int.parse(parts[1]);
      final end = rawEnd < payload.length - 1 ? rawEnd : payload.length - 1;
      final slice = payload.sublist(start, end + 1);
      request.response.statusCode = HttpStatus.partialContent;
      request.response.headers.set(
        'content-range',
        'bytes $start-$end/${payload.length}',
      );
      request.response.headers.contentLength = slice.length;
      request.response.add(slice);
      request.response.close();
    });

    final temp = await Directory.systemTemp.createTemp('hm_download_chunked_');
    final path = '${temp.path}/song.m4a';
    final progress = <int>[];

    final result = await SongFileDownloader(chunkSizeBytes: 1000).download(
      url: 'http://${server.address.host}:${server.port}/audio',
      destinationPath: path,
      headers: const {'User-Agent': 'HarmonyTest/1.0'},
      onProgress: (count, total) => progress.add(count),
    );

    expect(result.bytes, payload.length);
    expect(await File(path).readAsBytes(), payload);
    expect(seenRanges, ['bytes=0-999', 'bytes=1000-1999', 'bytes=2000-2499']);
    expect(progress.last, payload.length);

    await server.close();
    await temp.delete(recursive: true);
  });
}
