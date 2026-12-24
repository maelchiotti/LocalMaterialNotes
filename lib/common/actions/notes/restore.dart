import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/note/note.dart';
import '../../../models/note/note_status.dart';
import '../../../providers/notes/notes_provider.dart';
import '../../../providers/notifiers/notifiers.dart';
import '../../constants/constants.dart';
import '../../dialogs/confirmation_dialog.dart';
import '../../extensions/build_context_extension.dart';
import '../../ui/snack_bar_utils.dart';
import 'delete.dart';
import 'select.dart';

/// Restores the [note].
///
/// If [cancel] is `false`, the restoration is itself the cancellation of a deletion: no confirmation is asked,
/// and it cannot be cancelled.
///
/// Returns `true` if the [note] was restored, `false` otherwise.
Future<bool> restoreNote(
  BuildContext context,
  WidgetRef ref, {
  required Note note,
  bool pop = false,
  bool cancel = true,
}) async {
  if (cancel &&
      !await askForConfirmation(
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

  final succeeded = await ref.read(notesProvider(status: NoteStatus.deleted).notifier).setDeleted([note], false);

  if (!succeeded) {
    SnackBarUtils().showChangeNotSaved();
  }

  if (succeeded && cancel && context.mounted) {
    SnackBarUtils().show(
      context,
      text: context.l.snack_bar_restored(1),
      onCancel: (globalRef) async =>
          await deleteNote(rootNavigatorKey.currentContext!, globalRef, note: note, cancel: false),
    );
  }

  return succeeded;
}

/// Restores the [notes].
///
/// If [cancel] is `false`, the restoration is itself the cancellation of a deletion: no confirmation is asked,
/// and it cannot be cancelled.
///
/// Returns `true` if the [notes] were restored, `false` otherwise.
Future<bool> restoreNotes(BuildContext context, WidgetRef ref, {required List<Note> notes, bool cancel = true}) async {
  // The selection can be empty, as unselecting all the notes doesn't exit the selection mode
  if (notes.isEmpty) {
    return false;
  }

  if (cancel &&
      !await askForConfirmation(
        context,
        context.l.dialog_restore,
        context.l.dialog_restore_body(notes.length),
        context.l.dialog_restore,
      )) {
    return false;
  }

  final succeeded = await ref.read(notesProvider(status: NoteStatus.deleted).notifier).setDeleted(notes, false);

  // The cancellation of an action does not concern the notes that are currently selected
  if (cancel && context.mounted) {
    exitNotesSelectionMode(context, ref, notesStatus: NoteStatus.deleted);
  }

  if (!succeeded) {
    SnackBarUtils().showChangeNotSaved();
  }

  if (succeeded && cancel && context.mounted) {
    SnackBarUtils().show(
      context,
      text: context.l.snack_bar_restored(notes.length),
      onCancel: (globalRef) async =>
          await deleteNotes(rootNavigatorKey.currentContext!, globalRef, notes: notes, cancel: false),
    );
  }

  return succeeded;
}
