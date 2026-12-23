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

## In-place updates, `.hmb` file sharing & cross-device sync (planned 2026-12)
* [ ] **Smooth in-place Android updates:** Confirm consistent release signing keystore and bump `versionCode` per build so users can install new APKs directly over old ones without uninstalling or losing Hive data.
* [ ] **Open `.hmb` backup files with Harmony Music:** Add `ACTION_VIEW` / `ACTION_SEND` intent filters in `src/android/app/src/main/AndroidManifest.xml` (and Linux `.desktop` MIME association) + handler in `app_link_controller.dart` so tapping a shared `.hmb` file opens straight into Restore.
* [ ] **Backup & Restore verification:** Add unit/integration tests for round-tripping playlists, library songs, settings, and download metadata via `.hmb` (plus handle schema version mismatches gracefully).
* [ ] **Cross-device LAN sync (laptop ↔ phone):** Build an opt-in local Wi-Fi sync flow (one-time QR code + PIN pairing over HTTP with no cloud account) to sync playlists, favorites, and `.hmb` backups directly between Linux/Windows desktop and Android.
* [ ] **Build safety on 14 GiB RAM laptops:** Keep heavy Android/Gradle builds in GitHub Actions CI (`code_quality.yml` / `release.yml`); if building locally, cap Gradle/Kotlin daemon heap (`-Xmx2048m`) and monitor with `free -h` / `htop` / `btop`.

## Codebase Un-Spaghetti & Optimization Plan (planned 2026-12, tracked in `workspace/docs/REFACTOR_PLAN.md`)
* [ ] **Phase 0 — Baseline & cleanup:** Remove dead commented-out blocks and document file/member ordering conventions in `docs/README.md`.
* [ ] **Phase 1 — Stream & Download layer:** Extract shared `src/lib/services/stream_clients/innertube_client.dart` + per-client files (`IOS_PRODUCER`, `VISIONOS`, `TVHTML5`, `IOS`); split `song_tagger.dart` from `downloader.dart`; add `innertube_client_test.dart`.
* [ ] **Phase 2 — Player & Lyrics decomposition:** Extract `src/lib/ui/player/lyrics_controller.dart` out of `player_controller.dart` (1,412 lines); extract pure `LyricsScorer` from `lyrics_provider.dart`; add `lyrics_scorer_test.dart`.
* [ ] **Phase 3 — Settings, Playlist, Album & Library UI:** Split `settings_screen.dart` (945 lines) into `sections/` widgets; share header widget between `playlist_screen.dart` & `album_screen.dart`; extract Hive collection helpers from `library_controller.dart`.
* [ ] **Phase 4 — Cross-platform performance & safety:** `const` constructors, `RepaintBoundary` on heavy animated views, `itemExtent` on long lists, `context.mounted` guards, controller disposal audit, responsive layout checks (`360×800`, `960×1011`, `1280×720`).
* [ ] **Phase 5 — Lints, docs & deprecation cleanup:** Doc comments on public APIs, fix Issue #3 deprecations (`RadioGroup`, `DialogThemeData.backgroundColor`, `onReorderItem`, unused imports), keep `./run.sh --analyze` and `./run.sh --test` green.
