import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/material_symbols_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:settings_tiles/settings_tiles.dart';
import 'package:simple_icons/simple_icons.dart';

import '../../../common/actions/backup.dart';
import '../../../common/constants/constants.dart';
import '../../../common/constants/paddings.dart';
import '../../../common/extensions/build_context_extension.dart';
import '../../../common/extensions/string_extension.dart';
import '../../../common/navigation/app_bars/basic_app_bar.dart';
import '../../../common/navigation/top_navigation.dart';
import '../../../common/preferences/preference_key.dart';
import '../../../common/ui/snack_bar_utils.dart';
import '../../../models/note/note_format.dart';
import '../../../providers/labels/labels/labels_provider.dart';
import '../../../providers/labels/labels_list/labels_list_provider.dart';
import '../../../providers/labels/labels_navigation/labels_navigation_provider.dart';
import '../../../providers/notes/notes_provider.dart';
import '../../../providers/notifiers/notifiers.dart';
import '../../../providers/preferences/preferences_provider.dart';
import '../../../services/backup/auto_backup_service.dart';
import '../../../services/backup/backup_service.dart';
import '../dialogs/auto_export_password_dialog.dart';
import '../dialogs/manual_export_dialog.dart';

/// Settings related to the backup of the notes.
class SettingsBackupPage extends ConsumerStatefulWidget {
  /// Default constructor.
  const SettingsBackupPage({super.key});

  @override
  ConsumerState<SettingsBackupPage> createState() => _SettingsBackupPageState();
}

