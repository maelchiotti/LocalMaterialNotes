import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../models/note/note.dart';
import '../../../models/note/note_format.dart';
import '../../extensions/build_context_extension.dart';
import '../../ui/snack_bar_utils.dart';
import '../../widgets/notes/note_format_sheet.dart';
import '../authentication.dart';

/// Shares the [note] (title and content).
///
/// Asks for authentication if the [note] requires it, unless the user [alreadyAuthenticated] (in the editor).
///
/// If [selectFormat] is `true`, asks the user for the format, as text or as a file, otherwise shares it as plain text.
Future<void> shareNote(
  BuildContext context, {
  required Note note,
  bool alreadyAuthenticated = false,
  bool selectFormat = false,
}) async {
  await _share(
    context,
    [note],
    subject: note.title,
    alreadyAuthenticated: alreadyAuthenticated,
    selectFormat: selectFormat,
  );
}

/// Shares the [notes] (titles and contents).
///
/// As text, the notes are separated by dashes. As files, each note is shared in its own file.
///
/// Asks for authentication if any of the [notes] requires it.
///
/// If [selectFormat] is `true`, asks the user for the format, as text or as files, otherwise shares them as plain text.
Future<void> shareNotes(BuildContext context, {required List<Note> notes, bool selectFormat = false}) async {
  // The selection can be empty, as unselecting all the notes doesn't exit the selection mode
  if (notes.isEmpty) {
    return;
  }

  await _share(
    context,
    notes,
    subject: context.l.action_share_subject(notes.length),
    alreadyAuthenticated: false,
    selectFormat: selectFormat,
  );
}

/// Shares the [notes] with the [subject], after the choice of the format then the authentication if needed.
Future<void> _share(
  BuildContext context,
  List<Note> notes, {
  required String subject,
  required bool alreadyAuthenticated,
  required bool selectFormat,
}) async {
  final choice = await _choice(context, selectFormat);

  // The context is unmounted if the editor was locked while the user was choosing the format
  if (choice == null || !context.mounted) {
    return;
  }

  if (!alreadyAuthenticated && !await authenticateIfRequired(context, notes)) {
    return;
  }

  if (!context.mounted) {
    return;
  }

  if (choice.asFile) {
    await _shareFiles(notes, choice.format, subject: subject);

    return;
  }

  final text = choice.format.formatAll(notes);

  // The share plugin throws if the text is empty
  if (text.isEmpty) {
    SnackBarUtils().show(context, text: context.l.snack_bar_share_empty);

    return;
  }

  await SharePlus.instance.share(ShareParams(text: text, subject: subject));
}

/// Returns how to share the notes: the choice of the user if [selectFormat], as plain text otherwise.
Future<NoteFormatChoice?> _choice(BuildContext context, bool selectFormat) async {
  if (!selectFormat) {
    return (format: NoteFormat.text, asFile: false);
  }

  return await selectNoteFormat(context, title: context.l.note_format_share_as, withFiles: true);
}

/// Shares the [notes] as files in the [format], one file per note, with the [subject].
///
/// The files are created by the share plugin in the temporary directory of the app, never in the shared storage.
Future<void> _shareFiles(List<Note> notes, NoteFormat format, {required String subject}) async {
  final mimeType = format.mimeType;

  final names = format.fileNames(notes);

  final files = [
    for (final (index, note) in notes.indexed)
      XFile.fromData(utf8.encode(format.format(note)), mimeType: mimeType.value, name: names[index]),
  ];

  await SharePlus.instance.share(ShareParams(files: files, fileNameOverrides: names, subject: subject));
}
