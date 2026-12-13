import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harmonymusic/services/lyrics_provider.dart';

void main() {
  test('LyricsResult.isEmpty reflects both lyric fields', () {
    expect(
      LyricsResult(synced: '', plain: '   ', providerId: 'lrclib').isEmpty,
      isTrue,
    );
    expect(
      LyricsResult(synced: '[00:01.00]Hi', plain: '', providerId: 'lrclib')
          .isEmpty,
      isFalse,
    );
  });

  test('LrclibProvider fetches synced lyrics and identifies the client',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    String? userAgent;
    server.listen((request) async {
      userAgent = request.headers.value('user-agent');
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/get') {
        request.response.write(jsonEncode({
          'syncedLyrics': '[00:01.00]Hi',
          'plainLyrics': 'Hi',
          'language': 'en',
        }));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'error': 'not found'}));
      }
      await request.response.close();
    });

    final provider = LrclibProvider(
      baseUrl: 'http://${server.address.host}:${server.port}',
    );
    final result = await provider.fetch(const TrackQuery(
      id: 'song-1',
      title: 'Song',
      artist: 'Artist',
      durationSeconds: 180,
    ));

    expect(result, isNotNull);
    expect(result!.providerId, 'lrclib');
    expect(result.synced, '[00:01.00]Hi');
    expect(result.plain, 'Hi');
    expect(result.language, 'en');
    expect(userAgent, LrclibProvider.userAgent);

    await server.close();
  });

  test('LrclibProvider.search returns every match with metadata', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode([
        {
          'trackName': 'First',
          'artistName': 'Artist',
          'albumName': 'Album',
          // LRCLib returns the duration as a double in JSON.
          'duration': 180.0,
          'syncedLyrics': '[00:01.00]Hello',
          'plainLyrics': 'Hello',
        },
        {
          'trackName': 'Second',
          'artistName': 'Artist',
          'albumName': 'Other',
          'duration': 200,
          'syncedLyrics': null,
          'plainLyrics': 'Plain only',
        },
      ]));
      request.response.close();
    });

    final provider = LrclibProvider(
      baseUrl: 'http://${server.address.host}:${server.port}',
    );
    final results = await provider.search(const TrackQuery(
      id: 'song-1',
      title: 'Song',
      artist: 'Artist',
    ));

    expect(results, hasLength(2));
    expect(results.first.trackName, 'First');
    expect(results.first.synced, '[00:01.00]Hello');
    expect(results.last.trackName, 'Second');
    expect(results.last.synced, isEmpty);
    expect(results.last.plain, 'Plain only');

    await server.close();
  });

  test('searchLyrics tries title, artist and romanized query variants',
      () async {
    final recorder = _RecordingProvider();
    final service = LyricsService(providers: [recorder]);
    await service.searchLyrics(const TrackQuery(
      id: 'song-1',
      title: 'おどるポンポコリン - Odoru Ponpokorin',
      artist: 'Ado',
    ));

    expect(recorder.queries.length, greaterThanOrEqualTo(3));
    expect(
      recorder.queries.any((text) => text.contains('Odoru Ponpokorin')),
      isTrue,
    );
    expect(recorder.queries.any((text) => text == 'おどるポンポコリン'), isTrue);
  });

  test('LyricsService.setProvider reorders the provider chain', () {
    final service = LyricsService(
      providers: [LrclibProvider(), LyricsOvhProvider()],
    );
    expect(service.providerId, 'lrclib');
    service.setProvider('lyricsovh');
    expect(service.providerId, 'lyricsovh');
    expect(service.providers.map((p) => p.id).toList(), [
      'lyricsovh',
      'lrclib',
    ]);
  });
}

class _RecordingProvider implements LyricsProvider {
  final queries = <String>[];

  @override
  String get id => 'recorder';

  @override
  String get displayName => 'Recorder';

  @override
  Future<List<LyricsResult>> search(TrackQuery query,
      {String? queryText}) async {
    queries.add(queryText ?? '');
    return const [];
  }

  @override
  Future<LyricsResult?> fetch(TrackQuery query) async => null;
}
