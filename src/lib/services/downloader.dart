import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:dio/dio.dart';
import 'package:audiotags/audiotags.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

import '../ui/screens/Album/album_screen_controller.dart';
import '../ui/screens/Playlist/playlist_screen_controller.dart';
import '/services/stream_service.dart';
import '/services/downloader_io.dart';
import '/services/local_proxy.dart';
import '../ui/widgets/snackbar.dart';
import '/services/permission_service.dart';
import '../ui/screens/Settings/settings_screen_controller.dart';
import '/utils/helper.dart';
import '/models/media_Item_builder.dart';
import '../ui/screens/Library/library_controller.dart';
import 'music_service.dart';

class Downloader extends GetxService {
  final _dio = Dio();
  final _fileDownloader = SongFileDownloader();
  MediaItem? currentSong;
  RxMap<String, List<MediaItem>> playlistQueue =
      <String, List<MediaItem>>{}.obs;
  final currentPlaylistId = "".obs;
  final songDownloadingProgress = 0.obs;
  final playlistDownloadingProgress = 0.obs;
  final isJobRunning = false.obs;

  RxList<MediaItem> songQueue = <MediaItem>[].obs;

  /// True when [song] is the song currently being written.
  ///
  /// WHAT: Compares by media id, not by object identity.
  /// WHY: The playing song and the queued song are different `MediaItem`
  /// instances even when they refer to the same track, which made the
  /// progress indicator disappear while downloading the current song.
  bool isCurrentSong(MediaItem? song) =>
      song != null && currentSong?.id == song.id;

