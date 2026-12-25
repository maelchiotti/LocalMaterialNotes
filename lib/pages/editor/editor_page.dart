import 'dart:async';

import 'package:fleather/fleather.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../common/actions/notes/edit.dart';
import '../../common/constants/constants.dart';
import '../../common/extensions/build_context_extension.dart';
import '../../common/navigation/app_bars/notes/editor_app_bar.dart';
import '../../common/navigation/top_navigation.dart';
import '../../common/preferences/preference_key.dart';
import '../../common/ui/snack_bar_utils.dart';
import '../../common/widgets/placeholders/loading_placeholder.dart';
import '../../models/note/note.dart';
import '../../models/note/note_status.dart';
import '../../providers/notes/notes_provider.dart';
import '../../providers/notifiers/notifiers.dart';
import '../lock/lock_page.dart';
import 'widgets/editor_labels_list.dart';
import 'widgets/editors/checklist_editor.dart';
import 'widgets/editors/markdown_editor.dart';
import 'widgets/editors/plain_text_editor.dart';
import 'widgets/editors/rich_text_editor.dart';
import 'widgets/editors/title_editor.dart';
import 'widgets/toolbar/toolbar.dart';

/// Editor page.
class EditorPage extends ConsumerStatefulWidget {
  /// Page allowing to edit the [note].
  const EditorPage({super.key, required this.note, required this.isNewNote});

  /// The note to edit.
  ///
  /// Several editors can be opened on top of each other, for example when sharing a text to the application. Each one
  /// must only use its own note, and not the current one, which is the note of the last opened editor.
  final Note note;

  /// Whether the note was just created.
  final bool isNewNote;

  @override
  ConsumerState<EditorPage> createState() => _EditorState();
}

class _EditorState extends ConsumerState<EditorPage> {
  Timer? saveDebounce;
  Note? pendingNote;

  /// The last save that was started, which can still be running.
  Future<void>? lastSave;

  /// The number of saves that were started, to only use the result of the last one when several are running.
  int savesCount = 0;

  /// Whether the last save failed, to only tell it once to the user while the failure lasts.
  bool saveFailed = false;

  /// Focus node of the content editor.
  ///
  /// Not shared between the editors, otherwise they would all be connected to the keyboard at the same time.
  final editorFocusNode = FocusNode(debugLabel: 'Editor focus node');

  FleatherController? _fleatherController;
  RichTextNote? _fleatherControllerNote;

  /// Saves the pending changes when the application goes to the background, where it can be killed.
  late final AppLifecycleListener appLifecycleListener;

  @override
  void initState() {
    super.initState();

    appLifecycleListener = AppLifecycleListener(onPause: () => unawaited(savePendingNote()));
    currentNoteNotifier.addListener(onCurrentNoteChanged);
    openNotes.add(widget.note);

    // If this is a new note, force the editor to be in edit mode on first build
    if (widget.isNewNote) {
      isEditModeNotifier.value = true;
    }
  }

  @override
  void dispose() {
    appLifecycleListener.dispose();
    currentNoteNotifier.removeListener(onCurrentNoteChanged);
    openNotes.remove(widget.note);

    unawaited(saveAndRemoveEmpty());

    _fleatherController?.dispose();
    editorFocusNode.dispose();

    super.dispose();
  }

  void requestEditorFocus() {
    editorFocusNode.requestFocus();
  }

