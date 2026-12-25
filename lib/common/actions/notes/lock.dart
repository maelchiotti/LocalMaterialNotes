import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/note/note.dart';
import '../../../models/note/note_status.dart';
import '../../../providers/notes/notes_provider.dart';
import '../../../providers/notifiers/notifiers.dart';
import '../../ui/snack_bar_utils.dart';
import '../authentication.dart';
import 'select.dart';

/// Toggles whether the [notes] are locked.
///
/// If [exitSelectionMode] is `true`, the [notes] are the selected ones: the selection mode is exited afterwards.
Future<bool> toggleLockNotes(
  BuildContext context,
  WidgetRef ref, {
  required List<Note> notes,
  bool exitSelectionMode = false,
}) async {
  // The selection can be empty, as unselecting all the notes doesn't exit the selection mode
  if (notes.isEmpty) {
    return false;
  }

  if (!await authenticateIfRequired(context, notes)) {
    return false;
  }

  final toggled = await ref
      .read(notesProvider(status: NoteStatus.available, label: currentLabelFilter).notifier)
      .toggleLock(notes);

  if (!toggled) {
    SnackBarUtils().showChangeNotSaved();
  }

  if (exitSelectionMode && context.mounted) {
    exitNotesSelectionMode(context, ref, notesStatus: NoteStatus.available);
  }

  return toggled;
}