  /// Builds a filesystem-safe song filename stem across Android/Linux/Windows.
  ///
  /// WHAT: Strips invalid/control characters, omits null/empty artist suffixes,
  /// trims trailing dots/spaces, and caps length so writes never fail with
  /// `ENAMETOOLONG` or `(null)` filenames.
  static String buildSafeFileStem(String title, String? artist,
      {int maxLength = 150}) {
    final cleanTitle = title.trim();
    final cleanArtist = artist?.trim() ?? '';
    final raw =
        cleanArtist.isEmpty ? cleanTitle : '$cleanTitle ($cleanArtist)';
    final sanitized = raw
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '')
        .replaceAll(
            RegExp(r'Container\.|[/\\"<>*?:!\[\]¡|%]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'[. ]+$'), '')
        .trim();
    final nonEmpty = sanitized.isEmpty ? 'track' : sanitized;
    return nonEmpty.length <= maxLength
        ? nonEmpty
        : nonEmpty.substring(0, maxLength).trimRight();
  }

  Future<bool> checkPermissionNDir() async {
    final settingsScreenController = Get.find<SettingsScreenController>();
    await settingsScreenController.ensureSupportDir();

    if (!settingsScreenController.isCurrentPathsupportDownDir &&
        !await PermissionService.getExtStoragePermission()) {
      printWarning('Storage permission denied for download location');
      return false;
    }

    final dirPath =
        Get.find<SettingsScreenController>().downloadLocationPath.string.trim();
    if (dirPath.isEmpty) {
      printERROR('Download directory path is empty');
      return false;
    }
    try {
      final directory = Directory(dirPath);
      if (!await directory.exists()) {
        await directory.create(recursive: true);
        printINFO('Created download directory: $dirPath');
      }
      return true;
    } catch (error) {
      printERROR('Could not create download directory "$dirPath": $error');
      _showError("downloadError3".tr);
      return false;
    }
  }

  Future<void> downloadPlaylist(
      String playlistId, List<MediaItem> songList) async {
    printINFO(
      'downloadPlaylist($playlistId): requested ${songList.length} songs',
    );
    if (!(await checkPermissionNDir())) {
      printWarning('downloadPlaylist($playlistId): aborted (permission/dir)');
      return;
    }

    // Toggle between downloading request & cancelling.
    if (playlistQueue.containsKey(playlistId)) {
      playlistQueue.remove(playlistId);
      final stillQueuedIds = playlistQueue.values
          .expand((items) => items)
          .map((song) => song.id)
          .toSet();
      final before = songQueue.length;
      songQueue.removeWhere((element) =>
          songList.any((song) => song.id == element.id) &&
          !stillQueuedIds.contains(element.id));
      printINFO(
        'Cancelled playlist download: $playlistId '
        '(removed ${before - songQueue.length} queued songs, '
        '${songQueue.length} remaining)',
      );
      return;
    }

    final uniqueSongs = <MediaItem>[];
    final seenIds = <String>{};
    for (final song in songList) {
      if (seenIds.add(song.id)) {
        uniqueSongs.add(song);
      }
    }

    playlistQueue[playlistId] = uniqueSongs;
    var added = 0;
    for (final song in uniqueSongs) {
      if (!songQueue.any((queued) => queued.id == song.id)) {
        songQueue.add(song);
        added++;
      }
    }
    printINFO(
      'Queued playlist $playlistId: ${uniqueSongs.length} unique songs '
      '($added newly added, isJobRunning=${isJobRunning.value})',
    );

    if (isJobRunning.isFalse) {
      await triggerDownloadingJob();
    }
  }

  Future<void> download(MediaItem? song, {List<MediaItem>? songList}) async {
    if (!(await checkPermissionNDir())) {
      printWarning(
        'download(${song?.id ?? "${songList?.length} songs"}): '
        'aborted (permission/dir)',
      );
      return;
    }
    if (songList != null) {
      var added = 0;
      for (final item in songList) {
        if (!songQueue.any((queued) => queued.id == item.id)) {
          songQueue.add(item);
          added++;
        }
      }
      printINFO('Queued $added/${songList.length} songs for download');
    } else if (song != null && !songQueue.any((q) => q.id == song.id)) {
      songQueue.add(song);
      printINFO('Queued song for download: ${song.id} (${song.title})');
    } else if (song != null) {
      printINFO('Song already queued for download: ${song.id}');
    }
    if (isJobRunning.isFalse) {
      await triggerDownloadingJob();
    }
  }

  Future<void> triggerDownloadingJob() async {
    if (isJobRunning.isTrue) return;
    isJobRunning.value = true;
    try {
      while (playlistQueue.isNotEmpty || songQueue.isNotEmpty) {
        if (playlistQueue.isNotEmpty) {
          final playlistId = playlistQueue.keys.first;
          final items = (playlistQueue[playlistId] ?? const []).toList();
          currentPlaylistId.value = playlistId;
          final allSucceeded =
              await downloadSongList(items, isPlaylist: true);
          final wasNotCancelled = playlistQueue.containsKey(playlistId);
          if (wasNotCancelled && allSucceeded) {
            final tag = Key(playlistId).hashCode.toString();
            if (Get.isRegistered<PlaylistScreenController>(tag: tag)) {
              Get.find<PlaylistScreenController>(tag: tag)
                  .isDownloaded
                  .value = true;
            } else if (Get.isRegistered<AlbumScreenController>(tag: tag)) {
              Get.find<AlbumScreenController>(tag: tag)
                  .isDownloaded
                  .value = true;
            }
          } else if (wasNotCancelled && !allSucceeded) {
            printWarning(
              'Playlist $playlistId finished with some failed downloads; '
              'not marking as fully downloaded.',
            );
          }
          playlistQueue.remove(playlistId);
          currentPlaylistId.value = "";
          playlistDownloadingProgress.value = 0;
        } else {
          await downloadSongList(songQueue.toList());
        }
      }
    } finally {
      isJobRunning.value = false;
      currentSong = null;
      currentPlaylistId.value = "";
      playlistDownloadingProgress.value = 0;
    }
  }

  Future<bool> downloadSongList(List<MediaItem> jobSongList,
      {bool isPlaylist = false}) async {
    var allSucceeded = true;
    for (var index = 0; index < jobSongList.length; index++) {
      final song = jobSongList[index];
      // Interrupt downloading task in case of playlist download cancel request.
      if (isPlaylist && !playlistQueue.containsKey(currentPlaylistId.value)) {
        printINFO(
          'Stopped playlist download loop at track ${index + 1}/${jobSongList.length} '
          '(cancelled by user)',
        );
        currentPlaylistId.value = "";
        playlistDownloadingProgress.value = 0;
        return false;
      }

      if (!Hive.box("SongDownloads").containsKey(song.id)) {
        currentSong = song;
        songDownloadingProgress.value = 0;
        final ok = await writeFileStream(song);
        if (!ok) allSucceeded = false;
      } else {
        printINFO('Skipped already-downloaded song: ${song.id} (${song.title})');
      }
      // Identity-based removal silently failed for MediaItems rebuilt from
      // Hive/player state; remove by id instead.
      songQueue.removeWhere((queued) => queued.id == song.id);
      if (isPlaylist) {
        playlistDownloadingProgress.value = index + 1;
      }
    }
    return allSucceeded;
  }

  /// Downloads [song] to the configured folder and registers it in Hive.
  ///
  /// Returns `true` when the file is saved and registered in `SongDownloads`.
  Future<bool> writeFileStream(MediaItem song) async {
    final settingsScreenController = Get.find<SettingsScreenController>();
    final downloadingFormat = settingsScreenController.downloadingFormat.string;

    final playerResponse = await StreamProvider.fetch(song.id);
    if (!playerResponse.playable) {
      _showError(playerResponse.statusMSG == "networkError"
          ? "networkError".tr
          : playerResponse.statusMSG);
      printINFO(
          "Requested song '${song.id}' is not downloadable: ${playerResponse.statusMSG}");
      return false;
    }

    final Audio? requiredAudioStream = downloadingFormat == "opus"
        ? playerResponse.highestBitrateOpusAudio
        : playerResponse.highestBitrateMp4aAudio;
    if (requiredAudioStream == null) {
      _showError("downloadError3".tr);
      printERROR("No $downloadingFormat stream available for '${song.id}'");
      return false;
    }

    final dirPath = settingsScreenController.downloadLocationPath.string;
    final actualDownformat =
        requiredAudioStream.audioCodec.name.contains("mp") ? "m4a" : "opus";
    final songTitle = buildSafeFileStem(song.title, song.artist);
    final filePath = "$dirPath/$songTitle.$actualDownformat";
    final partialPath = "$filePath.part";
    printINFO("Downloading filePath: $filePath");

    try {
      final partialFile = File(partialPath);
      if (await partialFile.exists()) await partialFile.delete();

      // Try finite-range chunked download directly on HTTP 403 (YouTube blocks
      // open-ended GET / `Range: bytes=0-` with 403 but serves finite chunks
      // with 206 Partial Content).
      Future<void> tryDownloadWithResponse(
        StreamProvider response,
        Audio audioStream,
      ) async {
        final baseHeaders = <String, String>{
          ...?response.streamHeaders,
        }..removeWhere((key, _) => key.toLowerCase() == 'range');

        try {
          await _fileDownloader.download(
            url: audioStream.url,
            destinationPath: partialPath,
            headers: baseHeaders,
            expectedBytes: audioStream.size > 0 ? audioStream.size : null,
            onProgress: (count, total) {
              if (total <= 0) return;
              songDownloadingProgress.value = ((count / total) * 100).toInt();
            },
          );
        } on DioException catch (dioErr) {
          if (dioErr.response?.statusCode == 403) {
            printWarning(
              "Direct/chunked download returned 403 for '${song.id}'; retrying via LocalProxy...",
            );
            final proxyUrl = LocalProxy.addUrl(
              audioStream.url,
              headers: baseHeaders,
            );
            await _fileDownloader.downloadChunked(
              url: proxyUrl,
              destinationPath: partialPath,
              expectedBytes: audioStream.size > 0 ? audioStream.size : null,
              onProgress: (count, total) {
                if (total <= 0) return;
                songDownloadingProgress.value = ((count / total) * 100).toInt();
              },
            );
          } else {
            rethrow;
          }
        }
      }

      try {
        await tryDownloadWithResponse(playerResponse, requiredAudioStream);
      } on DioException catch (dioErr) {
        if (dioErr.response?.statusCode == 403) {
          printWarning(
            "VISIONOS returned 403 for '${song.id}'; trying fallback stream clients (TVHTML5 / youtube_explode)...",
          );
          final fallbackResponse =
              await StreamProvider.fetch(song.id, skipVisionOs: true);
          final fallbackAudio = downloadingFormat == "opus"
              ? fallbackResponse.highestBitrateOpusAudio
              : fallbackResponse.highestBitrateMp4aAudio;
          if (!fallbackResponse.playable || fallbackAudio == null) {
            rethrow;
          }
          await tryDownloadWithResponse(fallbackResponse, fallbackAudio);
        } else {
          rethrow;
        }
      }

      await partialFile.rename(filePath);
      songDownloadingProgress.value = 100;

      String? year;
      try {
        if (song.extras?['year'] != null) {
          year = song.extras?['year']?.toString();
        } else if (song.album != null) {
          final musicServ = Get.find<MusicServices>();
          year = await musicServ.getSongYear(song.id);
        }
      } catch (_) {}

      // Save thumbnail if available (never abort download on missing artwork).
      final artUri = song.artUri;
      if (artUri != null) {
        try {
          final thumbnailPath =
              "${settingsScreenController.supportDirPath}/thumbnails/${song.id}.png";
          await Directory(
                  "${settingsScreenController.supportDirPath}/thumbnails")
              .create(recursive: true);
          await _dio.downloadUri(artUri, thumbnailPath);
        } catch (thumbErr) {
          printWarning("Thumbnail download skipped for ${song.id}: $thumbErr");
        }
      }

      final updatedExtras = Map<String, dynamic>.from(song.extras ?? const {});
      updatedExtras['url'] = filePath;
      final savedSong = song.copyWith(extras: updatedExtras);
      final songJson = MediaItemBuilder.toJson(savedSong);
      final streamInfoJson = requiredAudioStream.toJson();
      streamInfoJson['url'] = filePath;
      // [playability status, info map]
      songJson["streamInfo"] = [true, streamInfoJson];

      await Hive.box("SongDownloads").put(song.id, songJson);
      Get.find<LibrarySongsController>().librarySongsList.add(savedSong);

      await _writeTags(savedSong, filePath, year);
      printINFO("Downloaded successfully: ${savedSong.id}");
      return true;
    } catch (error) {
      // Clean up a failed partial download so it is never registered.
      try {
        final partialFile = File(partialPath);
        if (await partialFile.exists()) await partialFile.delete();
      } catch (_) {}
      _showError("downloadError3".tr);
      final details = error is DioException
          ? 'HTTP ${error.response?.statusCode} ${error.requestOptions.uri} (${error.type.name})'
          : error.toString();
      printERROR("Downloading failed for '${song.id}': $details");
      return false;
    }
  }

  Future<void> _writeTags(MediaItem song, String filePath, String? year) async {
    try {
      final trackDetails = (song.extras?['trackDetails'])?.split("/");
      final int? trackNumber = int.tryParse(trackDetails?[0] ?? "");
      final int? totalTracks = int.tryParse(trackDetails?[1] ?? "");
      final artUri = song.artUri;
      final pictures = <Picture>[];
      if (artUri != null) {
        final imageUrl = artUri.toString();
        pictures.add(
          Picture(
            bytes:
                (await NetworkAssetBundle(Uri.parse(imageUrl)).load(imageUrl))
                    .buffer
                    .asUint8List(),
            mimeType: MimeType.png,
            pictureType: PictureType.coverFront,
          ),
        );
      }
      final tag = Tag(
        title: song.title,
        trackArtist: song.artist,
        album: song.album,
        year: int.tryParse(year ?? ""),
        trackNumber: trackNumber,
        trackTotal: totalTracks,
        albumArtist: song.artist,
        genre: song.genre,
        pictures: pictures,
      );
      await AudioTags.write(filePath, tag);
    } catch (error) {
      printERROR("Could not write tags for '${song.id}': $error");
    }
  }

  void _showError(String message) {
    if (Get.context == null) return;
    ScaffoldMessenger.of(Get.context!).showSnackBar(snackbar(
      Get.context!,
      message,
      size: SanckBarSize.BIG,
      duration: const Duration(seconds: 2),
      top: !GetPlatform.isDesktop,
    ));
  }
}
