import 'dart:async';
import 'dart:io';
import 'package:flutter_lyric/lyric_ui/lyric_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:hive/hive.dart';
import 'package:get/get.dart';
import '../navigator.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:audio_service/audio_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';

import '../../models/playling_from.dart';
import '../../services/downloader.dart';
import '../screens/Playlist/playlist_screen_controller.dart';
import '../widgets/snackbar.dart';
import '/services/synced_lyrics_service.dart';
import '/services/lyrics_provider.dart';
import '/services/lyrics_translation_service.dart';
import '/ui/screens/Settings/settings_screen_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../services/windows_audio_service.dart';
import '../../utils/helper.dart';
import '/models/media_Item_builder.dart';
import '../screens/Home/home_screen_controller.dart';
import '../widgets/sliding_up_panel.dart';
import '/models/durationstate.dart';
import '/services/music_service.dart';
import '../widgets/keyboard_shortcuts_menu.dart';
import '../widgets/lyrics_dialog.dart';

class PlayerController extends GetxController
    with GetSingleTickerProviderStateMixin {
  final _audioHandler = Get.find<AudioHandler>();
  final _musicServices = Get.find<MusicServices>();
  final currentQueue = <MediaItem>[].obs;

  final playerPaneOpacity = (1.0).obs;
  final isPlayerpanelTopVisible = true.obs;
  final isPanelGTHOpened = false.obs;
  final playerPanelMinHeight = 0.0.obs;
  bool initFlagForPlayer = true;
  final isQueueReorderingInProcess = false.obs;
  PanelController playerPanelController = PanelController();
  PanelController queuePanelController = PanelController();
  AnimationController? gesturePlayerStateAnimationController;
  Animation<double>? gesturePlayerStateAnimation;
  bool isRadioModeOn = false;
  String? radioContinuationParam;
  dynamic radioInitiatorItem;
  Timer? sleepTimer;
  int timerDuration = 0;
  final timerDurationLeft = 0.obs;
  final isSleepTimerActive = false.obs;
  final isSleepEndOfSongActive = false.obs;
  final volume = 100.obs;

  final progressBarStatus = ProgressBarState(
          buffered: Duration.zero, current: Duration.zero, total: Duration.zero)
      .obs;

  final currentSongIndex = (0).obs;
  final isFirstSong = true;
  final isLastSong = true;
  final isQueueLoopModeEnabled = false.obs;
  final isLoopModeEnabled = false.obs;
  final isShuffleModeEnabled = false.obs;
  final currentSong = Rxn<MediaItem>();
  final isCurrentSongFav = false.obs;
  final playinfrom = PlaylingFrom(type: PlaylingFromType.SELECTION).obs;
  final showLyricsflag = false.obs;
  final isLyricsLoading = false.obs;
  final lyricsMode = 0.obs;
  bool isDesktopLyricsDialogOpen = false;
  // 0 for play, 1 for pause, 2 for blank
  final gesturePlayerVisibleState = 2.obs;
  final lyricUi =
      HarmonyLyricUI(highlight: true, defaultSize: 20, defaultExtSize: 12);
  RxMap<String, dynamic> lyrics =
      <String, dynamic>{"synced": "", "plainLyrics": ""}.obs;
  final lyricsSearchResults = <LyricsResult>[].obs;
  final isLyricsSearching = false.obs;
  final originalLyrics = <String, dynamic>{"synced": "", "plainLyrics": ""}.obs;
  final translatedLyrics =
      <String, dynamic>{"synced": "", "plainLyrics": ""}.obs;
  final showTranslatedLyrics = false.obs;
  final isTranslating = false.obs;
  final lyricsOffsetMs = 0.obs;
  ScrollController scrollController = ScrollController();
  final GlobalKey<ScaffoldState> homeScaffoldkey = GlobalKey<ScaffoldState>();

  final buttonState = PlayButtonState.paused.obs;

  // track whether wakelock is currently enabled to avoid repeated calls
  bool _wakelockActive = false;

  var _newSongFlag = true;
  final isCurrentSongBuffered = false.obs;

  late StreamSubscription<bool> keyboardSubscription;

  @override
  onInit() {
    _init();
    // Keep the original snapshot in sync whenever lyrics are (re)loaded.
    ever(lyrics, (value) {
      if (!showTranslatedLyrics.value) {
        originalLyrics.value = Map<String, dynamic>.from(value as Map);
      }
    });
    super.onInit();
  }

  @override
  void onReady() {
    if (GetPlatform.isWindows) {
      Get.put(WindowsAudioService());
    }
    _restorePrevSession();
    super.onReady();
  }

  void _init() async {
    //_createAppDocDir();
    _listenForChangesInPlayerState();
    _listenForChangesInPosition();
    _listenForChangesInBufferedPosition();
    _listenForChangesInDuration();
    _listenForPlaylistChange();
    _listenForKeyboardActivity();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    _setInitLyricsMode();
    final appPrefs = Hive.box("AppPrefs");
    isLoopModeEnabled.value = appPrefs.get("isLoopModeEnabled") ?? false;
    isShuffleModeEnabled.value = appPrefs.get("isShuffleModeEnabled") ?? false;
    isQueueLoopModeEnabled.value =
        appPrefs.get("queueLoopModeEnabled") ?? false;

    if (GetPlatform.isDesktop) {
      setVolume(appPrefs.get("volume") ?? 100);
    }

    if ((appPrefs.get("playerUi") ?? 0) == 1) {
      initGesturePlayerStateAnimationController();
    }

    // only for android auto
    if (GetPlatform.isAndroid) {
      _listenForCustomEvents();
    }
  }

  void initGesturePlayerStateAnimationController() {
    gesturePlayerStateAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );

    gesturePlayerStateAnimation = Tween<double>(begin: 1, end: 0).animate(
        CurvedAnimation(
            parent: gesturePlayerStateAnimationController!,
            curve: Curves.easeIn));
  }

  // Focus scope nodes for Tab navigation
  final FocusScopeNode sidePanelFocus = FocusScopeNode(debugLabel: 'sidePanel');
  final FocusScopeNode centerPanelFocus =
      FocusScopeNode(debugLabel: 'centerPanel');
  final FocusScopeNode playerFocus = FocusScopeNode(debugLabel: 'player');
  final FocusScopeNode miniPlayerFocus =
      FocusScopeNode(debugLabel: 'miniPlayer');
  final FocusScopeNode searchFocus = FocusScopeNode(debugLabel: 'search');

  bool _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      final focusContext = FocusManager.instance.primaryFocus?.context;
      final isTextFieldFocused = focusContext != null &&
          (focusContext.widget is EditableText ||
              focusContext.findAncestorWidgetOfExactType<TextField>() != null);

      if (isTextFieldFocused) {
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          FocusManager.instance.primaryFocus?.unfocus();
          return true;
        }
        if (event.logicalKey != LogicalKeyboardKey.tab) {
          return false;
        }
      }

      if (event.logicalKey == LogicalKeyboardKey.tab) {
        if (playerFocus.hasFocus ||
            playerFocus.children.any((node) => node.hasFocus) ||
            miniPlayerFocus.hasFocus ||
            miniPlayerFocus.children.any((node) => node.hasFocus)) {
          centerPanelFocus.requestFocus();
        } else {
          if (playerPanelController.isPanelOpen) {
            playerFocus.requestFocus();
          } else {
            miniPlayerFocus.requestFocus();
          }
        }
        return true;
      }

      if (event.logicalKey == LogicalKeyboardKey.keyS) {
        searchFocus.requestFocus();
        return true;
      }

      if (event.logicalKey == LogicalKeyboardKey.keyM) {
        sidePanelFocus.requestFocus();
        return true;
      }

      if (event.logicalKey == LogicalKeyboardKey.keyL) {
        if (!playerPanelController.isPanelOpen) {
          if (isDesktopLyricsDialogOpen) {
            Get.back();
            return true;
          }
          if (!showLyricsflag.value) {
            showLyrics();
          } else if (lyrics["synced"].isEmpty &&
              lyrics['plainLyrics'].isEmpty) {
            showLyricsflag.value = false;
            showLyrics();
          }
          Get.dialog(const LyricsDialog()).whenComplete(() {
            isDesktopLyricsDialogOpen = false;
            showLyricsflag.value = false;
          });
          isDesktopLyricsDialogOpen = true;
        } else {
          showLyrics();
        }
        return true;
      }

      if (event.logicalKey == LogicalKeyboardKey.keyC) {
        if (playerPanelController.isPanelOpen) {
          playerFocus.requestFocus();
        } else {
          miniPlayerFocus.requestFocus();
        }
        return true;
      }

      if (event.logicalKey == LogicalKeyboardKey.keyF) {
        if (playerPanelController.isPanelOpen) {
          playerPanelController.close();
        } else {
          playerPanelController.open();
        }
        return true;
      }

      if (event.character == '?' ||
          (event.logicalKey == LogicalKeyboardKey.slash &&
              HardwareKeyboard.instance.isShiftPressed)) {
        showKeyboardShortcutsDialog(homeScaffoldkey.currentState!.context);
        return true;
      }

      if (event.logicalKey == LogicalKeyboardKey.escape) {
        // Let the native Flutter dialog handler take care of Escape key for dialogs
        if (Get.isDialogOpen == true || Get.isBottomSheetOpen == true) {
          return false;
        }

        if (playerPanelController.isPanelOpen) {
          playerPanelController.close();
          return true;
        }

        final innerNav = Get.nestedKey(ScreenNavigationSetup.id)?.currentState;
        if (innerNav != null && innerNav.canPop()) {
          innerNav.pop();
          return true;
        }

        // Prevent generic Escape from closing the app
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.space ||
          event.logicalKey == LogicalKeyboardKey.mediaPlayPause) {
        playPause();
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyN ||
          event.logicalKey == LogicalKeyboardKey.mediaTrackNext) {
        next();
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyB ||
          event.logicalKey == LogicalKeyboardKey.mediaTrackPrevious) {
        prev();
        return true;
      }

      if (event.logicalKey == LogicalKeyboardKey.keyP) {
        if (GetPlatform.isDesktop) {
          if (homeScaffoldkey.currentState?.isEndDrawerOpen ?? false) {
            homeScaffoldkey.currentState?.closeEndDrawer();
          } else {
            homeScaffoldkey.currentState?.openEndDrawer();
          }
        } else {
          if (queuePanelController.isPanelOpen) {
            queuePanelController.close();
          } else {
            queuePanelController.open();
          }
        }
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
        if (playerPanelController.isPanelOpen) {
          seekForward();
          return true;
        }
        return false;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
        if (playerPanelController.isPanelOpen) {
          seekBackward();
          return true;
        }
        return false;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        if (playerPanelController.isPanelOpen) {
          volumeUp();
          return true;
        }
        return false;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        if (playerPanelController.isPanelOpen) {
          volumeDown();
          return true;
        }
        return false;
      }
    }
    return false;
  }

  void _setInitLyricsMode() {
    lyricsMode.value = Hive.box("AppPrefs").get("lyricsMode") ?? 0;
  }

  void panellistener(double x) {
    if (x >= 0 && x <= 0.2) {
      playerPaneOpacity.value = 1 - (x * 5);
      isPlayerpanelTopVisible.value = true;
    } else if (x > 0.2) {
      isPlayerpanelTopVisible.value = false;
    }

    if (x > 0.6) {
      isPanelGTHOpened.value = true;
    } else {
      isPanelGTHOpened.value = false;
    }
  }

  void _listenForKeyboardActivity() {
    var keyboardVisibilityController = KeyboardVisibilityController();
    keyboardSubscription =
        keyboardVisibilityController.onChange.listen((bool visible) {
      visible ? playerPanelController.hide() : playerPanelController.show();
    });
  }

  void _listenForChangesInPlayerState() {
    _audioHandler.playbackState.listen((playerState) {
      final isPlaying = playerState.playing;
      final processingState = playerState.processingState;
      if (processingState == AudioProcessingState.loading) {
        buttonState.value = PlayButtonState.loading;
      } else if (processingState == AudioProcessingState.buffering) {
        buttonState.value = PlayButtonState.loading;
      } else if (!isPlaying || processingState == AudioProcessingState.error) {
        buttonState.value = PlayButtonState.paused;
      } else if (processingState != AudioProcessingState.completed) {
        buttonState.value = PlayButtonState.playing;
      } else {
        _audioHandler.seek(Duration.zero);
        _audioHandler.pause();
      }

      final settings = Get.find<SettingsScreenController>();
      // Keep the screen awake whenever playback is active and the setting is enabled.
      final shouldEnable = settings.keepScreenAwake.isTrue && isPlaying;
      _setWakelock(shouldEnable);
    });
  }

  void _setWakelock(bool enable) {
    if (_wakelockActive == enable) return; // no-op if already in desired state

    try {
      if (enable) {
        printINFO("Enabling wakelock");
        WakelockPlus.enable();
        _wakelockActive = true;
      } else {
        printINFO("Disabling wakelock");
        WakelockPlus.disable();
        _wakelockActive = false;
      }
    } catch (e) {
      printERROR(e);
    }
  }

  void _listenForChangesInPosition() {
    AudioService.position.listen((position) {
      final oldState = progressBarStatus.value;
      if (isSleepEndOfSongActive.isTrue) {
        timerDurationLeft.value = oldState.total.inSeconds - position.inSeconds;
        if (timerDurationLeft.value == 1) {
          pause();
          cancelSleepTimer();
        }
      }
      progressBarStatus.update((val) {
        val!.current = position;
        val.buffered = oldState.buffered;
        val.total = oldState.total;
      });
    });
  }

  void _listenForChangesInBufferedPosition() {
    _audioHandler.playbackState.listen((playbackState) {
      final oldState = progressBarStatus.value;
      if (progressBarStatus.value.total.inSeconds != 0 &&
          playbackState.bufferedPosition.inSeconds /
                  progressBarStatus.value.total.inSeconds >=
              0.98) {
        if (_newSongFlag) {
          _audioHandler.customAction(
              "checkWithCacheDb", {'mediaItem': currentSong.value!});
          _newSongFlag = false;
        }
      }
      progressBarStatus.update((val) {
        val!.buffered = playbackState.bufferedPosition;
        val.current = oldState.current;
        val.total = oldState.total;
      });
    });
  }

  void _listenForChangesInDuration() {
    _audioHandler.mediaItem.listen((mediaItem) async {
      final oldState = progressBarStatus.value;
      progressBarStatus.update((val) {
        val!.total = mediaItem?.duration ?? Duration.zero;
        val.current = oldState.current;
        val.buffered = oldState.buffered;
      });
      if (mediaItem != null) {
        printINFO(mediaItem.title);
        _newSongFlag = true;
        isCurrentSongBuffered.value = false;
        currentSong.value = mediaItem;
        currentSongIndex.value = currentQueue
            .indexWhere((element) => element.id == currentSong.value!.id);
        await _checkFav();
        await _addToRP(currentSong.value!);
        if (Hive.box("AppPrefs").get("discoverContentType") == "BOLI" &&
            Get.isRegistered<HomeScreenController>()) {
          Get.find<HomeScreenController>()
              .changeDiscoverContent("BOLI", songId: mediaItem.id);
        }
        if (isRadioModeOn && (currentSong.value!.id == currentQueue.last.id)) {
          await _addRadioContinuation(radioInitiatorItem!);
        }
        resetLyricsState();
        loadLyricsOffset(mediaItem.id);
        showLyricsflag.value = false;
        if (isDesktopLyricsDialogOpen) {
          Navigator.pop(Get.context!);
        }

        // reset player visible state when player is in gesture mode
        if (Get.find<SettingsScreenController>().playerUi.value == 1) {
          gesturePlayerVisibleState.value = 2;
        }
      }
    });
  }

  void _listenForPlaylistChange() {
    _audioHandler.queue.listen((queue) {
      currentQueue.value = queue;
      currentQueue.refresh();
    });
  }

  Future<void> _restorePrevSession() async {
    final restrorePrevSessionEnabled =
        Hive.box("AppPrefs").get("restrorePlaybackSession") ?? false;
    if (restrorePrevSessionEnabled) {
      final prevSessionData = await Hive.openBox("prevSessionData");
      if (prevSessionData.keys.isNotEmpty) {
        final songList = (prevSessionData.get("queue") as List)
            .map((e) => MediaItemBuilder.fromJson(e))
            .toList();
        final int currentIndex = prevSessionData.get("index");
        final int position = prevSessionData.get("position");
        prevSessionData.close();
        await _audioHandler.addQueueItems(songList);
        _playerPanelCheck(restoreSession: true);
        await _audioHandler.customAction("playByIndex", {
          "index": currentIndex,
          "position": position,
          "restoreSession": true
        });
      }
    }
  }

  void _listenForCustomEvents() {
    _audioHandler.customEvent.listen((event) {
      if (event['eventType'] == 'playFromMediaId') {
        _playViaAndroidAuto(event['songId'], event['libraryId']);
      }
    });
  }

  ///pushSongToPlaylist method clear previous song queue, plays the tapped song and push related
  ///songs into Queue
  Future<void> pushSongToQueue(MediaItem? mediaItem,
      {String? playlistid, bool radio = false}) async {
    /// update playing from value
    playinfrom.value = PlaylingFrom(
        type: PlaylingFromType.SELECTION,
        name: radio ? "randomRadio".tr : "randomSelection".tr);

    /// set global radio mode flag
    isRadioModeOn = radio;

    Future.delayed(
      Duration.zero,
      () async {
        final content = await _musicServices.getWatchPlaylist(
            videoId: mediaItem?.id ?? "", radio: radio, playlistId: playlistid);
        radioContinuationParam = content['additionalParamsForNext'];
        await _audioHandler
            .updateQueue(List<MediaItem>.from(content['tracks']));
        if (isShuffleModeEnabled.isTrue) {
          await _audioHandler.customAction("shuffleCmd", {"index": 0});
        }

        // added here to broadcast current mediaitem via Audio Service as list is updated
        // if radio is started on current playing song
        if (radio && (currentSong.value?.id == mediaItem?.id)) {
          _audioHandler
              .customAction("upadateMediaItemInAudioService", {"index": 0});
        }
      },
    ).then((value) async {
      if (playlistid != null) {
        _playerPanelCheck();
        await _audioHandler.customAction("playByIndex", {"index": 0});
      } else {
        if (Hive.box("AppPrefs").get("discoverContentType") == "BOLI") {
          Get.find<HomeScreenController>()
              .changeDiscoverContent("BOLI", songId: mediaItem!.id);
        }
      }
    });

    if (playlistid != null ||
        (radio && (currentSong.value?.id == mediaItem?.id))) {
      return;
    }

    //currentSong.value = mediaItem;
    _playerPanelCheck();
    await _audioHandler
        .customAction("setSourceNPlay", {'mediaItem': mediaItem});

    // disable queue loop mode when radio is started
    if (radio &&
        isQueueLoopModeEnabled.isTrue &&
        isShuffleModeEnabled.isFalse) {
      toggleQueueLoopMode();
    }
  }

  Future<void> playPlayListSong(List<MediaItem> mediaItems, int index,
      {PlaylingFrom? playfrom}) async {
    isRadioModeOn = false;
    //open player pane,set current song and push first song into playing list,

    /// update playing from value
    playinfrom.value =
        playfrom ?? PlaylingFrom(type: PlaylingFromType.SELECTION);

    //for changing home content based on last interation
    Future.delayed(const Duration(seconds: 3), () {
      if (Hive.box("AppPrefs").get("discoverContentType") == "BOLI") {
        Get.find<HomeScreenController>()
            .changeDiscoverContent("BOLI", songId: mediaItems[index].id);
      }
    });

    _playerPanelCheck();
    await _audioHandler.updateQueue(mediaItems);
    if (isShuffleModeEnabled.value) {
      await _audioHandler.customAction("shuffleCmd", {"index": index});
    }
    await _audioHandler.customAction("playByIndex", {"index": index});
  }

  Future<void> startRadio(MediaItem? mediaItem, {String? playlistid}) async {
    radioInitiatorItem = mediaItem ?? playlistid;
    await pushSongToQueue(mediaItem, playlistid: playlistid, radio: true);
  }

  Future<void> _addRadioContinuation(dynamic item) async {
    final isSong = item.runtimeType.toString() == "MediaItem";
    final content = await _musicServices.getWatchPlaylist(
        videoId: isSong ? item.id : "",
        radio: true,
        limit: 24,
        playlistId: isSong ? null : item,
        additionalParamsNext: radioContinuationParam);
    radioContinuationParam = content['additionalParamsForNext'];
    await enqueueSongList(List<MediaItem>.from(content['tracks']));
  }

  ///enqueueSong   append a song to current queue
  ///if current queue is empty, push the song into Queue and play that song
  Future<void> enqueueSong(MediaItem mediaItem) async {
    if (currentQueue.isEmpty) {
      await playPlayListSong([mediaItem], 0);
      return;
    }
    //check if song is available in queue and if not add it to queue
    if (!currentQueue.contains(mediaItem)) {
      _audioHandler.addQueueItem(mediaItem);
    }
  }

  ///enqueueSongList method add song List to current queue
  Future<void> enqueueSongList(List<MediaItem> mediaItems) async {
    if (currentQueue.isEmpty) {
      await playPlayListSong(mediaItems, 0);
      return;
    }
    final listToEnqueue = <MediaItem>[];
    for (MediaItem item in mediaItems) {
      if (!currentQueue.contains(item)) {
        listToEnqueue.add(item);
      }
    }
    _audioHandler.addQueueItems(listToEnqueue);
  }

  void _playViaAndroidAuto(String songId, String libraryId) {
    Hive.openBox(libraryId).then((box) {
      List<MediaItem> songList = [];
      final songJson = box.values.toList();
      int songIndex = 0;
      for (int i = 0; i < box.length; i++) {
        final song = MediaItemBuilder.fromJson(songJson[i]);
        if (song.id == songId) {
          songIndex = i;
        }
        songList.add(song);
      }
      playPlayListSong(songList, songIndex);
      if (libraryId != "SongDownloads") {
        box.close();
      }
    });
  }

  void playNext(MediaItem song) {
    if (currentQueue.isEmpty) {
      enqueueSong(song);
      return;
    }
    int index = -1;
    for (int i = 0; i < currentQueue.length; i++) {
      if (song.id == (currentQueue[i]).id) {
        index = i;
        break;
      }
    }
    final currentIndx = currentSongIndex.value;
    if (index == currentIndx) {
      return;
    }
    if (index != -1) {
      if (currentQueue.length == 1 ||
          (currentQueue.length == 2 && index == 1)) {
        return;
      }
      int newIndex = currentSongIndex.value + 1;
      if (index < newIndex) {
        newIndex--;
      }
      onReorder(index, newIndex);
    } else {
      //Will add song just below the current song
      (currentIndx == currentQueue.length - 1)
          ? enqueueSong(song)
          : _audioHandler.customAction("addPlayNextItem", {"mediaItem": song});
    }
  }

  void _playerPanelCheck({bool restoreSession = false}) {
    final isWideScreen = Get.size.width > 800;
    final autoOpenPlayer = Hive.box("AppPrefs").get("autoOpenPlayer") ?? true;
    if ((!isWideScreen && autoOpenPlayer && playerPanelController.isAttached) &&
        !restoreSession) {
      playerPanelController.open();
    }

    if (initFlagForPlayer) {
      final miniPlayerHeight = isWideScreen ? 105.0 : 75.0;
      if (Get.find<SettingsScreenController>().isBottomNavBarEnabled.isFalse ||
          getCurrentRouteName() != '/homeScreen') {
        playerPanelMinHeight.value =
            miniPlayerHeight + Get.mediaQuery.viewPadding.bottom;
      } else {
        playerPanelMinHeight.value = miniPlayerHeight;
      }
      initFlagForPlayer = false;
    }
  }

  void removeFromQueue(MediaItem song) {
    _audioHandler.removeQueueItem(song);
  }

  void clearQueue() {
    _audioHandler.customAction("clearQueue");
  }

  void shuffleQueue() {
    _audioHandler.customAction("shuffleQueue");
  }

  Future<void> toggleShuffleMode() async {
    final shuffleModeEnabled = isShuffleModeEnabled.value;
    shuffleModeEnabled
        ? _audioHandler.setShuffleMode(AudioServiceShuffleMode.none)
        : _audioHandler.setShuffleMode(AudioServiceShuffleMode.all);
    isShuffleModeEnabled.value = !shuffleModeEnabled;
    await Hive.box("AppPrefs").put("isShuffleModeEnabled", !shuffleModeEnabled);
    // restrict queue loop mode when shuffle mode is enabled
    if (isShuffleModeEnabled.isTrue && isQueueLoopModeEnabled.isFalse) {
      isQueueLoopModeEnabled.value = true;
    } else if (isShuffleModeEnabled.isFalse) {
      isQueueLoopModeEnabled.value =
          Hive.box("AppPrefs").get("queueLoopModeEnabled", defaultValue: false);
    }
  }

  void onReorder(int oldIndex, int newIndex) {
    _audioHandler.customAction(
        "reorderQueue", {"oldIndex": oldIndex, "newIndex": newIndex});
  }

  void onReorderStart(int index) {
    isQueueReorderingInProcess.value = true;
  }

  void onReorderEnd(int index) {
    isQueueReorderingInProcess.value = false;
  }

  void play() {
    _audioHandler.play();
  }

  void pause() {
    _audioHandler.pause();
  }

  void playPause() {
    if (initFlagForPlayer) return;
    _audioHandler.playbackState.value.playing ? pause() : play();
    // for gesture player
    if (Get.find<SettingsScreenController>().playerUi.value == 1) {
      gesturePlayerVisibleState.value =
          _audioHandler.playbackState.value.playing ? 0 : 1;
      gesturePlayerStateAnimationController?.reset();
      gesturePlayerStateAnimationController?.forward();
    }
  }

  void prev() {
    _audioHandler.skipToPrevious();
  }

  Future<void> next() async {
    await _audioHandler.skipToNext();
  }

  void seek(Duration position) {
    _audioHandler.seek(position);
  }

  void seekByIndex(int index) {
    _audioHandler.customAction("playByIndex", {"index": index});
  }

  void toggleSkipSilence(bool enable) {
    _audioHandler.customAction("toggleSkipSilence", {"enable": enable});
  }

  void toggleLoudnessNormalization(bool enable) {
    _audioHandler
        .customAction("toggleLoudnessNormalization", {"enable": enable});
  }

  Future<void> toggleLoopMode() async {
    isLoopModeEnabled.isFalse
        ? _audioHandler.setRepeatMode(AudioServiceRepeatMode.one)
        : _audioHandler.setRepeatMode(AudioServiceRepeatMode.none);
    isLoopModeEnabled.value = !isLoopModeEnabled.value;
    await Hive.box("AppPrefs")
        .put("isLoopModeEnabled", isLoopModeEnabled.value);
  }

  Future<void> toggleQueueLoopMode({bool showMessage = true}) async {
    if (isShuffleModeEnabled.isTrue && isQueueLoopModeEnabled.isTrue) {
      if (!showMessage) return;
      ScaffoldMessenger.of(Get.context!).showSnackBar(snackbar(
          Get.context!, "queueLoopNotDisMsg1".tr,
          size: SanckBarSize.BIG, duration: const Duration(seconds: 2)));
      return;
    }

    if (isRadioModeOn && isQueueLoopModeEnabled.isFalse) {
      if (!showMessage) return;
      ScaffoldMessenger.of(Get.context!).showSnackBar(snackbar(
          Get.context!, "queueLoopNotDisMsg2".tr,
          size: SanckBarSize.BIG, duration: const Duration(seconds: 2)));
      return;
    }

    isQueueLoopModeEnabled.value = !isQueueLoopModeEnabled.value;
    await _audioHandler.customAction(
        "toggleQueueLoopMode", {"enable": isQueueLoopModeEnabled.value});
    await Hive.box("AppPrefs")
        .put("queueLoopModeEnabled", isQueueLoopModeEnabled.value);
  }

  Future<void> setVolume(int value) async {
    _audioHandler.customAction("setVolume", {"value": value});
    volume.value = value;
    await Hive.box("AppPrefs").put("volume", value);
  }

  void volumeUp() {
    int v = volume.value + 5;
    if (v > 100) v = 100;
    setVolume(v);
  }

  void volumeDown() {
    int v = volume.value - 5;
    if (v < 0) v = 0;
    setVolume(v);
  }

  void seekForward() {
    final newPosition =
        progressBarStatus.value.current + const Duration(seconds: 5);
    seek(newPosition > progressBarStatus.value.total
        ? progressBarStatus.value.total
        : newPosition);
  }

  void seekBackward() {
    final newPosition =
        progressBarStatus.value.current - const Duration(seconds: 5);
    seek(newPosition.isNegative ? Duration.zero : newPosition);
  }

  Future<void> mute() async {
    int? vol;
    if (volume.value != 0) {
      vol = 0;
    } else {
      vol = await Hive.box("AppPrefs").get("volume", defaultValue: 10);
      if (vol == 0) {
        vol = 10;
        await Hive.box("AppPrefs").put("volume", vol);
      }
    }
    _audioHandler.customAction("setVolume", {"value": vol!});
    volume.value = vol;
  }

  Future<void> _checkFav() async {
    isCurrentSongFav.value =
        (await Hive.openBox("LIBFAV")).containsKey(currentSong.value!.id);
  }

  Future<void> toggleFavourite() async {
    final currMediaItem = currentSong.value!;
    final box = await Hive.openBox("LIBFAV");
    isCurrentSongFav.isFalse
        ? box.put(currMediaItem.id, MediaItemBuilder.toJson(currMediaItem))
        : box.delete(currMediaItem.id);
    try {
      final playlistController = Get.find<PlaylistScreenController>(
          tag: const Key("LIBFAV").hashCode.toString());
      isCurrentSongFav.isFalse
          ? playlistController.addNRemoveItemsinList(currMediaItem,
              action: 'add', index: 0)
          : playlistController.addNRemoveItemsinList(currMediaItem,
              action: 'remove');

      // ignore: empty_catches
    } catch (e) {}
    isCurrentSongFav.value = !isCurrentSongFav.value;
    if (Get.find<SettingsScreenController>()
            .autoDownloadFavoriteSongEnabled
            .isTrue &&
        isCurrentSongFav.isTrue) {
      Get.find<Downloader>().download(currMediaItem);
    }
  }

  // ignore: prefer_typing_uninitialized_variables
  var recentItem;

  /// This function is used to add a mediaItem/Song to Recently played playlist
  Future<void> _addToRP(MediaItem mediaItem) async {
    if (recentItem != mediaItem) {
      final box = await Hive.openBox("LIBRP");
      String? removedSongId;
      if (box.keys.length >= 30) {
        removedSongId = box.getAt(0)['videoId'];
        box.deleteAt(0);
      }
      final valuesCopy = box.values.toList();
      for (int i = valuesCopy.length - 1; i >= 0; i--) {
        if (valuesCopy[i]['videoId'] == mediaItem.id) {
          box.deleteAt(i);
        }
      }
      box.add(MediaItemBuilder.toJson(mediaItem));
      try {
        final playlistController = Get.find<PlaylistScreenController>(
            tag: const Key("LIBRP").hashCode.toString());
        if (removedSongId != null) {
          playlistController.songList
              .removeWhere((element) => element.id == removedSongId);
        }
        // removes current duplicate item from list
        playlistController.songList
            .removeWhere((element) => element.id == mediaItem.id);
        // adds current item to list
        playlistController.addNRemoveItemsinList(mediaItem,
            action: 'add', index: 0);

        // ignore: empty_catches
      } catch (e) {}
    }
    recentItem = mediaItem;
  }

  /// Clears all cached lyric/translation state for the active track so stale
  /// translations or search results from a previous song never leak across.
  void resetLyricsState() {
    lyrics.value = {"synced": "", "plainLyrics": ""};
    originalLyrics.value = {"synced": "", "plainLyrics": ""};
    translatedLyrics.value = {"synced": "", "plainLyrics": ""};
    showTranslatedLyrics.value = false;
    isTranslating.value = false;
    lyricsSearchResults.value = <LyricsResult>[];
  }

  Future<void> loadLyricsOffset(String songId) async {
    try {
      final box = await Hive.openBox('lyricsOffsets');
      final saved = box.get(songId);
      if (currentSong.value?.id == songId) {
        lyricsOffsetMs.value = saved is int ? saved : 0;
      }
    } catch (_) {
      lyricsOffsetMs.value = 0;
    }
  }

  Future<void> adjustLyricsOffset(int deltaMs) async {
    final next = (lyricsOffsetMs.value + deltaMs).clamp(-15000, 15000);
    lyricsOffsetMs.value = next;
    final song = currentSong.value;
    if (song == null) return;
    try {
      final box = await Hive.openBox('lyricsOffsets');
      await box.put(song.id, next);
    } catch (_) {}
  }

  Future<void> resetLyricsOffset() async {
    lyricsOffsetMs.value = 0;
    final song = currentSong.value;
    if (song == null) return;
    try {
      final box = await Hive.openBox('lyricsOffsets');
      await box.delete(song.id);
    } catch (_) {}
  }

  Future<void> showLyrics() async {
    showLyricsflag.value = !showLyricsflag.value;
    if ((lyrics["synced"].isEmpty && lyrics['plainLyrics'].isEmpty) &&
        showLyricsflag.value) {
      final song = currentSong.value;
      if (song == null) return;
      isLyricsLoading.value = true;
      try {
        final Map<String, dynamic>? lyricsR =
            await SyncedLyricsService.getSyncedLyrics(
                song, progressBarStatus.value.total.inSeconds);
        if (currentSong.value?.id != song.id) return;
        if (lyricsR != null) {
          originalLyrics.value = Map<String, dynamic>.from(lyricsR);
          translatedLyrics.value = {"synced": "", "plainLyrics": ""};
          showTranslatedLyrics.value = false;
          lyrics.value = Map<String, dynamic>.from(lyricsR);
          isLyricsLoading.value = false;
          return;
        }

        // If not found in lrclib, just set to NA
        lyrics.value = {"synced": "", "plainLyrics": "NA"};
      } catch (e) {
        if (currentSong.value?.id != song.id) return;
        lyrics.value = {"synced": "", "plainLyrics": "NA"};
      }
      isLyricsLoading.value = false;
    }
  }

  Future<void> reloadLyrics() async {
    final song = currentSong.value;
    if (song == null) return;
    isLyricsLoading.value = true;
    await LyricsTranslationService.instance.clearTranslationsForSong(song.id);
    translatedLyrics.value = {"synced": "", "plainLyrics": ""};
    showTranslatedLyrics.value = false;
    lyricsSearchResults.value = <LyricsResult>[];
    try {
      final Map<String, dynamic>? lyricsR =
          await SyncedLyricsService.getSyncedLyrics(
              song, progressBarStatus.value.total.inSeconds,
              forceReload: true);
      if (currentSong.value?.id != song.id) return;
      if (lyricsR != null) {
        originalLyrics.value = Map<String, dynamic>.from(lyricsR);
        lyrics.value = Map<String, dynamic>.from(lyricsR);
        isLyricsLoading.value = false;
        return;
      }

      // If not found in providers, just set to NA
      resetLyricsState();
      lyrics.value = {"synced": "", "plainLyrics": "NA"};
    } catch (e) {
      if (currentSong.value?.id != song.id) return;
      lyrics.value = {"synced": "", "plainLyrics": "NA"};
    }
    isLyricsLoading.value = false;
  }

  /// Imports a local `.lrc`/`.txt` file as the current lyrics.
  ///
  /// WHAT: Lets users supply their own lyrics file when no provider has a match.
  /// WHY: This method was previously (incorrectly) named `translateLyrics`
  /// even though it never translated anything.
  Future<void> importLocalLyrics() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['lrc', 'txt'],
      );

      if (result != null && result.files.single.path != null) {
        isLyricsLoading.value = true;
        File file = File(result.files.single.path!);
        String fileContent = await file.readAsString();

        bool hasTimestamps = fileContent.contains(RegExp(r'\[\d+:\d+\.\d+\]'));

        final imported = <String, dynamic>{
          "synced": hasTimestamps ? fileContent : "",
          "plainLyrics": hasTimestamps ? "" : fileContent
        };
        final song = currentSong.value;
        if (song != null) {
          await LyricsTranslationService.instance
              .clearTranslationsForSong(song.id);
        }
        originalLyrics.value = Map<String, dynamic>.from(imported);
        translatedLyrics.value = {"synced": "", "plainLyrics": ""};
        showTranslatedLyrics.value = false;
        lyricsSearchResults.value = <LyricsResult>[];
        lyrics.value = imported;
        lyricsMode.value = hasTimestamps ? 0 : 1;
      }
    } catch (e) {
      printERROR(e);
    }
    isLyricsLoading.value = false;
  }

  /// Translates the current lyrics to English (opt-in, cached locally).
  ///
  /// WHAT: Sends the current lyric text to the configured translation provider
  /// only when the user explicitly taps the translate action, then keeps the
  /// original timestamps for synced lyrics.
  /// WHY: Lyrics are copyrighted; translation must never happen implicitly on
  /// song change, and users need English versions of foreign-language songs.
  Future<void> translateLyricsToEnglish() async {
    final song = currentSong.value;
    if (song == null) return;
    final current = Map<String, dynamic>.from(lyrics);
    final rawSynced = (current["synced"] as String? ?? '').trim();
    final rawPlain = (current["plainLyrics"] as String? ?? '').trim();
    final hasSynced = rawSynced.isNotEmpty && rawSynced != 'NA';
    final hasPlain = rawPlain.isNotEmpty && rawPlain != 'NA';
    if (!hasSynced && !hasPlain) return;

    if (isTranslating.isTrue) return;
    final target =
        Get.find<SettingsScreenController>().translationLanguage.value;
    // Translate in the background so original lyrics remain visible & usable.
    isTranslating.value = true;
    try {
      final service = LyricsTranslationService.instance;
      String translatedSynced = '';
      String translatedPlain = '';

      if (hasSynced) {
        translatedSynced = await service.translateLyrics(
              rawSynced,
              songId: '${song.id}_synced',
              target: target,
            ) ??
            '';
        if (currentSong.value?.id != song.id) return;
      }

      if (hasPlain) {
        translatedPlain = await service.translateLyrics(
              rawPlain,
              songId: '${song.id}_plain',
              target: target,
            ) ??
            '';
        if (currentSong.value?.id != song.id) return;
      } else if (translatedSynced.isNotEmpty) {
        // Derive plain translated text by stripping LRC timestamps so Plain mode
        // is also translated when only synced lyrics were available.
        translatedPlain = translatedSynced
            .replaceAll(RegExp(r'\[\d{1,2}:\d{2}(?:\.\d+)?\]\s*'), '')
            .trim();
      }

      if (translatedSynced.isNotEmpty || translatedPlain.isNotEmpty) {
        final translatedMap = <String, dynamic>{
          "synced": translatedSynced,
          "plainLyrics": translatedPlain.isNotEmpty ? translatedPlain : rawPlain,
        };

        // Keep a snapshot so the user can switch back to the original.
        if (!showTranslatedLyrics.value) {
          originalLyrics.value = Map<String, dynamic>.from(current);
        }
        translatedLyrics.value = translatedMap;
        showTranslatedLyrics.value = true;
        lyrics.value = Map<String, dynamic>.from(translatedMap);

        // Preserve the user's current Synced/Plain mode whenever possible.
        if (lyricsMode.value == 1 && translatedPlain.isNotEmpty) {
          lyricsMode.value = 1;
        } else if (translatedSynced.isNotEmpty) {
          lyricsMode.value = 0;
        } else {
          lyricsMode.value = 1;
        }

        // Put the translated variant in the search list and cache it.
        final variant = LyricsResult(
          synced: translatedMap["synced"] as String? ?? '',
          plain: translatedMap["plainLyrics"] as String? ?? '',
          providerId: 'translated_${service.lastProviderId ?? 'auto'}_$target',
          language: target,
          trackName: song.title,
          artistName: song.artist,
          albumName: song.album,
        );
        await LyricsService.instance.cacheLyrics(song.id, variant);
        if (!lyricsSearchResults.any(
          (item) => item.providerId == variant.providerId,
        )) {
          lyricsSearchResults.value = [...lyricsSearchResults, variant];
        }
      }
    } catch (error) {
      if (currentSong.value?.id != song.id) return;
      final status = error is DioException ? error.response?.statusCode : null;
      final details = error is DioException
          ? 'HTTP $status ${error.requestOptions.uri}'
          : error.toString();
      printERROR('Translation failed: $details');
      if (Get.context != null) {
        ScaffoldMessenger.of(Get.context!).showSnackBar(snackbar(
          Get.context!,
          "Translation failed: $details",
          size: SanckBarSize.BIG,
        ));
      }
    } finally {
      if (currentSong.value?.id == song.id) {
        isTranslating.value = false;
      }
    }
  }

  /// Switches between the original lyrics and their translation.
  ///
  /// WHAT: Translates on the first request, then flips between the cached
  /// original and translated copies without another network call.
  /// WHY: Users want a toggle so they can compare the original and translation.
  Future<void> toggleTranslation() async {
    final hasTranslation =
        (translatedLyrics["synced"] as String? ?? '').trim().isNotEmpty ||
            (translatedLyrics["plainLyrics"] as String? ?? '')
                .trim()
                .isNotEmpty;
    if (!hasTranslation) {
      await translateLyricsToEnglish();
      return;
    }
    showTranslatedLyrics.value = !showTranslatedLyrics.value;
    final next = Map<String, dynamic>.from(
      showTranslatedLyrics.value ? translatedLyrics : originalLyrics,
    );
    lyrics.value = Map<String, dynamic>.from(next);
    // Only force a mode switch if the currently active mode has no text.
    final activeHasText = lyricsMode.value == 0
        ? (next["synced"] as String? ?? '').trim().isNotEmpty
        : (next["plainLyrics"] as String? ?? '').trim().isNotEmpty;
    if (!activeHasText) {
      lyricsMode.value =
          (next["synced"] as String? ?? '').trim().isEmpty ? 1 : 0;
    }
  }

  /// Selects the lyrics provider and refreshes the current track.
  void setLyricsProvider(String providerId) {
    LyricsService.instance.setProvider(providerId);
    reloadLyrics();
  }

  /// Fetches every lyrics match for the current song (no website required).
  Future<void> searchLyrics() async {
    final song = currentSong.value;
    if (song == null) return;
    isLyricsSearching.value = true;
    try {
      lyricsSearchResults.value = await LyricsService.instance.searchLyrics(
        TrackQuery(
          id: song.id,
          title: song.title,
          artist: song.artist,
          album: song.album,
          durationSeconds: song.duration?.inSeconds ?? 0,
        ),
        songId: song.id,
      );
    } catch (error) {
      printERROR(error);
      lyricsSearchResults.value = [];
    } finally {
      isLyricsSearching.value = false;
    }
  }

  /// Applies a user-selected search result and persists it locally.
  Future<void> applyLyricsResult(LyricsResult result) async {
    final selected = <String, dynamic>{
      "synced": result.synced,
      "plainLyrics": result.plain,
    };
    originalLyrics.value = Map<String, dynamic>.from(selected);
    translatedLyrics.value = {"synced": "", "plainLyrics": ""};
    showTranslatedLyrics.value = false;
    lyrics.value = selected;
    lyricsMode.value = result.synced.trim().isEmpty ? 1 : 0;
    final song = currentSong.value;
    if (!result.providerId.startsWith('translated_') && song != null) {
      await LyricsTranslationService.instance.clearTranslationsForSong(song.id);
    }
    if (song != null) {
      await LyricsService.instance.cacheLyrics(song.id, result);
    }
  }

  void changeLyricsMode(int? val) {
    Hive.box("AppPrefs").put("lyricsMode", val);
    lyricsMode.value = val!;
  }

  void sleepEndOfSong() {
    isSleepTimerActive.value = true;
    isSleepEndOfSongActive.value = true;
  }

  void startSleepTimer(int minutes) {
    timerDuration = minutes * 60;
    isSleepTimerActive.value = true;
    if ((sleepTimer != null && !sleepTimer!.isActive) || sleepTimer == null) {
      sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (timer.tick == timerDuration) {
          sleepTimer?.cancel();
          pause();
          isSleepTimerActive.value = false;
          timerDuration = 0;
          timerDurationLeft.value = 0;
        } else {
          timerDurationLeft.value = timerDuration - timer.tick;
        }
      });
    }
  }

  void addFiveMinutes() {
    timerDuration += 300;
  }

  void cancelSleepTimer() {
    if (isSleepEndOfSongActive.isTrue) {
      isSleepEndOfSongActive.value = false;
    }
    sleepTimer?.cancel();
    isSleepTimerActive.value = false;
    timerDuration = 0;
    timerDurationLeft.value = 0;
  }

  Future<void> openEqualizer() async {
    await _audioHandler.customAction("openEqualizer");
  }

  /// Called from audio handler in case audio is not playable
  /// or returned streamInfo null due to network error
  void notifyPlayError(String message) {
    ScaffoldMessenger.of(Get.context!).showSnackBar(snackbar(
        Get.context!, message == "networkError" ? message.tr : message,
        size: SanckBarSize.MEDIUM));
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _audioHandler.customAction('dispose');
    keyboardSubscription.cancel();
    scrollController.dispose();
    gesturePlayerStateAnimationController?.dispose();
    sleepTimer?.cancel();
    if (GetPlatform.isWindows) {
      Get.delete<WindowsAudioService>();
    }
    // ensure wakelock disabled when player controller disposed
    try {
      _setWakelock(false);
    } catch (e) {
      printERROR(e);
    }
    super.dispose();
  }
}

