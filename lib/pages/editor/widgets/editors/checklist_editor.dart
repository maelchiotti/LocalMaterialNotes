// ignore: deprecated_member_use
import 'package:flutter/material.dart' as framework;
import 'package:flutter_checklist/checklist.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../models/note/note.dart';

/// Checklist editor.
class ChecklistEditor extends ConsumerStatefulWidget {
  /// Editor allowing to edit the checklist content of a [ChecklistNote].
  const ChecklistEditor({
    super.key,
    required this.note,
    required this.isNewNote,
    required this.readOnly,
    required this.onChanged,
  });

  /// The note to display.
  final ChecklistNote note;

  /// Whether the note was just created.
  final bool isNewNote;

  /// Whether the text fields are read only.
  ///
  /// The items can still be toggled and reordered, unless the [note] is deleted.
  final bool readOnly;

  /// Called when the note has changed.
  final ValueChanged<Note> onChanged;

  @override
  ConsumerState<ChecklistEditor> createState() => _ChecklistEditorState();
}

class _ChecklistEditorState extends ConsumerState<ChecklistEditor> {
  void onChanged(List<ChecklistLine> checklistLines) {
    final checkboxes = checklistLines.map((checklistLine) => checklistLine.toggled).toList();
    final texts = checklistLines.map((checklistLine) => checklistLine.text).toList();
    final note = widget.note
      ..checkboxes = checkboxes
      ..texts = texts;

    widget.onChanged(note);
  }

  @override
  Widget build(BuildContext context) {
    // Toggling and reordering the items is not editing their texts: allow it in the reading mode, but never in the bin
    final canToggleAndReorder = !widget.note.deleted;

    return Column(
      children: [
        Expanded(
          // The checklist still uses the Material library of the framework, which needs an ancestor of its own
          child: framework.Material(
            type: framework.MaterialType.transparency,
            child: Checklist(
              lines: widget.note.checklistLines,
              enabled: !widget.readOnly,
              toggleable: canToggleAndReorder,
              reorderable: canToggleAndReorder,
              autofocusFirstLine: widget.isNewNote,
              textInputAction: TextInputAction.newline,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (checklistLines) => onChanged(checklistLines),
            ),
          ),
        ),
      ],
    );
  }
}
