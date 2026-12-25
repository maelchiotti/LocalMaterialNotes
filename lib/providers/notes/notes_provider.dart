import 'dart:async';

import 'package:collection/collection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../common/constants/constants.dart';
import '../../common/extensions/list_extension.dart';
import '../../models/label/label.dart';
import '../../models/note/note.dart';
import '../../models/note/note_status.dart';
import '../../services/notes/notes_service.dart';
import '../notifiers/notifiers.dart';

part 'notes_provider.g.dart';

/// Provider for the notes.
@Riverpod(keepAlive: true)
class Notes extends _$Notes {
  final _notesService = NotesService();

  @override
  FutureOr<List<Note>> build({required NoteStatus status, Label? label}) => get();

  /// Returns the list of notes depending on the provider's [status] and [label].
  Future<List<Note>> get() async {
    List<Note> notes = [];

    try {
      switch (status) {
        case NoteStatus.available:
          notes = label != null
              ? await _notesService.getAllAvailableFilteredByLabel(label: label!)
              : await _notesService.getAllAvailable();
        case NoteStatus.archived:
          notes = await _notesService.getAllArchived();
        case NoteStatus.deleted:
          notes = await _notesService.getAllDeleted();
      }
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);
    }

    // Keep the selection, which is not stored in the database, as the list can be reloaded while it is in progress
    final selectedNotes = {...?state.value?.where((note) => note.selected)};
    for (final note in notes) {
      note.selected = selectedNotes.contains(note);
    }

    final sortedNotes = notes.sorted();

    state = AsyncData(sortedNotes);

