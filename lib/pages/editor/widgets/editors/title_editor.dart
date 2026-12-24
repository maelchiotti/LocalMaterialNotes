import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../common/constants/paddings.dart';
import '../../../../common/extensions/build_context_extension.dart';
import '../../../../common/preferences/preference_key.dart';
import '../../../../models/note/note.dart';
import '../../../../common/actions/notes/edit.dart';

/// Title editor.
class TitleEditor extends ConsumerStatefulWidget {
  /// Text field allowing to edit the title of the [note].
  const TitleEditor({
    super.key,
    required this.note,
    required this.readOnly,
    required this.isNewNote,
    required this.onSubmitted,
  });

  /// The note to display.
  final Note note;

  /// Whether the page is read only.
  final bool readOnly;

  /// Whether the note was just created.
  final bool isNewNote;

  /// Called when the title is submitted.
  final VoidCallback onSubmitted;

  @override
  ConsumerState<TitleEditor> createState() => _TitleEditorState();
}

class _TitleEditorState extends ConsumerState<TitleEditor> {
  /// Controller of the title of the note.
  late final TextEditingController titleController;

  @override
  void initState() {
    super.initState();

    titleController = TextEditingController(text: widget.note.title);
  }

  @override
  void dispose() {
    titleController.dispose();

    super.dispose();
  }

  /// Saves the [newTitle] of the note in the database.
  void onChanged(String newTitle) {
    final note = widget.note..title = newTitle;

    unawaited(editNote(ref, note));
  }

  @override
  Widget build(BuildContext context) {
    final focusTitleOnNewNote = PreferenceKey.focusTitleOnNewNote.preferenceOrDefault;
    final biggerTitles = PreferenceKey.biggerTitles.preferenceOrDefault;

    var titleStyle = biggerTitles ? Theme.of(context).textTheme.headlineSmall : Theme.of(context).textTheme.titleLarge;

    return Padding(
      padding: Paddings.pageHorizontal,
      child: TextField(
        readOnly: widget.readOnly,
        autofocus: widget.isNewNote && focusTitleOnNewNote,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.next,
        style: titleStyle,
        decoration: InputDecoration.collapsed(hintText: context.l.hint_title),
        controller: titleController,
        onChanged: onChanged,
        onSubmitted: (_) => widget.onSubmitted(),
      ),
    );
  }
}
