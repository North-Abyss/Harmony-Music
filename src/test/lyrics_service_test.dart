import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harmonymusic/services/lyrics_provider.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory hiveDir;

  setUp(() async {
    hiveDir = await Directory.systemTemp.createTemp('hm_lyrics_hive_');
    Hive.init(hiveDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await hiveDir.exists()) await hiveDir.delete(recursive: true);
  });

  const query = TrackQuery(
    id: 'song-1',
    title: 'Song',
    artist: 'Artist',
    durationSeconds: 180,
  );

  test('getLyrics uses the first non-empty provider and caches the result',
      () async {
    final primary = _StubProvider(
      id: 'primary',
      result: LyricsResult(
        synced: '[00:01.00]Hi',
        plain: 'Hi',
        providerId: 'primary',
      ),
    );
    final fallback = _StubProvider(
      id: 'fallback',
      result: LyricsResult(
        synced: '',
        plain: 'Should not be used',
        providerId: 'fallback',
      ),
    );
    final service = LyricsService(providers: [primary, fallback]);

    final first = await service.getLyrics(query);
    final second = await service.getLyrics(query);

    expect(first?['synced'], '[00:01.00]Hi');
    expect(second, first);
    expect(primary.calls, 1);
    expect(fallback.calls, 0);
  });

  test('getLyrics falls back when the first provider has no lyrics', () async {
    final primary = _StubProvider(id: 'primary', result: null);
    final fallback = _StubProvider(
      id: 'fallback',
      result: LyricsResult(
        synced: '',
        plain: 'Fallback lyrics',
        providerId: 'fallback',
      ),
    );
    final service = LyricsService(providers: [primary, fallback]);

    final result = await service.getLyrics(query);

    expect(result?['plainLyrics'], 'Fallback lyrics');
    expect(result?['providerId'], 'fallback');
    expect(primary.calls, 1);
    expect(fallback.calls, 1);
  });

  test('searchLyrics includes cached translated variants and caps at 10',
      () async {
    final box = await Hive.openBox('lyrics');
    for (var i = 0; i < 12; i++) {
      await box.put('song-1_translated_$i', {
        "synced": "",
        "plainLyrics": "Translated $i",
        "providerId": "translated_mymemory_en",
        "language": "en",
      });
    }
    await box.close();

    final service = LyricsService(
      providers: [_StubProvider(id: 'primary', result: null)],
    );
    final results = await service.searchLyrics(query, songId: 'song-1');

    expect(results.length, 10);
    expect(
      results.every((r) => r.providerId == 'translated_mymemory_en'),
      isTrue,
    );
  });

  test('forceReload bypasses the cached lyrics and re-queries providers',
      () async {
    var call = 0;
    final provider = _StubProvider(
      id: 'primary',
      result: null,
      onFetch: () {
        call++;
        return LyricsResult(
          synced: '',
          plain: 'Result $call',
          providerId: 'primary',
        );
      },
    );
    final service = LyricsService(providers: [provider]);

    final cached = await service.getLyrics(query);
    final refreshed = await service.getLyrics(query, forceReload: true);

    expect(cached?['plainLyrics'], 'Result 1');
    expect(refreshed?['plainLyrics'], 'Result 2');
    expect(call, 2);
  });

  test('searchLyrics ranks exact artist and title match first', () async {
    final provider = _StubProvider(
      id: 'lrclib',
      result: null,
      searchResults: [
        LyricsResult(
          synced: '[00:01.00] wrong 1',
          plain: 'wrong 1',
          providerId: 'lrclib',
          trackName: 'Stay (Contemporary)',
          artistName: "Shakespeare's Sister",
          duration: 326,
        ),
        LyricsResult(
          synced: '[00:01.00] wrong 2',
          plain: 'wrong 2',
          providerId: 'lrclib',
          trackName: 'All Of Me (Rumba - Contemporary)',
          artistName: 'John Legend',
          duration: 325,
        ),
        LyricsResult(
          synced: '[00:01.00] exact',
          plain: 'exact',
          providerId: 'lrclib',
          trackName: 'コンテンポラリーダンス - Contemporary Dance',
          artistName: 'PompadollS',
          duration: 247,
        ),
      ],
    );
    final service = LyricsService(providers: [provider]);
    final results = await service.searchLyrics(
      const TrackQuery(
        id: '9aQPAEo_iUI',
        title: 'コンテンポラリーダンス - Contemporary Dance',
        artist: 'PompadollS',
        durationSeconds: 247,
      ),
    );

    expect(results.first.artistName, 'PompadollS');
    expect(results.first.trackName, contains('Contemporary Dance'));
  });

  test('searchLyrics always places original matches before translated copies',
      () async {
    final provider = _StubProvider(
      id: 'lrclib',
      result: null,
      searchResults: [
        LyricsResult(
          synced: '[00:01.00] translated',
          plain: 'translated',
          providerId: 'translated_mymemory_en',
          trackName: 'コンテンポラリーダンス - Contemporary Dance',
          artistName: 'PompadollS',
          duration: 247,
        ),
        LyricsResult(
          synced: '[00:01.00] original',
          plain: 'original',
          providerId: 'lrclib',
          trackName: 'contemporary dance',
          artistName: 'Other Artist',
          duration: 200,
        ),
      ],
    );
    final service = LyricsService(providers: [provider]);
    final results = await service.searchLyrics(
      const TrackQuery(
        id: '9aQPAEo_iUI',
        title: 'コンテンポラリーダンス - Contemporary Dance',
        artist: 'PompadollS',
        durationSeconds: 247,
      ),
    );

    expect(results.first.providerId, 'lrclib');
    expect(results.last.providerId, startsWith('translated_'));
  });
}

class _StubProvider implements LyricsProvider {
  _StubProvider({
    required this.id,
    required this.result,
    this.onFetch,
    this.searchResults = const [],
  });

  @override
  final String id;

  final LyricsResult? result;
  final LyricsResult? Function()? onFetch;
  final List<LyricsResult> searchResults;
  int calls = 0;

  @override
  String get displayName => id;

  @override
  Future<List<LyricsResult>> search(TrackQuery query,
      {String? queryText}) async {
    return searchResults;
  }

  @override
  Future<LyricsResult?> fetch(TrackQuery query) async {
    calls++;
    return onFetch?.call() ?? result;
  }
}
