import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harmonymusic/services/lyrics_provider.dart';
import 'package:harmonymusic/services/lyrics_translation_service.dart';

void main() {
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
}
