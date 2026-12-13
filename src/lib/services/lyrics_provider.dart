import 'package:dio/dio.dart';
import 'package:hive/hive.dart';

import '/utils/helper.dart';

/// Normalizes lyric text (drops replacement chars and unpaired surrogates).
class LyricsText {
  LyricsText._();

  static String sanitize(String input) {
    final cleaned = input.replaceAll('\uFFFD', '');
    return String.fromCharCodes(cleaned.runes);
  }
}

/// The track information needed to look up lyrics.
class TrackQuery {
  final String id;
  final String title;
  final String? artist;
  final String? album;
  final int durationSeconds;

  const TrackQuery({
    required this.id,
    required this.title,
    this.artist,
    this.album,
    this.durationSeconds = 0,
  });
}

/// A normalized lyric result from one provider.
class LyricsResult {
  final String synced;
  final String plain;
  final String providerId;
  final String? language;
  final DateTime fetchedAt;

  LyricsResult({
    required this.synced,
    required this.plain,
    required this.providerId,
    this.language,
    DateTime? fetchedAt,
  }) : fetchedAt = fetchedAt ?? DateTime.now();

  bool get isEmpty => synced.trim().isEmpty && plain.trim().isEmpty;

  Map<String, dynamic> toMap() => {
        "synced": LyricsText.sanitize(synced),
        "plainLyrics": LyricsText.sanitize(plain),
        "providerId": providerId,
        "language": language,
      };
}

/// A selectable, open lyrics source.
abstract class LyricsProvider {
  String get id;
  String get displayName;
  Future<LyricsResult?> fetch(TrackQuery query);
}

/// LRCLib — MIT-licensed, keyless, plain + synced (LRC) lyrics.
///
/// WHAT: Queries `/api/get` for an exact match then `/api/search` as fallback,
/// identifying the client with a User-Agent and honoring HTTP 429.
/// WHY: The previous implementation sent no User-Agent (lowest rate tier) and
/// ignored `Retry-After`, which could get the app rate-limited or banned.
class LrclibProvider implements LyricsProvider {
  LrclibProvider({Dio? dio, this.baseUrl = 'https://lrclib.net'})
      : _dio = dio ?? Dio();

  final Dio _dio;
  final String baseUrl;

  static const userAgent =
      'HarmonyMusic/1.13.4 (+https://github.com/North-Abyss/Harmony-Music)';

  @override
  String get id => 'lrclib';

  @override
  String get displayName => 'LRCLib';

  @override
  Future<LyricsResult?> fetch(TrackQuery query) async {
    final options = Options(headers: {'User-Agent': userAgent});

    if (query.durationSeconds > 0 && query.durationSeconds <= 3600) {
      final uri = Uri.parse(baseUrl).replace(
        path: '/api/get',
        queryParameters: {
          'artist_name': query.artist ?? '',
          'track_name': query.title,
          if (query.album != null && query.album!.isNotEmpty)
            'album_name': query.album!,
          'duration': '${query.durationSeconds}',
        },
      );
      try {
        final response = await _dio.getUri(uri, options: options);
        final result = _fromMap(response.data);
        if (result != null) return result;
      } on DioException catch (error) {
        await _handleRateLimit(error);
      }
    }

    final searchUri = Uri.parse(baseUrl).replace(
      path: '/api/search',
      queryParameters: {
        'q': '${query.title} ${query.artist ?? ''}'.trim(),
      },
    );
    try {
      final response = await _dio.getUri(searchUri, options: options);
      if (response.data is List && response.data.isNotEmpty) {
        final first = _fromMap(response.data.first);
        if (first != null) return first;
      }
    } on DioException catch (error) {
      await _handleRateLimit(error);
    }
    return null;
  }

  LyricsResult? _fromMap(dynamic data) {
    if (data is! Map) return null;
    final synced = data["syncedLyrics"] as String? ?? '';
    final plain = data["plainLyrics"] as String? ?? '';
    if (synced.trim().isEmpty && plain.trim().isEmpty) return null;
    return LyricsResult(
      synced: synced,
      plain: plain,
      providerId: id,
      language: data["language"] as String?,
    );
  }

