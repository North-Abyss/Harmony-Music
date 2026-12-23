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
        headers: const {'User-Agent': 'HarmonyMusic/1.13.5'},
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
      ),
    );

    final translated =
        response.data is Map ? response.data['translatedText'] : null;
    if (translated is List) {
      return translated.map((line) => line.toString()).toList();
    }
    if (translated is String) {
      return translated.split('\n');
    }
    throw const FormatException('Unexpected LibreTranslate response');
  }
}

/// MyMemory public translation API — fallback when LibreTranslate mirrors fail.
///
/// WHAT: Translates each line via `GET /get?langpair=...` (500-byte per-query
/// limit) and returns the lines in order.
/// WHY: Several LibreTranslate mirrors now require an API key or are dead;
/// MyMemory is free and keyless. It is only used after an explicit user action
/// and every submitted segment is retained by the provider, so this remains
/// an opt-in path with a visible provider name.
class MyMemoryProvider implements TranslationProvider {
  MyMemoryProvider({Dio? dio, this.endpoint = defaultEndpoint})
      : _dio = dio ?? Dio();

  final Dio _dio;
  final String endpoint;
  static const defaultEndpoint = 'https://api.mymemory.translated.net/get';

  @override
  String get id => 'mymemory';

  @override
  String get displayName => 'MyMemory';

  @override
  bool get sendsTextOffDevice => true;

  @override
  Future<List<String>> translateLines(
    List<String> lines, {
    required String source,
    required String target,
  }) async {
    if (lines.isEmpty) return const [];
    final langPair = '${source == 'auto' ? 'autodetect' : source}|$target';
    final translated = <String>[];
    for (final line in lines) {
      try {
        final response = await _dio.get(
          endpoint,
          queryParameters: {'q': line, 'langpair': langPair},
          options: Options(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 15),
            validateStatus: (status) => status != null && status < 500,
          ),
        );
        final data = response.data;
        final responseStatus =
            data is Map ? int.tryParse('${data['responseStatus']}') : null;
        final responseData = data is Map ? data['responseData'] : null;
        final rawText = responseData is Map
            ? responseData['translatedText']?.toString().trim()
            : null;
        final isErrorText = rawText == null ||
            rawText.isEmpty ||
            (responseStatus != null && responseStatus != 200) ||
            rawText.toUpperCase().contains('PLEASE SELECT TWO DISTINCT LANGUAGES') ||
            rawText.toUpperCase().contains('MYMEMORY WARNING') ||
            rawText.toUpperCase().contains('INVALID LANGUAGE PAIR') ||
            rawText.toUpperCase().contains('NO QUERY SPECIFIED');
        translated.add(isErrorText ? line : rawText);
      } catch (_) {
        translated.add(line);
      }
    }
    return translated;
  }
}

/// Opt-in lyric translation with local caching and provider fallback.
///
/// WHAT: Parses LRC/plain lyrics, translates only the text lines (keeping
/// timestamps intact), tries each provider in order and caches the result per
/// song/provider/language.
/// WHY: Users asked for English translation of songs whose lyrics exist in
/// another language. Translation is deliberately a separate, explicit action —
/// lyrics are copyrighted and this service may send them to a third party.
class LyricsTranslationService {
  LyricsTranslationService({
    TranslationProvider? provider,
    List<TranslationProvider>? providers,
    Dio? dio,
  }) : _providers = providers ??
            (provider != null
                ? [provider]
                : [
                    LibreTranslateProvider(dio: dio),
                    MyMemoryProvider(dio: dio),
                  ]);

  static final instance = LyricsTranslationService();

  final List<TranslationProvider> _providers;

  List<TranslationProvider> get providers => List.unmodifiable(_providers);
  TranslationProvider get provider => _providers.first;
  String targetLanguage = 'en';

  /// Provider that produced the most recent translation (for cache keys/UI).
  String? lastProviderId;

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
      final replacement = index < translated.length ? translated[index] : text;
      index++;
      buffer.writeln('$timestamp$replacement');
    }
    return buffer.toString().trimRight();
  }

  /// Removes every cached translation for [songId] (synced and plain).
  ///
  /// Called whenever the user switches lyrics source, reloads, imports a local
  /// file, or picks a different match so stale translations never leak across.
  Future<void> clearTranslationsForSong(String songId) async {
    try {
      final box = await Hive.openBox('lyricsTranslations');
      final staleKeys = box.keys
          .where(
            (key) =>
                key is String &&
                (key.startsWith('$songId|') ||
                    key.startsWith('${songId}_synced|') ||
                    key.startsWith('${songId}_plain|')),
          )
          .toList();
      if (staleKeys.isNotEmpty) {
        await box.deleteAll(staleKeys);
      }
    } catch (_) {}
    try {
      final lyricsBox = await Hive.openBox('lyrics');
      final staleLyricsKeys = lyricsBox.keys
          .where(
            (key) => key is String && key.startsWith('${songId}_translated_'),
          )
          .toList();
      if (staleLyricsKeys.isNotEmpty) {
        await lyricsBox.deleteAll(staleLyricsKeys);
      }
    } catch (_) {}
  }

  Future<String?> translateLyrics(
    String lyrics, {
    required String songId,
    String? target,
  }) async {
    if (lyrics.trim().isEmpty || lyrics.trim() == 'NA') return null;

    final resolvedTarget = target ?? targetLanguage;
    final box = await Hive.openBox('lyricsTranslations');
    try {
      for (final candidate in _providers) {
        final key = '$songId|${candidate.id}|$resolvedTarget';
        final cached = box.get(key);
        if (cached is String && cached.isNotEmpty) return cached;
      }

      final lines = <String>[];
      for (final line in lyrics.split(RegExp(r'\r?\n'))) {
        final match = RegExp(r'^(\[\d{1,2}:\d{2}(?:[.:]\d{1,3})?\])?(.*)$')
            .firstMatch(line);
        final text = (match?.group(2) ?? line).trim();
        if (text.isNotEmpty) lines.add(text);
      }
      if (lines.isEmpty) return null;

      List<String>? translated;
      TranslationProvider? used;
      for (final candidate in _providers) {
        try {
          translated = await candidate.translateLines(
            lines,
            source: 'auto',
            target: resolvedTarget,
          );
          if (translated.isNotEmpty) {
            used = candidate;
            break;
          }
        } catch (_) {
          // Try the next provider. The UI reports only the final failure.
        }
      }
      if (translated == null || used == null) {
        throw StateError('All translation providers failed');
      }
      lastProviderId = used.id;

      final result = reassemble(lyrics, translated);
      await box.put('$songId|${used.id}|$resolvedTarget', result);
      return result;
    } catch (_) {
      rethrow;
    }
  }
}
