import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/note/note.dart';
import '../../../providers/notes/notes_provider.dart';
import '../../../providers/notifiers/notifiers.dart';
import '../../ui/snack_bar_utils.dart';

/// Undoes an action on notes by applying their [restoreStates], captured with [Note.captureState] before the action.
///
/// Returns `true` if the action was undone, `false` otherwise.
Future<bool> undoNotesAction(WidgetRef ref, Map<Note, void Function(Note note)> restoreStates) async {
  // If one of the notes is open, its editor stays open: the undo must also change the instance that the editor saves
  // (it is not always the current note, as several editors can be open)
  final openNote = openNotes.lastWhereOrNull(restoreStates.containsKey);
  if (openNote != null) {
    // Make the editor save its pending changes now, as the undo can move the note to the bin, where it cannot be edited.
    // The current note is set back before the next frame, so the editor is not rebuilt without it.
    final currentNote = currentNoteNotifier.value;
    currentNoteNotifier.value = null;
    currentNoteNotifier.value = currentNote;
  }

  // The list that the notes are about to leave
  final provider = notesProvider(status: restoreStates.keys.first.status, label: currentLabelFilter);
  bool hasSelection() => ref.read(provider).value?.any((note) => note.selected) ?? false;

  final hadSelection = hasSelection();
  final succeeded = await ref.read(provider.notifier).restoreStates(restoreStates, openNote: openNote);

  if (!succeeded) {
    SnackBarUtils().showChangeNotSaved();
  }

  // Update the editor, which depends on the status of the note
  if (openNote != null) {
    currentNoteNotifier.notify();
  }

  // Only exit the selection mode if all the selected notes left the list
  if (hadSelection && !hasSelection()) {
    isNotesSelectionModeNotifier.value = false;
    canPopNotifier.update();
  }

  return succeeded;
}
