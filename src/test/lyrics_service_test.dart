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
}

class _StubProvider implements LyricsProvider {
  _StubProvider({required this.id, required this.result, this.onFetch});

  @override
  final String id;

  final LyricsResult? result;
  final LyricsResult? Function()? onFetch;
  int calls = 0;

  @override
  String get displayName => id;

  @override
  Future<List<LyricsResult>> search(TrackQuery query) async => const [];

  @override
  Future<LyricsResult?> fetch(TrackQuery query) async {
    calls++;
    return onFetch?.call() ?? result;
  }
}
