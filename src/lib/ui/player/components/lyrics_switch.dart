import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../services/lyrics_provider.dart';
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

    void openLyricsSheet() {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        constraints: const BoxConstraints(maxWidth: 500),
        backgroundColor: Theme.of(context).bottomSheetTheme.backgroundColor ??
            Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(14.0)),
        ),
        barrierColor: Colors.black.withAlpha(110),
        builder: (sheetContext) => _LyricsOptionsSheet(
          playerController: playerController,
          targetCode: targetCode,
        ),
      );
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fg = isDark ? Colors.white : theme.colorScheme.onSurface;
    final mutedFg = fg.withValues(alpha: 0.72);
    final borderColor = fg.withValues(alpha: 0.35);
    final selectedBg = fg.withValues(alpha: 0.18);

    Widget buildSoftChip({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      IconData? icon,
      bool isLoading = false,
      String? tooltip,
    }) {
      final chip = Material(
        color: selected ? selectedBg : Colors.transparent,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? fg.withValues(alpha: 0.55) : borderColor,
            width: 0.9,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isLoading) ...[
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: fg,
                    ),
                  ),
                  const SizedBox(width: 5),
                ] else if (icon != null) ...[
                  Icon(icon, size: 14, color: selected ? fg : mutedFg),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  maxLines: 1,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected ? fg : mutedFg,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return tooltip == null ? chip : Tooltip(message: tooltip, child: chip);
    }

    return Obx(
      () => playerController.showLyricsflag.value
          ? Padding(
              padding: const EdgeInsets.only(bottom: 10.0),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    buildSoftChip(
                      label: 'synced'.tr,
                      selected: playerController.lyricsMode.value == 0,
                      onTap: () => playerController.changeLyricsMode(0),
                    ),
                    const SizedBox(width: 6),
                    buildSoftChip(
                      label: 'plain'.tr,
                      selected: playerController.lyricsMode.value == 1,
                      onTap: () => playerController.changeLyricsMode(1),
                    ),
                    const SizedBox(width: 6),
                    buildSoftChip(
                      label: playerController.isTranslating.value
                          ? '...'
                          : targetCode.toUpperCase(),
                      icon: Icons.translate,
                      isLoading: playerController.isTranslating.value,
                      selected: playerController.showTranslatedLyrics.value,
                      tooltip: playerController.isTranslating.value
                          ? 'Translating lyrics in background...'
                          : playerController.showTranslatedLyrics.value
                              ? 'Show original lyrics'
                              : 'Translate lyrics to ${targetCode.toUpperCase()}',
                      onTap: () => playerController.toggleTranslation(),
                    ),
                    const SizedBox(width: 2),
                    IconButton(
                      onPressed: openLyricsSheet,
                      iconSize: 20,
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Lyrics options',
                      icon: Icon(Icons.more_vert, color: mutedFg),
                    ),
                  ],
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Bottom sheet styled to match `SongInfoBottomSheet` for all lyrics actions,
/// per-song sync offset nudging, and provider selection.
class _LyricsOptionsSheet extends StatelessWidget {
  const _LyricsOptionsSheet({
    required this.playerController,
    required this.targetCode,
  });

  final PlayerController playerController;
  final String targetCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final song = playerController.currentSong.value;
    final activeProvider = LyricsService.instance.providerId;

    Widget buildSourceTile({
      required String id,
      required String title,
      required String subtitle,
      required IconData icon,
    }) {
      final selected = activeProvider == id;
      return ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle, style: theme.textTheme.bodySmall),
        trailing: selected
            ? Icon(Icons.check_circle, color: theme.colorScheme.secondary)
            : null,
        onTap: () {
          Navigator.pop(context);
          playerController.setLyricsProvider(id);
        },
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                leading: const Icon(Icons.lyrics_outlined, size: 28),
                title: Text(
                  song?.title ?? 'Lyrics',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
                subtitle: Text(
                  'Lyrics options',
                  style: theme.textTheme.bodySmall,
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const Divider(height: 1),
              // Per-song sync offset control.
              Obx(() {
                final seconds = playerController.lyricsOffsetMs.value / 1000.0;
                final formatted =
                    '${seconds >= 0 ? '+' : ''}${seconds.toStringAsFixed(1)}s';
                return Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.av_timer),
                      const SizedBox(width: 14),
                      Text('Sync offset', style: theme.textTheme.bodyLarge),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Delay lyrics by 0.5s',
                        onPressed: () =>
                            playerController.adjustLyricsOffset(-500),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      InkWell(
                        onTap: () => playerController.resetLyricsOffset(),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          child: Text(
                            formatted,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Advance lyrics by 0.5s',
                        onPressed: () =>
                            playerController.adjustLyricsOffset(500),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                );
              }),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.refresh),
                title: const Text('Reload lyrics'),
                onTap: () {
                  Navigator.pop(context);
                  playerController.reloadLyrics();
                },
              ),
              ListTile(
                leading: const Icon(Icons.search),
                title: const Text('Search all matches (top 10)'),
                onTap: () async {
                  Navigator.pop(context);
                  await playerController.searchLyrics();
                  if (Get.context != null) {
                    Get.dialog(const LyricsSearchDialog());
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.translate),
                title: Text(
                  playerController.showTranslatedLyrics.value
                      ? 'Show original lyrics'
                      : 'Translate to ${targetCode.toUpperCase()}',
                ),
                onTap: () {
                  Navigator.pop(context);
                  playerController.toggleTranslation();
                },
              ),
              ListTile(
                leading: const Icon(Icons.upload_file),
                title: const Text('Import local .lrc / .txt'),
                onTap: () {
                  Navigator.pop(context);
                  playerController.importLocalLyrics();
                },
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 2),
                child: Text(
                  'Lyrics source',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.textTheme.bodySmall?.color,
                  ),
                ),
              ),
              buildSourceTile(
                id: 'lrclib',
                title: 'LRCLib',
                subtitle: 'Synced + plain (open community)',
                icon: Icons.subtitles_outlined,
              ),
              buildSourceTile(
                id: 'kugou',
                title: 'KuGou',
                subtitle: 'Synced (great for JP / KR / CN / anime)',
                icon: Icons.music_note_outlined,
              ),
              buildSourceTile(
                id: 'lyricsovh',
                title: 'lyrics.ovh',
                subtitle: 'Plain lyrics fallback',
                icon: Icons.text_fields,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
