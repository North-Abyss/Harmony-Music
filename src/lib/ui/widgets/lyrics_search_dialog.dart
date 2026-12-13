import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/ui/player/player_controller.dart';
import 'common_dialog_widget.dart';
import 'loader.dart';

/// Lists every lyrics match found by the selected providers.
///
/// WHAT: Shows provider metadata and lets the user pick one result which is
/// applied to the current song immediately.
/// WHY: Fuzzy lyrics search often returns several candidates; users asked to
/// see all results in-app rather than opening a lyrics website.
class LyricsSearchDialog extends StatelessWidget {
  const LyricsSearchDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<PlayerController>();
    return CommonDialog(
      maxWidth: 700,
      child: SizedBox(
        height: 420,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Row(
                children: [
                  Text(
                    "Lyrics search results",
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Obx(() {
                if (controller.isLyricsSearching.isTrue) {
                  return const Center(child: LoadingIndicator());
                }
                final results = controller.lyricsSearchResults;
                if (results.isEmpty) {
                  return Center(
                    child: Text(
                      "No lyrics matches found",
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    final result = results[index];
                    final subtitle = <String>[
                      if (result.artistName != null) result.artistName!,
                      if (result.albumName != null) result.albumName!,
                      result.providerId,
                      result.synced.trim().isEmpty ? "plain" : "synced",
                      if (result.looksEnglish) "EN",
                      if (result.providerId.startsWith('translated'))
                        "translated",
                    ].join(" • ");
                    return ListTile(
                      title: Text(
                        result.trackName ??
                            controller.currentSong.value?.title ??
                            'Unknown track',
                      ),
                      subtitle: Text(subtitle),
                      trailing: result.providerId.startsWith('translated')
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.translate),
                              tooltip: "Translate this match and add to list",
                              onPressed: () async {
                                await controller.applyLyricsResult(result);
                                await controller.translateLyricsToEnglish();
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              },
                            ),
                      onTap: () {
                        controller.applyLyricsResult(result);
                        Navigator.of(context).pop();
                      },
                    );
                  },
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}
