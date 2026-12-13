import 'package:audio_service/audio_service.dart';

import 'lyrics_provider.dart';

/// Backwards-compatible entry point for the player's lyrics lookup.
///
/// WHAT: Converts a playing `MediaItem` into a [TrackQuery] and delegates to
/// the selectable [LyricsService]. Returns the same map shape the UI expects.
/// WHY: Keeps the player UI unchanged while allowing users to pick an open
/// lyrics provider and fixes the Hive box that used to stay open on cache hits.
class SyncedLyricsService {
  SyncedLyricsService._();

  static Future<Map<String, dynamic>?> getSyncedLyrics(
    MediaItem song,
    int durInSec, {
    bool forceReload = false,
  }) async {
    final query = TrackQuery(
      id: song.id,
      title: song.title,
      artist: song.artist,
      album: song.album,
      durationSeconds: song.duration?.inSeconds ?? durInSec,
    );
    final result = await LyricsService.instance.getLyrics(
      query,
      forceReload: forceReload,
    );
    if (result == null) return null;
    return {
      "synced": LyricsText.sanitize(result["synced"] as String? ?? ''),
      "plainLyrics":
          LyricsText.sanitize(result["plainLyrics"] as String? ?? ''),
    };
  }
}