enum PlayButtonState { paused, playing, loading }

class HarmonyLyricUI extends LyricUI {
  final double defaultSize;
  final double defaultExtSize;
  final double otherMainSize;
  final double bias;
  final double lineGap;
  final double inlineGap;
  final LyricAlign lyricAlign;
  final LyricBaseLine lyricBaseLine;
  final bool highlight;
  final HighlightDirection highlightDirection;

  HarmonyLyricUI({
    this.defaultSize = 20,
    this.defaultExtSize = 12,
    this.otherMainSize = 16,
    this.bias = 0.5,
    this.lineGap = 25,
    this.inlineGap = 25,
    this.lyricAlign = LyricAlign.CENTER,
    this.lyricBaseLine = LyricBaseLine.CENTER,
    this.highlight = true,
    this.highlightDirection = HighlightDirection.LTR,
  });

  @override
  TextStyle getPlayingExtTextStyle() =>
      TextStyle(color: Colors.grey[300], fontSize: defaultExtSize);

  @override
  TextStyle getOtherExtTextStyle() => TextStyle(
        color: Colors.grey[300],
        fontSize: defaultExtSize,
      );

  @override
  TextStyle getOtherMainTextStyle() =>
      TextStyle(color: Colors.grey[200], fontSize: otherMainSize);

  @override
  TextStyle getPlayingMainTextStyle() => TextStyle(
        color: Colors.white,
        fontSize: defaultSize,
        fontWeight: FontWeight.bold, // BOLD ACTIVE LYRIC
      );

  @override
  double getInlineSpace() => inlineGap;

  @override
  double getLineSpace() => lineGap;

  @override
  double getPlayingLineBias() => bias;

  @override
  LyricAlign getLyricHorizontalAlign() => lyricAlign;

  @override
  LyricBaseLine getBiasBaseLine() => lyricBaseLine;

  @override
  bool enableHighlight() => highlight;

  @override
  HighlightDirection getHighlightDirection() => highlightDirection;
}
