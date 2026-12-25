import 'package:material_ui/material_ui.dart';

import '../../models/note/note.dart';

/// Current note notifier.
class CurrentNoteNotifier extends ValueNotifier<Note?> {
  /// Custom notifier for the currently opened note.
  CurrentNoteNotifier() : super(null);

  /// The value of the current note.
  Note? _value;

  /// Returns the current note.
  @override
  Note? get value => _value;

  /// Sets the current note to [newNote].
  @override
  set value(Note? newNote) {
    _value = newNote;

    notifyListeners();
  }

  /// Notifies the listeners.
  void notify() {
    notifyListeners();
  }
}
