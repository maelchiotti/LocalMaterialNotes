import 'package:material_ui/material_ui.dart';

import '../../../models/note/note.dart';
import '../../../pages/editor/sheets/about_sheet.dart';
import '../../constants/constants.dart';

/// Show the about drawer for the [note].
Future<void> showAboutNote(Note note) async {
  await showModalBottomSheet<void>(
    context: rootNavigatorKey.currentContext!,
    clipBehavior: Clip.hardEdge,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => AboutSheet(note: note),
  );
}
