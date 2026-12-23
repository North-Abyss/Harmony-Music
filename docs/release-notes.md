# Harmony Music V1.13.5 🎵

### ⬇️ Downloads & Streaming Reliability
* **New `IOS_PRODUCER` InnerTube pipeline (from `yt-dlp` 2026.12+):** Resolves YouTube's 1 MiB `HTTP 403` download cutoff with direct `mp4a` streams — no PoToken or cookies required.
* **Chunked `HTTP 206` downloader & fallbacks:** Automatic finite-range chunked download fallback (`Range: bytes=start-end`) plus `LocalProxy` and `IOS` fallbacks.
* **Playlist download fixes:** Safe cross-platform filenames (no `(null)` or invalid chars), accurate progress counters, safe cancellation for shared queued tracks, no false "downloaded" states on partial failure, and `_supportDir` crash fix on Android.
* **Cross-platform diagnostic log export:** Export (and share on mobile) timestamped app logs including download, playback, and lyrics diagnostics from **Settings → Misc → Export diagnostic logs** (works in release builds too).

### 📝 Lyrics UX & Providers
* **New KuGou synced lyrics provider:** Strong Japanese / Korean / Chinese / Anime synced LRC coverage alongside **LRCLib** and **lyrics.ovh**.
* **Premium lyrics options sheet:** Centered rounded bottom sheet matching `SongInfoBottomSheet` with leading icons, source switcher, and active checkmarks.
* **Per-song sync offset (`-0.5s / +0.5s`):** Nudge slightly early/late LRC files into exact sync (persisted per song in Hive, tap offset to reset).
* **Soft, compact controls + `Icons.translate`:** Clean single-row pill bar that fits mobile and desktop screens without overlapping headers or lyrics.
* **Background translation & cache cleanup:** Non-blocking background translation with an inline chip spinner, MyMemory error-text filtering (`PLEASE SELECT TWO DISTINCT LANGUAGES`), original-before-translated ranking, exact artist/title scoring, stale translation garbage cleanup on source/match change, and Hive box / fixed-list crash fixes.
* **Translation language setting:** Choose English, Tamil, Spanish, French, German, Japanese, Hindi and more in Settings → Music & Playback.

### 🎨 UI & Build Fixes
* **Fixed UI overflows & red-X fallbacks:** Resolved duplicate `LyricsSwitch` overlap, Playlist header bottom overflow, Library Songs right overflow on narrow desktop windows, Library Playlists 2.9px bottom overflow, `playlist_placeholder.png` 404 URL, and missing cached thumbnail fallbacks.
* **Android Gradle 9.5 / AGP 9.3.1 compatibility:** Migrated `buildConfig` to `buildFeatures`, bumped `ndkVersion` to `28.2.13676358`, set plugin `compileSdkVersion 36`, and capped Gradle daemon heap to `-Xmx2048m`.
* **Developer tooling:** Added `--pub-get` to `run.sh`, updated `.vscode/launch.json` `cwd: "src"`, and passed **32/32** automated tests with **0** analyzer issues.

# Harmony Music V1.13.4 🎵
We are thrilled to release version 1.13.4, addressing the YouTube streaming 403 Forbidden bot challenges, restoring intelligent "Based on last interaction" Discover recommendations, and introducing play-success deferred caching!

### 🚀 YouTube Streaming & Bot Bypass (`yt-dlp` Architecture)
* **InnerTube VISIONOS Pipeline:** Integrated `yt-dlp`'s visionOS InnerTube client architecture with automated session cookie extraction and persistent `visitorData` token management to completely bypass bot detection and 403 Forbidden responses.
* **Secondary TVHTML5 Samsung Fallback:** Added `yt-dlp`'s Samsung TV client fallback to seamlessly handle specialized tracks and videos flagged as "Made for kids".
* **Enhanced LocalProxy Range Streaming:** Upgraded internal streaming proxy with complete cookie forwarding and range seeking for desktop and mobile platforms.

### 🛡️ Play-Success Caching & Stability
* **Deferred Stream Caching:** URLs are only cached once audio playback is actively playing and confirmed healthy, preventing stale/dead URLs from being reused.
* **Transparent Cache Eviction:** If an expired stream or 403 error is detected, the cache is automatically evicted and the track is refetched seamlessly.
* **Isolate Safety:** Eliminated unsendable closure references and UI binding errors in background tasks.

### 🎧 Discover & Recommendations Restored
* **Dynamic Tab Parsing:** Resolved the "Based on last interaction" Discover issue caused by YouTube's newly added Comments tab by dynamically locating the Related endpoint (`MPTR...`).
* **Universal Playback Trigger:** Any song played across the app (search, playlist, album, or queue) now actively updates your personalized Discover feed.

*Special thanks to open-source reference implementations [`yt-dlp`](https://github.com/yt-dlp/yt-dlp) and [`ytdlnis`](https://github.com/deniscerri/ytdlnis)!*
*Thank you to all our users and contributors! ❤️*
*(Educational purposes only)*
