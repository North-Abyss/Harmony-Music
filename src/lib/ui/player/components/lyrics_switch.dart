import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../widgets/lyrics_search_dialog.dart';
import '../player_controller.dart';

class LyricsSwitch extends StatelessWidget {
  const LyricsSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final PlayerController playerController = Get.find<PlayerController>();
    return Obx(
      () => playerController.showLyricsflag.value
          ? Padding(
              padding: const EdgeInsets.only(bottom: 10.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Built-in Material 3 segmented control replaces the
                  // unmaintained toggle_switch package (incompatible with
                  // Flutter 3.50 constant evaluation).
                  SegmentedButton<int>(
                    segments: [
                      ButtonSegment<int>(
                        value: 0,
                        label: Text('synced'.tr),
                        icon: const Icon(Icons.subtitles),
                      ),
                      ButtonSegment<int>(
                        value: 1,
                        label: Text('plain'.tr),
                        icon: const Icon(Icons.text_fields),
                      ),
                    ],
                    selected: <int>{playerController.lyricsMode.value},
                    onSelectionChanged: (selection) {
                      playerController.changeLyricsMode(selection.first);
                    },
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    onPressed: () => playerController.reloadLyrics(),
                    icon: const Icon(Icons.refresh),
                    color: Colors.white,
                    tooltip: "Reload Lyrics",
                  ),
                  IconButton(
                    onPressed: () async {
                      await playerController.searchLyrics();
                      if (Get.context != null) {
                        Get.dialog(const LyricsSearchDialog());
                      }
                    },
                    icon: const Icon(Icons.search),
                    color: Colors.white,
                    tooltip: "Search all lyrics results",
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.source),
                    color: Theme.of(context).colorScheme.surface,
                    tooltip: "Select lyrics source",
                    onSelected: playerController.setLyricsProvider,
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'lrclib',
                        child: Text('LRCLib (synced + plain)'),
                      ),
                      PopupMenuItem(
                        value: 'lyricsovh',
                        child: Text('lyrics.ovh (plain only)'),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () =>
                        playerController.translateLyricsToEnglish(),
                    icon: const Icon(Icons.translate),
                    color: Colors.white,
                    tooltip:
                        "Translate to English (LibreTranslate, then MyMemory fallback; sends lyrics off-device)",
                  ),
                  IconButton(
                    onPressed: () => playerController.importLocalLyrics(),
                    icon: const Icon(Icons.file_upload),
                    color: Colors.white,
                    tooltip: "Pick Local Lyrics",
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
