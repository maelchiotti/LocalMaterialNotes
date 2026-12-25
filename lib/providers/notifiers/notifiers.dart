import 'package:material_ui/material_ui.dart';

import '../../common/preferences/preference_key.dart';
import '../../models/label/label.dart';
import '../../models/note/note.dart';
import 'backup_running_notifier.dart';
import 'confirm_exit_notifier.dart';
import 'current_note_notifier.dart';
import 'lock_notifier.dart';
import 'selection_mode_notifier.dart';

/// Notifier for whether the application is locked.
final lockAppNotifier = LockNotifier(PreferenceKey.lockApp.preferenceOrDefault);

/// Notifier for whether the current note is locked.
final lockNoteNotifier = LockNotifier(false);

/// The value of the current label filter on the notes.
Label? currentLabelFilter;

/// Notifier for whether the notes selection mode is active.
final isNotesSelectionModeNotifier = ValueNotifier(false);

/// Notifier for whether the labels selection mode is active.
final isLabelsSelectionModeNotifier = ValueNotifier(false);

/// Notifier for the currently displayed note.
final currentNoteNotifier = CurrentNoteNotifier();

/// The notes of all the editors that are open, from the bottom one to the top one.
///
/// Unlike [currentNoteNotifier], also contains the notes of the editors that are below another one.
final openNotes = <Note>[];

/// The notes whose last changes made in an editor are not in the database, as their save is waiting, running or failed.
///
/// They can be empty in the database even though they have some content.
final unsavedNotes = <Note>{};

/// Notifier for whether the undo action can be used on the currently displayed note.
final fleatherControllerCanUndoNotifier = ValueNotifier(false);

/// Notifier for whether the redo action can be used on the currently displayed note.
final fleatherControllerCanRedoNotifier = ValueNotifier(false);

/// Notifier for whether the editor is in edit mode.
final isEditModeNotifier = ValueNotifier(!PreferenceKey.openEditorReadingMode.preferenceOrDefault);

/// Notifier for whether an import or an export of the backups is running, whether it is manual or automatic.
final backupRunningNotifier = BackupRunningNotifier();

/// Notifier for whether the labels filters are shown.
final labelsFiltersNotifier = ValueNotifier(false);

/// Whether the user must confirm to exit the application.
///
/// Used if [PreferenceKey.confirmBeforeExiting] is set to `true`.
final mustConfirmToExitNotifier = ConfirmExitNotifier(false);

/// Whether the routes can be popped.
///
/// This is `false` in the following cases:
///   - during multi-selection
///   - when the navigation drawer is opened
///   - when the expandable FAB to add a note is opened
final canPopNotifier = CanPopNotifier(true);