  Future<void> _handleRateLimit(DioException error) async {
    if (error.response?.statusCode != 429) return;
    final retryAfter = error.response?.headers.value('retry-after');
    final seconds = int.tryParse(retryAfter ?? '') ?? 2;
    // Small jitter avoids a thundering herd if several songs are looked up.
    final jitter = (seconds * 0.3).round();
    await Future<void>.delayed(
      Duration(seconds: seconds + (jitter > 0 ? jitter : 0)),
    );
  }
}

/// lyrics.ovh — MIT-licensed plain-lyrics last resort.
///
/// WHAT: Plain lyrics only, fetched from `/v1/{artist}/{title}`.
/// WHY: It is a useful fallback when LRCLib has no match, but it is unofficial
/// and historically flaky, so it is always ordered after LRCLib and can be
/// disabled by removing it from the provider list.
class LyricsOvhProvider implements LyricsProvider {
  LyricsOvhProvider({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  @override
  String get id => 'lyricsovh';

  @override
  String get displayName => 'lyrics.ovh';

  @override
  Future<LyricsResult?> fetch(TrackQuery query) async {
    final artist = Uri.encodeComponent(query.artist ?? '');
    final title = Uri.encodeComponent(query.title);
    try {
      final response = await _dio.get(
        'https://api.lyrics.ovh/v1/$artist/$title',
        options: Options(
          headers: const {'User-Agent': LrclibProvider.userAgent},
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      final lyrics = response.data is Map ? response.data["lyrics"] : null;
      if (lyrics is String && lyrics.trim().isNotEmpty) {
        return LyricsResult(
          synced: '',
          plain: lyrics,
          providerId: id,
        );
      }
    } on DioException catch (error) {
      printERROR('lyrics.ovh failed: ${error.message}');
    }
    return null;
  }
}

/// Ordered lyrics lookup with Hive caching.
///
/// WHAT: Tries each enabled provider in order, caches the first non-empty
/// result in the `lyrics` box and always closes the box.
/// WHY: Lets users pick an open lyrics source and fixes the old cache-hit path
/// that returned without closing Hive.
class LyricsService {
  LyricsService({List<LyricsProvider>? providers})
      : _providers = providers ?? [LrclibProvider(), LyricsOvhProvider()];

  static final instance = LyricsService();

  final List<LyricsProvider> _providers;

  List<LyricsProvider> get providers => List.unmodifiable(_providers);
  String get providerId => _providers.first.id;

  void setProvider(String id) {
    final index = _providers.indexWhere((provider) => provider.id == id);
    if (index <= 0) return;
    final selected = _providers.removeAt(index);
    _providers.insert(0, selected);
  }

  Future<Map<String, dynamic>?> getLyrics(
    TrackQuery query, {
    bool forceReload = false,
  }) async {
    final box = await Hive.openBox('lyrics');
    try {
      final keys = [query.id, '${query.id}_$providerId'];
      if (!forceReload) {
        for (final key in keys) {
          final cached = box.get(key);
          if (cached != null) return _sanitizedMap(cached);
        }
      }

      for (final provider in _providers) {
        final result = await provider.fetch(query);
        if (result == null || result.isEmpty) continue;
        final data = result.toMap();
        await box.put('${query.id}_${provider.id}', data);
        return _sanitizedMap(data);
      }
      return null;
    } finally {
      if (box.isOpen) await box.close();
    }
  }

  Map<String, dynamic> _sanitizedMap(dynamic cached) {
    final map = Map<String, dynamic>.from(cached as Map);
    return {
      "synced": LyricsText.sanitize(map["synced"] as String? ?? ''),
      "plainLyrics": LyricsText.sanitize(map["plainLyrics"] as String? ?? ''),
      "providerId": map["providerId"] as String? ?? providerId,
    };
  }
}
