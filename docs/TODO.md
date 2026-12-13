* [Done] <s>Fix PlayerPane and add controller</s>
* [Done] <s>Fix & Complete Playlist pane</s>
* [Done] <s>Album Screen</s>
* [Done] <s> Playlist screen for items </s>
* [Partialy_completed] Search screen
* [Done] <s>Search result screen</s>
* [Done] Artist Screen
* [Partialy_completed] App Settings
* Housekeeping work
* Battery optimization disable option
* Album/Playlist Screen Modification (Bookmark, other playlist/Album details)

Playlist-
* Favourite
* [In_Progress] Offline
    * [Done] <s>cache imlementation</s>
    * <s>Handle Song</s> & image expiry

* [Done] <s>Theme based on thumbnail</s>
* [Done] <s>Background playing</s>
* [Done] <s>Notification Controls</s>
* Local Playlist Manangement



ui
[Partialy_completed]Shimmer effect on loading

Fix Required:
* [Done] <s>Pushing song to playlist</s>
* Code refactor

Priority Work:
* [done] Playlist remove & rename feature
* [done] Enqueue Song fix
* [done] Go to Album & View Artist Fix
* [done] Empty Playlist representation
* [done] Search header fix
* [done] Search artist list

---

# Roadmap (planned 2026-12, tracked in workspace/PLAN.md)

## Export parity (mobile ↔ Linux desktop)
* [x] Fix "Export downloaded files": Android-only default export path (`/storage/emulated/0/Music`) breaks desktop
* [x] Resolve export dir per platform (downloads/documents on desktop, external storage/app dir on Android)
* [x] Handle copy conflicts, errors and accurate progress (progress now starts at 0)
* [x] Add `src/test/export_service_test.dart` with a temp directory
* [ ] Manual check of the export dialog on Android + Linux device

## Download / download-while-playing
* [x] Allow downloading the currently playing (cached/streaming) song instead of blocking with "songAlreadyOfflineAlert"
* [x] "Download current song" via the player's More → song info sheet (download button now accepts cached songs)
* [x] Reuse stream headers for downloads; write to `.part` then rename; clean up on failure
* [x] Track progress by `song.id` instead of `MediaItem` instance identity
* [ ] Verify `checkPermissionNDir()` against a real Android 11+ device with SAF
* [x] Add `src/test/downloader_io_test.dart` with a local HTTP server

## Lyrics: pluggable source + English translation
* [x] Research open-source lyrics/translation options (LRCLib, lyrics.ovh, LibreTranslate/MyMemory) — Context7 side track
* [x] Add `LyricsProvider` abstraction with in-player source picker (LRCLib / lyrics.ovh); local `.lrc` import kept
* [x] Add `TranslationProvider` + "Translate to English" with Hive caching and preserved LRC timestamps
* [x] Rename misleading `translateLyrics()` to `importLocalLyrics()`
* [x] Handle songs with lyrics but no English translation (e.g. "Excuse Me Sir Charlie") via explicit translate button
* [x] List all lyrics search matches in-app (LRCLib up to 20) with user selection and local caching
* [x] v1.13.5: fuzzy top-10 lyrics search with translated variants, OG/EN toggle, unified lyrics menu, big-player controls, song-menu entry, translation-language setting
* [x] Add `src/test/lyrics_translation_test.dart`
* [x] Add `src/test/lyrics_service_test.dart` (provider fallback/cache/force-reload)
* [x] CI pipeline runs analyze + 19 tests from `src/`
* [ ] Verify a live keyless LibreTranslate mirror and LRCLib client-ID/rate policy before release

## Governance / organization
* [x] Use PT-style `workspace/` (archive, docs, repos, tmp, audit) to record every change and plan; git-ignore scratch contents
* [x] Keep normal files public; hide PT-only tooling in abyss_chat (see its `workspace/docs/ORG_CHANGELOG.md`)
* [x] Replace stale `widget_test.dart`; `flutter analyze` clean and full `flutter test` passing
