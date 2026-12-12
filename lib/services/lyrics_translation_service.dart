import 'package:dio/dio.dart';
import 'package:hive/hive.dart';

/// A translation back-end for lyric text.
abstract class TranslationProvider {
  String get id;
  String get displayName;

  /// True when text leaves the device — the UI must only call this on an
  /// explicit user action, never automatically on song change.
  bool get sendsTextOffDevice;

  Future<List<String>> translateLines(
    List<String> lines, {
    required String source,
    required String target,
  });
}

/// LibreTranslate (AGPL-3.0, self-hostable, Argos engine).
///
/// WHAT: Sends a batch of lyric lines to `POST /translate` and returns the
/// translated lines in the same order.
/// WHY: Batch translation needs only one request per song and the endpoint is
/// self-hostable, so privacy-conscious users can point it at their own server.
/// Public mirrors are volunteer-run and unstable, so the URL is configurable.
class LibreTranslateProvider implements TranslationProvider {
  LibreTranslateProvider({
    Dio? dio,
    this.endpoint = 'https://translate.fedilab.app',
    this.apiKey = '',
  }) : _dio = dio ?? Dio();

  final Dio _dio;
  final String endpoint;
  final String apiKey;

  @override
  String get id => 'libretranslate';

  @override
  String get displayName => 'LibreTranslate';

  @override
  bool get sendsTextOffDevice => true;

  @override
  Future<List<String>> translateLines(
    List<String> lines, {
    required String source,
    required String target,
  }) async {
    if (lines.isEmpty) return const [];

    final body = <String, dynamic>{
      'q': lines,
      'source': source,
      'target': target,
      'format': 'text',
      if (apiKey.isNotEmpty) 'api_key': apiKey,
    };
    final response = await _dio.post(
      endpoint.replaceFirst(RegExp(r'/?$'), '/translate'),
      data: body,
      options: Options(
        headers: const {'User-Agent': 'HarmonyMusic/1.13.4'},
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
      ),
    );

    final translated = response.data is Map
        ? response.data['translatedText']
        : null;
    if (translated is List) {
      return translated.map((line) => line.toString()).toList();
    }
    if (translated is String) {
      return translated.split('\n');
    }
    throw const FormatException('Unexpected LibreTranslate response');
  }
}

/// Opt-in lyric translation with local caching.
///
/// WHAT: Parses LRC/plain lyrics, translates only the text lines (keeping
/// timestamps intact) and caches the result per song/provider/language.
/// WHY: Users asked for English translation of songs whose lyrics exist in
/// another language. Translation is deliberately a separate, explicit action —
/// lyrics are copyrighted and this service may send them to a third party.
class LyricsTranslationService {
  LyricsTranslationService({TranslationProvider? provider, Dio? dio})
      : provider = provider ?? LibreTranslateProvider(dio: dio);

  static final instance = LyricsTranslationService();

  TranslationProvider provider;
  String targetLanguage = 'en';

  /// Rebuilds lyrics from a translated copy, preserving original timestamps.
  ///
  /// WHAT: Pairs each non-empty lyric line with its translation and returns
  /// the reassembled LRC/plain text.
  /// WHY: Keeps synced playback working after translation — only text changes.
  static String reassemble(String source, List<String> translatedLines) {
    final translated = translatedLines.toList();
    final buffer = StringBuffer();
    var index = 0;
    for (final line in source.split(RegExp(r'\r?\n'))) {
      final match = RegExp(r'^(\[\d{1,2}:\d{2}(?:[.:]\d{1,3})?\])?(.*)$')
          .firstMatch(line);
      final timestamp = match?.group(1) ?? '';
      final text = match?.group(2) ?? line;
      if (text.trim().isEmpty) {
        buffer.writeln(line);
        continue;
      }
      final replacement = index < translated.length
          ? translated[index]
          : text;
      index++;
      buffer.writeln('$timestamp$replacement');
    }
    return buffer.toString().trimRight();
  }

  Future<String?> translateLyrics(
    String lyrics, {
    required String songId,
    String? target,
  }) async {
    if (lyrics.trim().isEmpty || lyrics.trim() == 'NA') return null;

    final resolvedTarget = target ?? targetLanguage;
    final cacheKey = '$songId|${provider.id}|$resolvedTarget';
    final box = await Hive.openBox('lyricsTranslations');
    try {
      final cached = box.get(cacheKey);
      if (cached is String && cached.isNotEmpty) return cached;

      final lines = <String>[];
      for (final line in lyrics.split(RegExp(r'\r?\n'))) {
        final match = RegExp(r'^(\[\d{1,2}:\d{2}(?:[.:]\d{1,3})?\])?(.*)$')
            .firstMatch(line);
        final text = (match?.group(2) ?? line).trim();
        if (text.isNotEmpty) lines.add(text);
      }
      if (lines.isEmpty) return null;

      final translated = await provider.translateLines(
        lines,
        source: 'auto',
        target: resolvedTarget,
      );
      final result = reassemble(lyrics, translated);
      await box.put(cacheKey, result);
      return result;
    } finally {
      if (box.isOpen) await box.close();
    }
  }
}