class _SettingsBackupPageState extends ConsumerState<SettingsBackupPage> {
  /// Asks the user to choose a JSON file to import.
  ///
  /// If the file is encrypted, asks for the password used to encrypt it.
  Future<void> import() async {
    // The page can be left during the import, but the providers must still be refreshed
    final container = ProviderScope.containerOf(context, listen: false);

    try {
      final imported = await ManualBackupService().import(context);

      if (imported) {
        await container.read(labelsProvider.notifier).get();
        await container.read(labelsListProvider.notifier).get();
        await container.read(labelsNavigationProvider.notifier).get();
        // Invalidate all the notes providers, including the ones of the labels that are not shown
        container.invalidate(notesProvider);
        container.read(preferencesProvider.notifier).reset();

        if (mounted) {
          SnackBarUtils().show(context, text: context.l.snack_bar_import_success);

          setState(() {});
        }
      }
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);

      if (mounted) {
        SnackBarUtils().show(context, text: exception.toString());
      }
    }
  }

  /// Asks the user to configure the immediate export as JSON.
  ///
  /// Asks whether to encrypt and where to store the export file.
  Future<void> exportAsJson() async {
    await showAdaptiveDialog<(bool, String?)?>(
      context: context,
      useRootNavigator: false,
      builder: (context) => const ManualExportDialog(),
    ).then((shouldEncrypt) async {
      if (shouldEncrypt == null) {
        return;
      }

      final encrypt = shouldEncrypt.$1;

      try {
        final password = shouldEncrypt.$2;
        final exported = await ManualBackupService().manuallyExportAsJson(encrypt: encrypt, password: password);

        if (mounted) {
          SnackBarUtils().showExportResult(context, exported: exported);
        }
      } catch (exception, stackTrace) {
        logger.e(exception.toString(), exception, stackTrace);

        if (mounted) {
          SnackBarUtils().show(context, text: exception.toString());
        }
      }
    });
  }

  /// Asks the user to configure the immediate export of the notes in files in the [format], in a ZIP archive.
  ///
  /// Asks where to store the export file.
  Future<void> exportAsZip(NoteFormat format) async {
    try {
      final exported = await ManualBackupService().exportAsZip(context, format);

      if (mounted) {
        SnackBarUtils().showExportResult(context, exported: exported);
      }
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);

      if (mounted) {
        SnackBarUtils().show(context, text: exception.toString());
      }
    }
  }

  /// Toggles the setting to enable the automatic export.
  Future<void> toggleEnableAutoExport(bool toggled) async {
    await PreferenceKey.enableAutoExport.set(toggled);

    if (mounted) {
      setState(() {});
    }

    if (!toggled) {
      await PreferenceKey.lastAutoExportDate.remove();
      await disableAutoExportEncryption();

      return;
    }

    // No need to await this, it can be performed in the background
    unawaited(performAutoExportOrWarn());
  }

  /// Disables the automatic export encryption and removes its password.
  ///
  /// The encryption is disabled first, so that it is even if the password cannot be removed from the secure storage.
  Future<void> disableAutoExportEncryption() async {
    await PreferenceKey.autoExportEncryption.set(false);

    if (mounted) {
      setState(() {});
    }

    try {
      await PreferenceKey.autoExportPassword.remove();
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);
    }
  }

  /// Toggles the setting to enable the automatic export encryption.
  ///
  /// If enabled, asks the user for the password used for the encryption.
  Future<void> toggleAutoExportEncryption(bool toggled) async {
    if (!toggled) {
      await disableAutoExportEncryption();

      return;
    }

    await showAdaptiveDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AutoExportPasswordDialog(
        title: context.l.settings_auto_export_encryption,
        description: context.l.dialog_export_encryption_description_password,
        secondaryDescription: context.l.dialog_export_encryption_secondary_description_auto,
      ),
    ).then((autoExportPassword) async {
      if (autoExportPassword == null) {
        return;
      }

      try {
        // Set the password first, so that the encryption is not enabled without it
        await PreferenceKey.autoExportPassword.set(autoExportPassword);
        await PreferenceKey.autoExportEncryption.set(true);
      } catch (exception, stackTrace) {
        logger.e(exception.toString(), exception, stackTrace);

        if (mounted) {
          SnackBarUtils().show(context, text: exception.toString());
        }
      }

      if (mounted) {
        setState(() {});
      }
    });
  }

  /// Sets automatic export frequency to [frequency].
  Future<void> submittedAutoExportFrequency(double frequency) async {
    setState(() {
      PreferenceKey.autoExportFrequency.set(frequency.toInt());
    });
  }

  /// Asks the user to choose a directory for the automatic export.
  Future<void> setAutoExportDirectory() async {
    await selectBackupDirectory();

    setState(() {});
  }

  /// Resets the directory of the automatic export to its default value.
  Future<void> resetAutoExportDirectory() async {
    await PreferenceKey.autoExportDirectory.remove();

    await AutoExportUtils().setAutoExportDirectory();

    setState(() {});
  }

  /// Returns the automatic export directory as a readable path.
  ///
  /// The default directory, in the application storage, is shown as such. A directory chosen by the user is shown as
  /// its storage volume and its path inside it, or as its full URI if it can't be read.
  String autoExportDirectoryLabel(BuildContext context) {
    if (PreferenceKey.autoExportDirectory.preferenceOrDefault.isEmpty) {
      return context.l.settings_auto_export_directory_default;
    }

    final directory = AutoExportUtils().autoExportDirectory;
    final safPath = directory.safPath;
    if (safPath == null) {
      return Uri.decodeFull(directory);
    }

    final volume = safPath.volume;
    if (volume == null) {
      return safPath.path;
    }

    final volumeName = volume == 'primary'
        ? context.l.settings_auto_export_directory_internal_storage
        : context.l.settings_auto_export_directory_external_storage;

    return safPath.path.isEmpty ? volumeName : '$volumeName › ${safPath.path}';
  }

  @override
  Widget build(BuildContext context) {
    final enableAutoExport = PreferenceKey.enableAutoExport.preferenceOrDefault;
    final autoExportFrequency = PreferenceKey.autoExportFrequency.preferenceOrDefault;
    final autoExportEncryption = PreferenceKey.autoExportEncryption.preferenceOrDefault;
    final autoExportDirectory = autoExportDirectoryLabel(context);

    return Scaffold(
      appBar: TopNavigation(appbar: BasicAppBar(title: context.l.navigation_settings_backup)),
      body: ValueListenableBuilder(
        valueListenable: backupRunningNotifier,
        builder: (context, isBackupRunning, child) => Column(
          children: [
            if (isBackupRunning) ...[
              const LinearProgressIndicator(),
              Padding(
                padding: Paddings.page,
                child: Text(context.l.settings_backup_running, textAlign: TextAlign.center),
              ),
            ],
            Expanded(
              child: SingleChildScrollView(
                child: Padding(
                  padding: Paddings.bottomSystemUi,
                  child: Column(
                    children: [
                      SettingSection(
                        title: SettingSectionTitle(context.l.settings_backup_import),
                        tiles: [
                          SettingActionTile(
                            enabled: !isBackupRunning,
                            icon: SettingTileIcon(Icons.file_upload),
                            title: Text(context.l.settings_import),
                            description: Text(context.l.settings_import_description),
                            onTap: () => backupRunningNotifier.run(import),
                          ),
                        ],
                      ),
                      SettingSection(
                        title: SettingSectionTitle(context.l.settings_backup_manual_export),
                        tiles: [
                          SettingActionTile(
                            enabled: !isBackupRunning,
                            icon: SettingTileIcon(SimpleIcons.json),
                            title: Text(context.l.settings_export_json),
                            description: Text(context.l.settings_export_json_description),
                            onTap: () => backupRunningNotifier.run(exportAsJson),
                          ),
                          SettingActionTile(
                            enabled: !isBackupRunning,
                            icon: SettingTileIcon(SimpleIcons.markdown),
                            title: Text(context.l.settings_export_markdown),
                            description: Text(context.l.settings_export_markdown_description),
                            onTap: () => backupRunningNotifier.run(() => exportAsZip(NoteFormat.markdown)),
                          ),
                          SettingActionTile(
                            enabled: !isBackupRunning,
                            icon: SettingTileIcon(NoteFormat.text.icon),
                            title: Text(context.l.settings_export_text),
                            description: Text(context.l.settings_export_text_description),
                            onTap: () => backupRunningNotifier.run(() => exportAsZip(NoteFormat.text)),
                          ),
                        ],
                      ),
                      SettingSection(
                        title: SettingSectionTitle(context.l.settings_backup_auto_export),
                        tiles: [
                          SettingSwitchTile(
                            enabled: !isBackupRunning,
                            icon: SettingTileIcon(Icons.settings_backup_restore),
                            title: Text(context.l.settings_auto_export),
                            description: Text(context.l.settings_auto_export_description),
                            toggled: enableAutoExport,
                            onChanged: toggleEnableAutoExport,
                          ),
                          SettingSwitchTile(
                            enabled: enableAutoExport,
                            icon: SettingTileIcon(Icons.enhanced_encryption),
                            title: Text(context.l.settings_auto_export_encryption),
                            description: Text(context.l.settings_auto_export_encryption_description),
                            toggled: autoExportEncryption,
                            onChanged: toggleAutoExportEncryption,
                          ),
                          SettingCustomSliderTile(
                            enabled: enableAutoExport,
                            icon: SettingTileIcon(Symbols.calendar_clock),
                            title: Text(context.l.settings_auto_export_frequency),
                            value: SettingTileValue(
                              context.l.settings_auto_export_frequency_value(autoExportFrequency.toString()),
                              enabled: enableAutoExport,
                            ),
                            description: Text(context.l.settings_auto_export_frequency_description),
                            dialogTitle: context.l.settings_auto_export_frequency,
                            label: (frequency) =>
                                context.l.settings_auto_export_frequency_value(frequency.toInt().toString()),
                            values: automaticExportFrequenciesValues,
                            initialValue: autoExportFrequency.toDouble(),
                            onSubmitted: submittedAutoExportFrequency,
                          ),
                          SettingActionTile(
                            enabled: enableAutoExport,
                            icon: SettingTileIcon(Icons.folder),
                            title: Text(context.l.settings_auto_export_directory),
                            value: SettingTileValue(autoExportDirectory, enabled: enableAutoExport),
                            description: Text(context.l.settings_auto_export_directory_description),
                            trailing: IconButton(
                              icon: const Icon(Symbols.reset_settings),
                              tooltip: context.l.tooltip_reset,
                              onPressed: enableAutoExport ? resetAutoExportDirectory : null,
                            ),
                            onTap: setAutoExportDirectory,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
