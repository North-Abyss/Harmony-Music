import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../screens/Settings/settings_screen_controller.dart';
import '../../widgets/lyrics_search_dialog.dart';
import '../player_controller.dart';

/// Lyrics controls shared by the dialog and the big player screen.
class LyricsSwitch extends StatelessWidget {
  const LyricsSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final PlayerController playerController = Get.find<PlayerController>();
    final targetCode =
        Get.find<SettingsScreenController>().translationLanguage.value;

    Future<void> handleMenu(String choice) async {
      switch (choice) {
        case 'reload':
          await playerController.reloadLyrics();
          break;
        case 'search':
          await playerController.searchLyrics();
          if (Get.context != null) {
            Get.dialog(const LyricsSearchDialog());
          }
          break;
        case 'local':
          await playerController.importLocalLyrics();
          break;
        case 'translate':
          await playerController.toggleTranslation();
          break;
        default:
          playerController.setLyricsProvider(choice);
      }
    }

    return Obx(
      () => playerController.showLyricsflag.value
          ? Padding(
              padding: const EdgeInsets.only(bottom: 10.0),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Synced/plain display mode.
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
                  // Original vs translated (first tap translates).
                  SegmentedButton<bool>(
                    segments: [
                      const ButtonSegment<bool>(
                        value: false,
                        label: Text('OG'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text(targetCode.toUpperCase()),
                      ),
                    ],
                    selected: <bool>{
                      playerController.showTranslatedLyrics.value
                    },
                    onSelectionChanged: (selection) =>
                        playerController.toggleTranslation(),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert),
                    color: Theme.of(context).colorScheme.surface,
                    tooltip:
                        "Lyrics: reload, search, source, local file, translate",
                    onSelected: handleMenu,
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'reload',
                        child: Text('Reload lyrics'),
                      ),
                      const PopupMenuItem(
                        value: 'search',
                        child: Text('Search all matches (top 10)'),
                      ),
                      const PopupMenuItem(
                        value: 'translate',
                        child: Text('Translate / switch original'),
                      ),
                      const PopupMenuItem(
                        value: 'local',
                        child: Text('Import local .lrc / .txt'),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'lrclib',
                        child: Text('Source: LRCLib (synced + plain)'),
                      ),
                      const PopupMenuItem(
                        value: 'lyricsovh',
                        child: Text('Source: lyrics.ovh (plain only)'),
                      ),
                    ],
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