  /// Saves the pending changes, then removes the empty notes that are not open in another editor.
  ///
  /// The empty notes are listed before the save, as a note created while it is in progress is empty but must be kept.
  /// They are only removed once the saves are finished: until then, a new note can still be empty in the database.
  ///
  /// Uses the global reference, as the one of this page cannot be used once it is disposed.
  Future<void> saveAndRemoveEmpty() async {
    final availableNotifier = globalRef.read(notesProvider(status: NoteStatus.available).notifier);
    final archivedNotifier = globalRef.read(notesProvider(status: NoteStatus.archived).notifier);
    final emptyAvailableNotes = availableNotifier.getEmpty();
    final emptyArchivedNotes = archivedNotifier.getEmpty();

    // The lists can miss the note of this editor, or hold an outdated copy of it that still has some content
    final note = pendingNote;
    if (note != null && note.isEmpty) {
      (note.archived ? emptyArchivedNotes : emptyAvailableNotes).add(note);
    }

    // A note open in another editor would lose its labels if it was deleted, then saved again by that editor.
    // It is removed when its last editor is closed, if it is still empty.
    emptyAvailableNotes.removeWhere(openNotes.contains);
    emptyArchivedNotes.removeWhere(openNotes.contains);

    // The timer cannot save the note anymore once this page is disposed
    saveDebounce?.cancel();

    // Tell the user again if the text cannot be saved, as this is the last attempt
    saveFailed = false;

    // If the save that is still running fails, the note is pending again
    await lastSave;
    await savePendingNote(globalRef);

    // Check again just before each removal, as one of the notes can have been reopened in the meantime
    await availableNotifier.removeEmpty(emptyAvailableNotes..removeWhere(openNotes.contains));
    await archivedNotifier.removeEmpty(emptyArchivedNotes..removeWhere(openNotes.contains));
  }

  /// If a save is waiting to happen, performs it immediately.
  ///
  /// A note that was moved to the bin after its save failed is ignored: it cannot be edited, and was saved by the move.
  Future<void> savePendingNote([WidgetRef? widgetRef]) async {
    final note = pendingNote;
    if (note == null || note.deleted) {
      return;
    }

    saveDebounce?.cancel();
    pendingNote = null;

    await (lastSave = save(note, widgetRef ?? ref));
  }

  /// Saves the pending changes when an action is about to move the note to another status and close the editor.
  ///
  /// The save must start before the status changes: a note that is already in the bin cannot be edited.
  void onCurrentNoteChanged() {
    if (currentNoteNotifier.value == null) {
      unawaited(savePendingNote());
    }
  }

  /// Marks the [note] as having changes to save, which also prevents it from being removed as an empty note.
  void setPendingNote(Note note) {
    pendingNote = note;
    unsavedNotes.add(note);
  }

  void scheduleSave(Note note) {
    setPendingNote(note);

    saveDebounce?.cancel();
    saveDebounce = Timer(const Duration(milliseconds: 1000), () => unawaited(savePendingNote()));
  }

  void saveImmediately(Note note) {
    setPendingNote(note);

    unawaited(savePendingNote());
  }

  /// Saves the [note]. If it fails, tells the user and keeps the [note] pending, so that a later save can write it.
  Future<void> save(Note note, WidgetRef widgetRef) async {
    final saveNumber = ++savesCount;
    final saved = await editNote(widgetRef, note);

    // Each save writes the whole note, so only the result of the last one matters
    if (saveNumber != savesCount) {
      return;
    }

    if (saved) {
      saveFailed = false;

      // The note can have been changed again during the save
      if (pendingNote == null) {
        unsavedNotes.remove(note);
      }

      return;
    }

    setPendingNote(note);

    if (!saveFailed) {
      saveFailed = true;
      SnackBarUtils().showChangeNotSaved();
    }
  }

