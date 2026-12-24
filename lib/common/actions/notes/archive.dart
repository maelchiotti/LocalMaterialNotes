import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/note/note.dart';
import '../../../providers/notes/notes_provider.dart';
import '../../../providers/notifiers/notifiers.dart';
import '../../constants/constants.dart';
import '../../dialogs/confirmation_dialog.dart';
import '../../extensions/build_context_extension.dart';
import '../../ui/snack_bar_utils.dart';
import 'select.dart';
import 'unarchive.dart';

/// Archives the [note].
///
/// When undoing an action on an archived note, [archivedTimes] holds its previous archiving time to restore.
///
/// If [cancel] is `false`, the archiving is itself the cancellation of an unarchiving: no confirmation is asked,
/// and it cannot be cancelled.
///
/// Returns `true` if the [note] was archived, `false` otherwise.
Future<bool> archiveNote(
  BuildContext context,
  WidgetRef ref, {
  required Note note,
  bool pop = false,
  bool cancel = true,
  Map<Note, DateTime?>? archivedTimes,
}) async {
  if (cancel &&
      !await askForConfirmation(
        context,
        context.l.dialog_archive,
        context.l.dialog_archive_body(1),
        context.l.dialog_archive,
      )) {
    return false;
  }

  if (context.mounted && pop) {
    // Use the root navigator key to avoid popping to the lock screen
    Navigator.pop(rootNavigatorKey.currentContext!);
  }

  currentNoteNotifier.value = null;

  final succeeded = await ref
      .read(notesProvider(status: note.status, label: currentLabelFilter).notifier)
      .setArchived([note], true, archivedTimes: archivedTimes);

  if (!succeeded) {
    SnackBarUtils().showChangeNotSaved();
  }

  if (succeeded && cancel && context.mounted) {
    SnackBarUtils().show(
      context,
      text: context.l.snack_bar_archived(1),
      onCancel: (globalRef) async =>
          await unarchiveNote(rootNavigatorKey.currentContext!, globalRef, note: note, cancel: false),
    );
  }

  return succeeded;
}

/// Archives the [notes].
///
/// When undoing an action on archived notes, [archivedTimes] holds their previous archiving times to restore.
///
/// If [cancel] is `false`, the archiving is itself the cancellation of an unarchiving: no confirmation is asked,
/// and it cannot be cancelled.
///
/// Returns `true` if the [notes] were archived, `false` otherwise.
Future<bool> archiveNotes(
  BuildContext context,
  WidgetRef ref, {
  required List<Note> notes,
  bool cancel = true,
  Map<Note, DateTime?>? archivedTimes,
}) async {
  // The selection can be empty, as unselecting all the notes doesn't exit the selection mode
  if (notes.isEmpty) {
    return false;
  }

  if (cancel &&
      !await askForConfirmation(
        context,
        context.l.dialog_archive,
        context.l.dialog_archive_body(notes.length),
        context.l.dialog_archive,
      )) {
    return false;
  }

  // Archiving the notes changes their status
  final notesStatus = notes.first.status;

  final succeeded = await ref
      .read(notesProvider(status: notesStatus, label: currentLabelFilter).notifier)
      .setArchived(notes, true, archivedTimes: archivedTimes);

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
      text: context.l.snack_bar_archived(notes.length),
      onCancel: (globalRef) async =>
          await unarchiveNotes(rootNavigatorKey.currentContext!, globalRef, notes: notes, cancel: false),
    );
  }

  return succeeded;
}
