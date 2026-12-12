import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:harmonymusic/ui/utils/theme_controller.dart';
import 'package:toggle_switch/toggle_switch.dart';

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
                  ToggleSwitch(
                    minWidth: 90.0,
                    cornerRadius: 20.0,
                    activeBgColors: [
                      [Theme.of(context).primaryColor.withLightness(0.4)],
                      [Theme.of(context).primaryColor.withLightness(0.4)]
                    ],
                    activeFgColor: Colors.white,
                    inactiveBgColor: Theme.of(context).colorScheme.secondary,
                    inactiveFgColor: Colors.white,
                    initialLabelIndex: playerController.lyricsMode.value,
                    totalSwitches: 2,
                    labels: ['synced'.tr, 'plain'.tr],
                    radiusStyle: true,
                    onToggle: playerController.changeLyricsMode,
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    onPressed: () => playerController.reloadLyrics(),
                    icon: const Icon(Icons.refresh),
                    color: Colors.white,
                    tooltip: "Reload Lyrics",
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
                        "Translate to English (LibreTranslate, sends lyrics to the selected server)",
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
