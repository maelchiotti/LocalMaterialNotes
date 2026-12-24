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
import 'restore.dart';
import 'select.dart';

/// Deletes the [note].
///
/// If [cancel] is `false`, the deletion is itself the cancellation of a restoration: no confirmation is asked,
/// and it cannot be cancelled.
///
/// Returns `true` if the [note] was deleted, `false` otherwise.
Future<bool> deleteNote(
  BuildContext context,
  WidgetRef ref, {
  required Note note,
  bool pop = false,
  bool cancel = true,
}) async {
  if (cancel &&
      !await askForConfirmation(
        context,
        context.l.dialog_delete,
        context.l.dialog_delete_body(1),
        context.l.dialog_delete,
      )) {
    return false;
  }

  if (context.mounted && pop) {
    // Use the root navigator key to avoid popping to the lock screen
    Navigator.pop(rootNavigatorKey.currentContext!);
  }

  currentNoteNotifier.value = null;

  final wasArchived = note.archived;
  final archivedTimes = {note: note.archivedTime};

  final succeeded = await ref.read(notesProvider(status: note.status, label: currentLabelFilter).notifier).setDeleted([
    note,
  ], true);

  if (!succeeded) {
    SnackBarUtils().showChangeNotSaved();
  }

  if (succeeded && cancel && context.mounted) {
    SnackBarUtils().show(
      context,
      text: context.l.snack_bar_deleted(1),
      onCancel: (globalRef) async => wasArchived
          ? await _restoreArchivedNotes(globalRef, [note], archivedTimes)
          : await restoreNote(rootNavigatorKey.currentContext!, globalRef, note: note, cancel: false),
    );
  }

  return succeeded;
}

/// Deletes the [notes].
///
/// If [cancel] is `false`, the deletion is itself the cancellation of a restoration: no confirmation is asked,
/// and it cannot be cancelled.
///
/// Returns `true` if the [notes] were deleted, `false` otherwise.
Future<bool> deleteNotes(BuildContext context, WidgetRef ref, {required List<Note> notes, bool cancel = true}) async {
  // The selection can be empty, as unselecting all the notes doesn't exit the selection mode
  if (notes.isEmpty) {
    return false;
  }

  if (cancel &&
      !await askForConfirmation(
        context,
        context.l.dialog_delete,
        context.l.dialog_delete_body(notes.length),
        context.l.dialog_delete,
      )) {
    return false;
  }

  // Deleting the notes changes their status and clears their archiving time
  final notesStatus = notes.first.status;
  final archivedTimes = {for (final note in notes) note: note.archivedTime};

  final succeeded = await ref
      .read(notesProvider(status: notesStatus, label: currentLabelFilter).notifier)
      .setDeleted(notes, true);

  // The cancellation of an action does not concern the notes that are currently selected
  if (cancel && context.mounted) {
    exitNotesSelectionMode(context, ref, notesStatus: notesStatus);
  }

  if (!succeeded) {
    SnackBarUtils().showChangeNotSaved();
  }

  if (succeeded && cancel && context.mounted) {
    SnackBarUtils().show(
      context,
      text: context.l.snack_bar_deleted(notes.length),
      onCancel: (globalRef) async => notesStatus == NoteStatus.archived
          ? await _restoreArchivedNotes(globalRef, notes, archivedTimes)
          : await restoreNotes(rootNavigatorKey.currentContext!, globalRef, notes: notes, cancel: false),
    );
  }

  return succeeded;
}

/// Moves the deleted [notes] back to the archives with their previous [archivedTimes], to cancel their deletion.
///
/// Doesn't ask for a confirmation.
Future<bool> _restoreArchivedNotes(WidgetRef ref, List<Note> notes, Map<Note, DateTime?> archivedTimes) async {
  final succeeded = await ref
      .read(notesProvider(status: NoteStatus.deleted).notifier)
      .setArchived(notes, true, archivedTimes: archivedTimes);

  if (!succeeded) {
    SnackBarUtils().showChangeNotSaved();
  }

  return succeeded;
}

/// Permanently deletes the [note].
///
/// Returns `true` if the [note] was permanently deleted, `false` otherwise.
Future<bool> permanentlyDeleteNote(BuildContext context, WidgetRef ref, {required Note note, bool pop = false}) async {
  if (!await askForConfirmation(
    context,
    context.l.dialog_permanently_delete,
    context.l.dialog_permanently_delete_body(1),
    context.l.dialog_permanently_delete,
    irreversible: true,
  )) {
    return false;
  }

  if (context.mounted && pop) {
    // Use the root navigator key to avoid popping to the lock screen
    Navigator.pop(rootNavigatorKey.currentContext!);
  }

  currentNoteNotifier.value = null;

  final succeeded = await ref.read(notesProvider(status: NoteStatus.deleted).notifier).permanentlyDelete([note]);

  if (!succeeded) {
    return false;
  }

  return true;
}

/// Permanently deletes the [notes].
///
/// Returns `true` if the [notes] were permanently deleted, `false` otherwise.
Future<bool> permanentlyDeleteNotes(BuildContext context, WidgetRef ref, {required List<Note> notes}) async {
  // The selection can be empty, as unselecting all the notes doesn't exit the selection mode
  if (notes.isEmpty) {
    return false;
  }

  if (!await askForConfirmation(
    context,
    context.l.dialog_permanently_delete,
    context.l.dialog_permanently_delete_body(notes.length),
    context.l.dialog_permanently_delete,
    irreversible: true,
  )) {
    return false;
  }

  final succeeded = await ref.read(notesProvider(status: NoteStatus.deleted).notifier).permanentlyDelete(notes);

  if (context.mounted) {
    exitNotesSelectionMode(context, ref, notesStatus: NoteStatus.deleted);
  }

  return succeeded;
}

/// Empties the bin by deleting every note inside.
Future<bool> emptyBin(BuildContext context, WidgetRef ref) async {
  if (!await askForConfirmation(
    context,
    context.l.dialog_empty_bin,
    context.l.dialog_empty_bin_body,
    context.l.dialog_empty_bin,
    irreversible: true,
  )) {
    return false;
  }

  // Emptying the bin removes the button that provides the context, so exit the selection mode before
  if (context.mounted) {
    exitNotesSelectionMode(context, ref, notesStatus: NoteStatus.deleted);
  }

  final succeeded = await ref.read(notesProvider(status: NoteStatus.deleted).notifier).emptyBin();

  return succeeded;
}