  FleatherController getFleatherController(RichTextNote note) {
    // Do not reset the controller if the note hasn't changed (happens when the editing mode switches)
    if (_fleatherController != null && _fleatherControllerNote == note) {
      return _fleatherController!;
    }

    _fleatherController?.dispose();
    _fleatherController = FleatherController(
      document: note.document,
      autoFormats: AutoFormats(
        autoFormats: [
          const AutoFormatLinks(),
          const MarkdownInlineShortcuts(),
          const MarkdownLineShortcuts(),
          const AutoTextDirection(),
        ],
      ),
    );
    _fleatherControllerNote = note;

    return _fleatherController!;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: currentNoteNotifier,
      builder: (context, currentNote, child) {
        return ValueListenableBuilder(
          valueListenable: isEditModeNotifier,
          builder: (context, isEditorInEditMode, child) {
            // An action moved the note to another status and is closing this editor. If it is not being closed, then the
            // action was performed in another editor that was opened on top of this one.
            if (currentNote == null && !(ModalRoute.of(context)?.isActive ?? true)) {
              return const LoadingPlaceholder();
            }

            final note = widget.note;

            final showEditorModeButton = PreferenceKey.editorModeButton.preferenceOrDefault;
            final focusTitleOnNewNote = PreferenceKey.focusTitleOnNewNote.preferenceOrDefault;
            final enableLabels = PreferenceKey.enableLabels.preferenceOrDefault;
            final showLabelsListInEditorPage = PreferenceKey.showLabelsListInEditorPage.preferenceOrDefault;

            final readOnly = note.deleted || (showEditorModeButton && !isEditorInEditMode);
            final autofocus = widget.isNewNote && !focusTitleOnNewNote;
            final showLabelsList = enableLabels && showLabelsListInEditorPage && note.labelsVisibleSorted.isNotEmpty;

            Widget contentEditor;
            Widget? toolbar;
            switch (note) {
              case PlainTextNote note:
                contentEditor = PlainTextEditor(
                  note: note,
                  readOnly: readOnly,
                  focusNode: editorFocusNode,
                  autofocus: autofocus,
                  onChanged: scheduleSave,
                );
              case RichTextNote note:
                final fleatherController = getFleatherController(note);
                contentEditor = RichTextEditor(
                  note: note,
                  fleatherController: fleatherController,
                  readOnly: readOnly,
                  focusNode: editorFocusNode,
                  autofocus: autofocus,
                  onChanged: scheduleSave,
                );
                toolbar = Toolbar(fleatherController: fleatherController);
              case MarkdownNote note:
                contentEditor = MarkdownEditor(
                  note: note,
                  readOnly: readOnly,
                  focusNode: editorFocusNode,
                  autofocus: autofocus,
                  onChanged: scheduleSave,
                );
              case ChecklistNote note:
                contentEditor = ChecklistEditor(
                  note: note,
                  isNewNote: widget.isNewNote,
                  readOnly: readOnly,
                  onChanged: scheduleSave,
                );
            }

            final editor = Scaffold(
              appBar: TopNavigation(
                appbar: EditorAppBar(note: note, fleatherController: _fleatherController),
                notesStatus: NoteStatus.available,
              ),
              body: Column(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        TitleEditor(
                          note: note,
                          readOnly: readOnly,
                          isNewNote: widget.isNewNote,
                          onChanged: saveImmediately,
                          onSubmitted: requestEditorFocus,
                        ),
                        Gap(8.0),
                        Expanded(child: contentEditor),
                      ],
                    ),
                  ),
                  SafeArea(
                    child: Column(
                      children: [
                        if (showLabelsList) EditorLabelsList(note: note, readOnly: readOnly),
                        if (toolbar != null && isEditorInEditMode && !note.deleted) toolbar,
                      ],
                    ),
                  ),
                ],
              ),
            );

            // If the note should not be locked, directly return the editor
            if (!note.requiresAuthentication) {
              return editor;
            }

            return ValueListenableBuilder(
              valueListenable: lockNoteNotifier,
              builder: (context, locked, child) {
                if (!locked) {
                  return editor;
                }

                // The lock page immediately asks to authenticate: wait until this editor is not below another one
                if (!(ModalRoute.isCurrentOf(context) ?? true)) {
                  return const LoadingPlaceholder();
                }

                return LockPage(
                  back: false,
                  lockNotifier: lockNoteNotifier,
                  description: context.l.lock_page_description_note,
                  reason: context.l.lock_page_reason_note,
                );
              },
            );
          },
        );
      },
    );
  }
}