    return sortedNotes;
  }

  /// Saves the [editedNote] to the database.
  Future<bool> edit(Note editedNote) async {
    _checkStatus([NoteStatus.available, NoteStatus.archived]);

    editedNote.editedTime = DateTime.now();

    try {
      await _notesService.put(editedNote);
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);

      return false;
    }

    final notes = (state.value ?? []);
    // The status of the note can change while it is being saved,
    // and the label of this provider can be removed from the note while it is open
    if (_shouldShow(editedNote)) {
      notes.addOrUpdate(editedNote);
    } else {
      notes.remove(editedNote);
    }

    state = AsyncData(notes.sorted());
    _updateUnlabeledProvider();
    _updateLabeledProviders(editedNote.labels);

    return true;
  }

  /// Saves the [note] with the new [selectedLabels] to the database.
  Future<bool> editLabels(Note note, Iterable<Label> selectedLabels) async {
    _checkStatus([NoteStatus.available, NoteStatus.archived]);

    final removedLabels = note.labels.toList().where((label) => !selectedLabels.contains(label));

    try {
      await _notesService.putLabels(note, selectedLabels);
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);

      return false;
    }

    final notes = (state.value ?? []);

    // If this provider is labeled, then add the note to the state or remove it depending on its new labels
    if (label != null) {
      if (_shouldShow(note)) {
        notes.addOrUpdate(note);
      } else {
        notes.remove(note);
      }
    }

    // If the note is empty and has no labels, then remove it from the state
    if (note.isEmpty && selectedLabels.isEmpty) {
      notes.remove(note);
    }

    state = AsyncData(notes.sorted());
    _updateUnlabeledProvider();
    _updateLabeledProviders([...removedLabels, ...selectedLabels]);

    return true;
  }

  /// Saves the [notes] with the added [selectedLabels] to the database.
  Future<bool> addLabels(List<Note> notesWhereToAdd, Iterable<Label> selectedLabels) async {
    _checkStatus([NoteStatus.available, NoteStatus.archived]);

    try {
      await _notesService.addLabels(notesWhereToAdd, selectedLabels);
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);

      return false;
    }

    final notes = (state.value ?? [])
      ..removeWhere((note) => notesWhereToAdd.contains(note))
      ..addAll(notesWhereToAdd);

    state = AsyncData(notes.sorted());
    _updateUnlabeledProvider();
    // Also update the lists of the other labels of the notes, which show their labels and depend on the locked ones
    _updateLabeledProviders(notesWhereToAdd.expand((note) => note.labels));

    return true;
  }

  /// Toggles whether the [notesToToggle] are pinned.
  Future<bool> togglePin(List<Note> notesToToggle) async {
    _checkStatus([NoteStatus.available, NoteStatus.archived]);

    final saved = await _change(notesToToggle, (note) {
      note.pinned = !note.pinned;
    });
    if (!saved) {
      return false;
    }

    final notes = (state.value ?? [])
      ..removeWhere((note) => notesToToggle.contains(note))
      ..addAll(notesToToggle.where(_shouldShow));

    state = AsyncData(notes.sorted());
    _updateUnlabeledProvider();
    _updateLabeledProviders(notesToToggle.expand((note) => note.labels));

    return true;
  }

  /// Toggles whether the [notesToToggle] are locked.
  Future<bool> toggleLock(List<Note> notesToToggle) async {
    _checkStatus([NoteStatus.available, NoteStatus.archived, NoteStatus.deleted]);

    // Ignore empty notes (in a copy, to leave the list of the caller unchanged)
    notesToToggle = notesToToggle.where((note) => !note.isEmpty).toList();

    final saved = await _change(notesToToggle, (note) {
      note.locked = !note.locked;
    });
    if (!saved) {
      return false;
    }

    final notes = (state.value ?? [])
      ..removeWhere((note) => notesToToggle.contains(note))
      ..addAll(notesToToggle.where(_shouldShow));

    state = AsyncData(notes.sorted());
    _updateUnlabeledProvider();
    _updateLabeledProviders(notesToToggle.expand((note) => note.labels));

    return true;
  }

  /// Sets whether the [notesToSet] are archived to [archived] in the database.
  ///
  /// If they are deleted, they are also restored from the bin.
  Future<bool> setArchived(List<Note> notesToSet, bool archived) async {
    _checkStatus([NoteStatus.available, NoteStatus.archived, NoteStatus.deleted]);

    // Ignore empty notes (in a copy, to leave the list of the caller unchanged)
    notesToSet = notesToSet.where((note) => !note.isEmpty).toList();

    final saved = await _change(notesToSet, (note) {
      note.pinned = false;
      note.deleted = false;
      note.deletedTime = null;
      note.archived = archived;
      note.archivedTime = archived ? DateTime.timestamp() : null;
    });
    if (!saved) {
      return false;
    }

    // The notes were entirely written, including the changes that an editor could not save
    unsavedNotes.removeAll(notesToSet);

    await _updateAllProviders(notesToSet);

    return true;
  }

  /// Sets whether the [notesToSet] are deleted to [deleted] in the database.
  Future<bool> setDeleted(List<Note> notesToSet, bool deleted) async {
    _checkStatus([NoteStatus.available, NoteStatus.archived, NoteStatus.deleted]);

    final saved = await _change(notesToSet, (note) {
      note.pinned = false;
      note.archived = false;
      note.archivedTime = null;
      note.deleted = deleted;
      note.deletedTime = deleted ? DateTime.timestamp() : null;
    });
    if (!saved) {
      return false;
    }

    // The notes were entirely written, including the changes that an editor could not save
    unsavedNotes.removeAll(notesToSet);

    await _updateAllProviders(notesToSet);

    return true;
  }

  /// Gives their previous state back to the notes of [restoreStates] with the functions of [Note.captureState].
  ///
  /// Only the state is restored: the changes made to the content of the notes in the meantime are kept, including those
  /// of the [openNote], and the notes that were permanently deleted are ignored.
  Future<bool> restoreStates(Map<Note, void Function(Note note)> restoreStates, {Note? openNote}) async {
    final revertOpenNote = openNote?.captureState();

    final List<Note> restoredNotes;
    try {
      restoredNotes = await _notesService.updateCurrent(restoreStates.keys, (note) {
        // No action that can be undone changes the lock, so keep it if it was toggled in the meantime
        final locked = note.locked;
        restoreStates[note]!(note);
        note.locked = locked;
      }, openNote: openNote);
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);

      if (openNote != null) {
        revertOpenNote?.call(openNote);
      }

      return false;
    }

    await _updateAllProviders(restoredNotes);

    return true;
  }

  /// Removes the [notesToPermanentlyDelete] from the database.
  Future<bool> permanentlyDelete(List<Note> notesToPermanentlyDelete) async {
    _checkStatus([NoteStatus.deleted]);

    try {
      await _notesService.deleteAll(notesToPermanentlyDelete);
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);

      return false;
    }

    state = AsyncData((state.value ?? [])..removeWhere((note) => notesToPermanentlyDelete.contains(note)));

    return true;
  }

  /// Removes all the deleted notes from the database.
  Future<bool> emptyBin() async {
    _checkStatus([NoteStatus.deleted]);

    try {
      await _notesService.emptyBin();
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);

      return false;
    }

    state = const AsyncData([]);

    return true;
  }

  /// Returns the notes of this provider that are empty.
  ///
  /// They can be outdated copies of notes edited through another provider, that now have some content.
  List<Note> getEmpty() => state.value?.where((note) => note.isEmpty).toList() ?? [];

  /// Removes the [emptyNotes], except the ones that have some content in the database or some unsaved changes.
  Future<void> removeEmpty(List<Note> emptyNotes) async {
    emptyNotes = emptyNotes.where((note) => !unsavedNotes.contains(note)).toList();

    if (emptyNotes.isEmpty) {
      return;
    }

    // Read the labels before deleting the notes, as they are loaded lazily from the database
    final labels = emptyNotes.expand((note) => note.labels).toList();

    final List<Note> deletedNotes;
    try {
      deletedNotes = await _notesService.deleteAllEmpty(emptyNotes);
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);

      return;
    }

    var notes = state.value ?? [];
    notes = notes..removeWhere((note) => deletedNotes.contains(note));

    state = AsyncData([...notes]);
    _updateUnlabeledProvider();
    _updateLabeledProviders(labels);
  }

  /// Toggles whether the [noteToToggle] is selected.
  void toggleSelect(Note noteToToggle) {
    state = AsyncData([
      for (final Note note in state.value ?? [])
        note == noteToToggle ? (noteToToggle..selected = !noteToToggle.selected) : note,
    ]);
  }

  /// Sets whether all the notes are selected to [selected].
  void setSelectAll(bool selected) {
    state = AsyncData([
      ...?state.value?..forEach((note) {
        note.selected = selected;
      }),
    ]);
  }

  /// Applies the [change] to each of the [notes] and saves them to the database.
  ///
  /// If they cannot be saved, reverts the [change].
  ///
  /// Returns `true` if the [notes] were saved, `false` otherwise.
  Future<bool> _change(List<Note> notes, void Function(Note note) change) async {
    final revertChanges = <void Function()>[];

    try {
      await _notesService.update(notes, (note) {
        final restoreState = note.captureState();
        revertChanges.add(() => restoreState(note));

        change(note);
      });
    } catch (exception, stackTrace) {
      logger.e(exception.toString(), exception, stackTrace);

      for (final revertChange in revertChanges) {
        revertChange();
      }

      // The list can have been refreshed with the change while it was being saved
      final currentNotes = state.value;
      if (currentNotes != null) {
        final missingNotes = notes.where((note) => _shouldShow(note) && !currentNotes.contains(note));
        state = AsyncData([...currentNotes, ...missingNotes].sorted());
      }

      return false;
    }

    return true;
  }

  /// Returns whether the [note] belongs to the list of this provider, depending on its [status] and [label].
  ///
  /// The labels are compared by name, as `IsarLinks.contains` compares the IDs, which change if a label is recreated.
  bool _shouldShow(Note note) {
    return note.status == status && (label == null || note.labels.any((noteLabel) => noteLabel == label));
  }

  /// Checks that the current [status] is one of [statuses].
  void _checkStatus(List<NoteStatus> statuses) {
    assert(
      statuses.contains(status),
      'This method of the notes provider cannot be called when its status is not editable: $status',
    );
  }

  /// Updates this provider and all the others that can show the [notes], after their status changed.
  Future<void> _updateAllProviders(List<Note> notes) async {
    state = AsyncData(await get());

    _updateUnlabeledProvider();
    _updateStatusProvider(NoteStatus.available);
    _updateStatusProvider(NoteStatus.archived);
    _updateStatusProvider(NoteStatus.deleted);
    _updateLabeledProviders(notes.expand((note) => note.labels));
  }

  /// Updates the unlabeled notes provider if this provider is a provider filtered by a label.
  void _updateUnlabeledProvider() {
    if (label != null) {
      ref.read(notesProvider(status: status).notifier).get();
    }
  }

  /// Updates the notes providers filtered by one of the [labels], except this one.
  ///
  /// Each provider holds its own instances of the notes, so a change made through this one is not visible in the others.
  /// Only the available notes can be filtered by a label. The providers that were never used are skipped, as they will
  /// read the notes from the database when they are created.
  void _updateLabeledProviders(Iterable<Label> labels) {
    for (final label in labels.toSet()) {
      if (status == NoteStatus.available && label == this.label) {
        continue;
      }

      final labeledProvider = notesProvider(status: NoteStatus.available, label: label);
      if (ref.read(labeledProvider.exists)) {
        unawaited(ref.read(labeledProvider.notifier).get());
      }
    }
  }

  /// Updates the notes provider with the [status].
  void _updateStatusProvider(NoteStatus status) {
    if (this.status == status) {
      return;
    }

    ref.read(notesProvider(status: status).notifier).get();
  }
}
