import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:harmonymusic/services/export_service.dart';
import 'package:harmonymusic/ui/screens/Settings/settings_screen_controller.dart';
import 'package:harmonymusic/ui/widgets/loader.dart';
import 'package:harmonymusic/ui/widgets/snackbar.dart';

import '../../services/permission_service.dart';
import 'common_dialog_widget.dart';

class ExportFileDialog extends StatelessWidget {
  const ExportFileDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final exportFileDialogController = Get.put(ExportFileDialogController());
    return CommonDialog(
      child: Container(
        height: 300,
        padding:
            const EdgeInsets.only(top: 20, bottom: 30, left: 20, right: 20),
        child: Stack(
          children: [
            Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Container(
                padding: const EdgeInsets.only(bottom: 10.0, top: 10),
                child: Text(
                  "exportDowloadedFiles".tr,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              SizedBox(
                height: 150,
                child: Center(
                  child: Obx(() => exportFileDialogController.isComplete
                      ? Text("exportMsg".tr)
                      : exportFileDialogController.exportRunning.isTrue
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                    "${exportFileDialogController.exportProgress.toInt()}/${exportFileDialogController.filesToExport.length}",
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                const SizedBox(
                                  height: 10,
                                ),
                                Text("exporting".tr)
                              ],
                            )
                          : exportFileDialogController.ready.isTrue
                              ? Text(
                                  "${exportFileDialogController.filesToExport.length} ${"downFilesFound".tr}")
                              : exportFileDialogController.scanning.isTrue
                                  ? Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const LoadingIndicator(),
                                        const SizedBox(
                                          height: 10,
                                        ),
                                        Text("scanning".tr)
                                      ],
                                    )
                                  : const SizedBox()),
                ),
              ),
              SizedBox(
                width: double.maxFinite,
                child: Align(
                  child: Container(
                    decoration: BoxDecoration(
                        color: Theme.of(context).textTheme.titleLarge!.color,
                        borderRadius: BorderRadius.circular(10)),
                    child: InkWell(
                      onTap: () {
                        if (exportFileDialogController.isComplete) {
                          Navigator.of(context).pop();
                        } else {
                          exportFileDialogController.export();
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 15.0, vertical: 10),
                        child: Obx(
                          () => Text(
                            exportFileDialogController.isComplete
                                ? "close".tr
                                : "export".tr,
                            style:
                                TextStyle(color: Theme.of(context).canvasColor),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class ExportFileDialogController extends GetxController {
  final scanning = true.obs;
  final ready = false.obs;
  final exportRunning = false.obs;
  final exportProgress = 0.obs;
  final lastOutcome = Rxn<ExportOutcome>();
  List<String> filesToExport = [];

  final ExportService _exportService = ExportService();

  /// True only when there was at least one file and every one was processed.
  bool get isComplete =>
      filesToExport.isNotEmpty && exportProgress.value == filesToExport.length;

  @override
  void onInit() {
    scanFilesToExport();
    super.onInit();
  }

  Future<void> scanFilesToExport() async {
    try {
      final settings = Get.find<SettingsScreenController>();
      final entities = _exportService.scanDownloadedFiles(
        "${settings.supportDirPath}/Music",
      );
      filesToExport = entities.map((entity) => entity.path).toList();
    } catch (_) {
      filesToExport = [];
    }
    scanning.value = false;
    ready.value = true;
  }

  Future<void> export() async {
    if (!await PermissionService.getExtStoragePermission()) return;
    if (filesToExport.isEmpty) return;

    exportProgress.value = 0;
    exportRunning.value = true;
    try {
      final settings = Get.find<SettingsScreenController>();
      final directory = await _exportService.resolveExportDirectory(
        settings.exportLocationPath.value,
      );
      settings.exportLocationPath.value = directory.path;

      final outcome = await _exportService.exportFiles(
        filesToExport,
        directory.path,
        onProgress: (done, total) => exportProgress.value = done,
      );
      lastOutcome.value = outcome;

      if (outcome.errors.isNotEmpty && Get.context != null) {
        ScaffoldMessenger.of(Get.context!).showSnackBar(snackbar(
          Get.context!,
          "Export failed for ${outcome.failed} file(s): ${outcome.errors.first}",
          size: SanckBarSize.BIG,
        ));
      }
    } catch (error) {
      if (Get.context != null) {
        ScaffoldMessenger.of(Get.context!).showSnackBar(snackbar(
          Get.context!,
          error.toString(),
          size: SanckBarSize.BIG,
        ));
      }
    } finally {
      exportRunning.value = false;
    }
  }
}
