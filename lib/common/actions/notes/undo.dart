import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/note/note.dart';
import '../../../providers/notes/notes_provider.dart';
import '../../../providers/notifiers/notifiers.dart';
import '../../ui/snack_bar_utils.dart';

/// Undoes an action on notes by applying their [restoreStates], captured with [Note.captureState] before the action.
///
/// Returns `true` if the action was undone, `false` otherwise.
Future<bool> undoNotesAction(WidgetRef ref, Map<Note, void Function()> restoreStates) async {
  // If one of the notes is open, stop editing it, as saving it again would cancel the undo
  if (restoreStates.containsKey(currentNoteNotifier.value)) {
    currentNoteNotifier.value = null;
  }

  // The list that the notes are about to leave
  final provider = notesProvider(status: restoreStates.keys.first.status, label: currentLabelFilter);
  bool hasSelection() => ref.read(provider).value?.any((note) => note.selected) ?? false;

  final hadSelection = hasSelection();
  final succeeded = await ref.read(provider.notifier).restoreStates(restoreStates);

  if (!succeeded) {
    SnackBarUtils().showChangeNotSaved();
  }

  // Only exit the selection mode if all the selected notes left the list
  if (hadSelection && !hasSelection()) {
    isNotesSelectionModeNotifier.value = false;
    canPopNotifier.update();
  }

  return succeeded;
}
