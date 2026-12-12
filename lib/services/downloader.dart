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

  Future<bool> checkPermissionNDir() async {
    final settingsScreenController = Get.find<SettingsScreenController>();

    if (!settingsScreenController.isCurrentPathsupportDownDir &&
        !await PermissionService.getExtStoragePermission()) {
      return false;
    }

    final dirPath =
        Get.find<SettingsScreenController>().downloadLocationPath.string;
    final directory = Directory(dirPath);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return true;
  }

  Future<void> downloadPlaylist(
      String playlistId, List<MediaItem> songList) async {
    if (!(await checkPermissionNDir())) return;

    // for toggle between downloading request & cancelling
    if (playlistQueue.containsKey(playlistId)) {
      songQueue.removeWhere(
          (element) => songList.any((song) => song.id == element.id));
      playlistQueue.remove(playlistId);
      return;
    }

    playlistQueue[playlistId] = songList;
    songQueue.addAll(songList);

    if (isJobRunning.isFalse) {
      await triggerDownloadingJob();
    }
  }

  Future<void> download(MediaItem? song, {List<MediaItem>? songList}) async {
    if (!(await checkPermissionNDir())) return;
    if (songList != null) {
      songQueue.addAll(songList);
    } else if (song != null) {
      songQueue.add(song);
    }
    if (isJobRunning.isFalse) {
      await triggerDownloadingJob();
    }
  }

  Future<void> triggerDownloadingJob() async {
    //check if playlist download in queue => download playlistsongs else download from general songs queue
    if (playlistQueue.isNotEmpty) {
      isJobRunning.value = true;
      for (String playlistId in playlistQueue.keys.toList()) {
        //checked in case download cancel request
        if (playlistQueue.containsKey(playlistId)) {
          currentPlaylistId.value = playlistId;
          await downloadSongList((playlistQueue[playlistId]!).toList(),
              isPlaylist: true);
          if (Get.isRegistered<PlaylistScreenController>(
                  tag: Key(playlistId).hashCode.toString()) &&
              playlistQueue.containsKey(playlistId)) {
            Get.find<PlaylistScreenController>(
                    tag: Key(playlistId).hashCode.toString())
                .isDownloaded
                .value = true;
          }
          // in case of album
          else if (Get.isRegistered<AlbumScreenController>(
                  tag: Key(playlistId).hashCode.toString()) &&
              playlistQueue.containsKey(playlistId)) {
            Get.find<AlbumScreenController>(
                    tag: Key(playlistId).hashCode.toString())
                .isDownloaded
                .value = true;
          }
          playlistQueue.remove(playlistId);
        }
        currentPlaylistId.value = "";
        playlistDownloadingProgress.value = 0;
      }
    } else {
      isJobRunning.value = true;
      await downloadSongList(songQueue.toList());
    }

    if (songQueue.isNotEmpty) {
      triggerDownloadingJob();
    } else {
      isJobRunning.value = false;
      currentSong = null;
    }
  }

  Future<void> downloadSongList(List<MediaItem> jobSongList,
      {bool isPlaylist = false}) async {
    for (MediaItem song in jobSongList) {
      // intrrupt downloading task in case of playlist download cancel request
      if (isPlaylist && !playlistQueue.containsKey(currentPlaylistId.value)) {
        currentPlaylistId.value = "";
        playlistDownloadingProgress.value = 0;
        return;
      }

      if (!Hive.box("SongDownloads").containsKey(song.id)) {
        currentSong = song;
        songDownloadingProgress.value = 0;
        await writeFileStream(song);
      }
      // Identity-based removal silently failed for MediaItems rebuilt from
      // Hive/player state; remove by id instead.
      songQueue.removeWhere((queued) => queued.id == song.id);
      //for playlist downloading counter update
      if (isPlaylist) {
        playlistDownloadingProgress.value =
            jobSongList.indexWhere((item) => item.id == song.id) + 1;
      }
    }
  }

  /// Downloads [song] to the configured folder and registers it in Hive.
  ///
  /// WHAT: Fetches a stream, reuses its headers, writes to a `.part` file,
  /// renames on success and embeds metadata, with progress and typed errors.
  /// WHY: A bare `Range: bytes=0-$totalBytes` header and missing YouTube
  /// headers made mobile downloads fail; a partial file could otherwise be
  /// registered as a completed download.
  Future<void> writeFileStream(MediaItem song) async {
    final settingsScreenController = Get.find<SettingsScreenController>();
    final downloadingFormat = settingsScreenController.downloadingFormat.string;

    final playerResponse = await StreamProvider.fetch(song.id);
    if (!playerResponse.playable) {
      _showError(playerResponse.statusMSG == "networkError"
          ? "networkError".tr
          : playerResponse.statusMSG);
      printINFO("Requested song is not downloadable. You may try again");
      return;
    }

    final Audio? requiredAudioStream = downloadingFormat == "opus"
        ? playerResponse.highestBitrateOpusAudio
        : playerResponse.highestBitrateMp4aAudio;
    if (requiredAudioStream == null) {
      _showError("downloadError3".tr);
      return;
    }

    final dirPath = settingsScreenController.downloadLocationPath.string;
    final actualDownformat =
        requiredAudioStream.audioCodec.name.contains("mp") ? "m4a" : "opus";
    final RegExp invalidChar =
        RegExp(r'Container.|\/|\\|\"|\<|\>|\*|\?|\:|\!|\[|\]|\¡|\||\%');
    final songTitle = "${song.title.trim()} (${song.artist?.trim()})"
        .replaceAll(invalidChar, "");
    final filePath = "$dirPath/$songTitle.$actualDownformat";
    final partialPath = "$filePath.part";
    printINFO("Downloading filePath: $filePath");

    try {
      final partialFile = File(partialPath);
      if (await partialFile.exists()) await partialFile.delete();

      // Reuse the exact headers the player uses for this stream URL. YouTube
      // stream hosts reject requests with a mismatched User-Agent/Referer.
      final headers = <String, String>{
        ...?playerResponse.streamHeaders,
      };

      await _fileDownloader.download(
        url: requiredAudioStream.url,
        destinationPath: partialPath,
        headers: headers,
        onProgress: (count, total) {
          if (total <= 0) return;
          songDownloadingProgress.value = ((count / total) * 100).toInt();
        },
      );

      await partialFile.rename(filePath);
      songDownloadingProgress.value = 100;

      String? year;
      try {
        if (song.extras?['year'] != null) {
          year = song.extras?['year'];
        } else if (song.album != null) {
          final musicServ = Get.find<MusicServices>();
          year = await musicServ.getSongYear(song.id);
        }
      } catch (_) {}

      // Save thumbnail
      try {
        final thumbnailPath =
            "${settingsScreenController.supportDirPath}/thumbnails/${song.id}.png";
        await _dio.downloadUri(song.artUri!, thumbnailPath);
      } catch (_) {}

      song.extras?['url'] = filePath;
      final songJson = MediaItemBuilder.toJson(song);
      final streamInfoJson = requiredAudioStream.toJson();
      streamInfoJson['url'] = filePath;
      // [playability status, info map]
      songJson["streamInfo"] = [true, streamInfoJson];

      await Hive.box("SongDownloads").put(song.id, songJson);
      Get.find<LibrarySongsController>().librarySongsList.add(song);

      await _writeTags(song, filePath, year);
      printINFO("Downloaded successfully");
    } catch (error) {
      // Clean up a failed partial download so it is never registered.
      try {
        final partialFile = File(partialPath);
        if (await partialFile.exists()) await partialFile.delete();
      } catch (_) {}
      _showError("downloadError3".tr);
      printERROR("Downloading failed: $error");
    }
  }

  Future<void> _writeTags(MediaItem song, String filePath, String? year) async {
    try {
      final trackDetails = (song.extras?['trackDetails'])?.split("/");
      final int? trackNumber = int.tryParse(trackDetails?[0] ?? "");
      final int? totalTracks = int.tryParse(trackDetails?[1] ?? "");
      final imageUrl = song.artUri!.toString();
      final tag = Tag(
        title: song.title,
        trackArtist: song.artist,
        album: song.album,
        year: int.tryParse(year ?? ""),
        trackNumber: trackNumber,
        trackTotal: totalTracks,
        albumArtist: song.artist,
        genre: song.genre,
        pictures: [
          Picture(
            bytes:
                (await NetworkAssetBundle(Uri.parse(imageUrl)).load(imageUrl))
                    .buffer
                    .asUint8List(),
            mimeType: MimeType.png,
            pictureType: PictureType.coverFront,
          )
        ],
      );
      await AudioTags.write(filePath, tag);
    } catch (error) {
      printERROR("Could not write tags: $error");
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
