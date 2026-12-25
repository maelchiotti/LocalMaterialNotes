import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/note/types/note_type.dart';
import '../constants/constants.dart';
import '../extensions/build_context_extension.dart';

/// Utilities for the snack bars.
class SnackBarUtils {
  /// Shows a snack bar telling whether the backup was [exported].
  void showExportResult(BuildContext context, {required bool exported}) {
    show(context, text: exported ? context.l.snack_bar_export_success : context.l.snack_bar_export_not_performed);
  }

  /// Shows a snack bar telling that a change of notes could not be saved.
  ///
  /// Uses the root context, as the widget that started the change can be unmounted while it is being saved.
  void showChangeNotSaved() {
    final context = rootNavigatorKey.currentContext;
    if (context != null && context.mounted) {
      show(context, text: context.l.snack_bar_change_not_saved);
    }
  }

  /// Shows a snack bar with the [text].
  ///
  /// if [error] is `true`, the [text] is prefixed with `Error:`.
  ///
  /// If [onCancel] is set, an action that calls it when tapped is shown.
  void show(
    BuildContext context, {
    required String text,
    bool error = false,
    void Function(WidgetRef globalRef)? onCancel,
  }) {
    if (error) {
      text = '${context.l.error_snack_bar} $text';
    }

    final availableNotesTypes = NoteType.available;
    final behavior = availableNotesTypes.length == 1 ? SnackBarBehavior.floating : SnackBarBehavior.fixed;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: behavior,
        content: Text(text),
        action: onCancel != null
            ? SnackBarAction(label: context.fl.cancelButtonLabel, onPressed: () => onCancel(globalRef))
            : null,
      ),
    );
  }
}
