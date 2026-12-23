import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harmonymusic/services/lyrics_provider.dart';
import 'package:harmonymusic/services/lyrics_translation_service.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory hiveDir;

  setUp(() async {
    hiveDir = await Directory.systemTemp.createTemp('hm_translation_hive_');
    Hive.init(hiveDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await hiveDir.exists()) await hiveDir.delete(recursive: true);
  });

  test('reassemble preserves LRC timestamps and blank lines', () {
    const source = '[00:12.00]Hello\n\n[00:15.00]World';
    final result = LyricsTranslationService.reassemble(
      source,
      const ['Hola', 'Mundo'],
    );

    expect(result, '[00:12.00]Hola\n\n[00:15.00]Mundo');
  });

  test('sanitize removes replacement characters', () {
    expect(
      LyricsText.sanitize('bad\uFFFDtext'),
      'badtext',
    );
  });

  test('LibreTranslateProvider batches lines and keeps their order', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    Map<String, dynamic>? receivedBody;
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      receivedBody = jsonDecode(body) as Map<String, dynamic>;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'translatedText': ['Hola', 'Mundo'],
        'detectedLanguage': {'language': 'en', 'confidence': 0.9},
      }));
      await request.response.close();
    });

    final provider = LibreTranslateProvider(
      endpoint: 'http://${server.address.host}:${server.port}',
    );
    final translated = await provider.translateLines(
      const ['Hello', 'World'],
      source: 'auto',
      target: 'es',
    );

    expect(translated, ['Hola', 'Mundo']);
    expect(receivedBody?['q'], ['Hello', 'World']);
    expect(receivedBody?['source'], 'auto');
    expect(receivedBody?['target'], 'es');

    await server.close();
  });

  test('falls back to MyMemory when the primary provider fails', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'responseStatus': 200,
        'responseData': {'translatedText': 'Fallback translation'},
      }));
      request.response.close();
    });

    final service = LyricsTranslationService(
      providers: [
        _ThrowingTranslationProvider(),
        MyMemoryProvider(
          endpoint: 'http://${server.address.host}:${server.port}/get',
        ),
      ],
    );
    final result = await service.translateLyrics(
      'Hello',
      songId: 'fallback-song',
    );

    expect(result, 'Fallback translation');
    await server.close();
  });

  test('translateLyrics caches result per song, provider and target', () async {
    const lyrics = '[00:01.00]Hello\nWorld';
    final first = LyricsTranslationService(
      provider: _PrefixTranslationProvider(),
    );
    final translated = await first.translateLyrics(lyrics, songId: 'song-1');
    expect(translated, '[00:01.00]T:Hello\nT:World');

    // A second service whose provider would throw must still read the cache.
    final second = LyricsTranslationService(
      provider: _ThrowingTranslationProvider(),
    );
    expect(await second.translateLyrics(lyrics, songId: 'song-1'), translated);
  });

  test('MyMemoryProvider keeps original line on DISTINCT LANGUAGES error',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'responseStatus': 403,
        'responseData': {
          'translatedText': 'PLEASE SELECT TWO DISTINCT LANGUAGES',
        },
      }));
      request.response.close();
    });

    final provider = MyMemoryProvider(
      endpoint: 'http://${server.address.host}:${server.port}/get',
    );
    final result = await provider.translateLines(
      ['Already English lyric'],
      source: 'auto',
      target: 'en',
    );
    expect(result, ['Already English lyric']);
    await server.close();
  });

  test('clearTranslationsForSong removes stale synced and plain cache entries',
      () async {
    final service = LyricsTranslationService(
      provider: _PrefixTranslationProvider(),
    );
    await service.translateLyrics('Hello', songId: 'song-gc_synced');
    await service.translateLyrics('World', songId: 'song-gc_plain');

    final box = await Hive.openBox('lyricsTranslations');
    expect(box.keys.any((k) => '$k'.startsWith('song-gc_')), isTrue);

    await service.clearTranslationsForSong('song-gc');
    expect(box.keys.any((k) => '$k'.startsWith('song-gc_')), isFalse);
  });
}

class _PrefixTranslationProvider implements TranslationProvider {
  @override
  String get id => 'fake-prefix';

  @override
  String get displayName => 'Fake';

  @override
  bool get sendsTextOffDevice => false;

  @override
  Future<List<String>> translateLines(
    List<String> lines, {
    required String source,
    required String target,
  }) async {
    return lines.map((line) => 'T:$line').toList();
  }
}

class _ThrowingTranslationProvider implements TranslationProvider {
  @override
  String get id => 'fake-prefix';

  @override
  String get displayName => 'Fake';

  @override
  bool get sendsTextOffDevice => false;

  @override
  Future<List<String>> translateLines(
    List<String> lines, {
    required String source,
    required String target,
  }) async {
    throw StateError('cached translation should have been used');
  }
}
