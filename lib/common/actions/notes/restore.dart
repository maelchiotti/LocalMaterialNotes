import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/note/note.dart';
import '../../../models/note/note_status.dart';
import '../../../providers/notes/notes_provider.dart';
import '../../../providers/notifiers/notifiers.dart';
import '../../constants/constants.dart';
import '../../dialogs/confirmation_dialog.dart';
import '../../extensions/build_context_extension.dart';
import '../../ui/snack_bar_utils.dart';
import 'select.dart';
import 'undo.dart';

/// Restores the [note].
///
/// Returns `true` if the [note] was restored, `false` otherwise.
Future<bool> restoreNote(BuildContext context, WidgetRef ref, {required Note note, bool pop = false}) async {
  if (!await askForConfirmation(
    context,
    context.l.dialog_restore,
    context.l.dialog_restore_body(1),
    context.l.dialog_restore,
  )) {
    return false;
  }

  if (context.mounted && pop) {
    // Use the root navigator key to avoid popping to the lock screen
    Navigator.pop(rootNavigatorKey.currentContext!);
  }

  currentNoteNotifier.value = null;

  final restoreStates = {note: note.captureState()};

  final succeeded = await ref.read(notesProvider(status: NoteStatus.deleted).notifier).setDeleted([note], false);

  if (!succeeded) {
    SnackBarUtils().showChangeNotSaved();
  }

  if (succeeded && context.mounted) {
    SnackBarUtils().show(
      context,
      text: context.l.snack_bar_restored(1),
      onCancel: (globalRef) => undoNotesAction(globalRef, restoreStates),
    );
  }

  return succeeded;
}

/// Restores the [notes].
///
/// Returns `true` if the [notes] were restored, `false` otherwise.
Future<bool> restoreNotes(BuildContext context, WidgetRef ref, {required List<Note> notes}) async {
  // The selection can be empty, as unselecting all the notes doesn't exit the selection mode
  if (notes.isEmpty) {
    return false;
  }

  if (!await askForConfirmation(
    context,
    context.l.dialog_restore,
    context.l.dialog_restore_body(notes.length),
    context.l.dialog_restore,
  )) {
    return false;
  }

  final restoreStates = {for (final note in notes) note: note.captureState()};

  final succeeded = await ref.read(notesProvider(status: NoteStatus.deleted).notifier).setDeleted(notes, false);

  if (context.mounted) {
    exitNotesSelectionMode(context, ref, notesStatus: NoteStatus.deleted);
  }

  if (!succeeded) {
    SnackBarUtils().showChangeNotSaved();
  }

  if (succeeded && context.mounted) {
    SnackBarUtils().show(
      context,
      text: context.l.snack_bar_restored(notes.length),
      onCancel: (globalRef) => undoNotesAction(globalRef, restoreStates),
    );
  }

  return succeeded;
}
