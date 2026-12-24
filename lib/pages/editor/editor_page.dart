import 'dart:async';

import 'package:fleather/fleather.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../common/actions/notes/edit.dart';
import '../../common/constants/constants.dart';
import '../../common/extensions/build_context_extension.dart';
import '../../common/navigation/app_bars/notes/editor_app_bar.dart';
import '../../common/navigation/top_navigation.dart';
import '../../common/preferences/preference_key.dart';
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
  /// Page allowing to edit a note.
  const EditorPage({super.key, required this.isNewNote});

  /// Whether the note was just created.
  final bool isNewNote;

  @override
  ConsumerState<EditorPage> createState() => _EditorState();
}

class _EditorState extends ConsumerState<EditorPage> {
  Timer? saveDebounce;
  Note? pendingNote;

  FleatherController? _fleatherController;
  RichTextNote? _fleatherControllerNote;

  /// Saves the pending changes when the application goes to the background, where it can be killed.
  late final AppLifecycleListener appLifecycleListener;

  @override
  void initState() {
    super.initState();

    appLifecycleListener = AppLifecycleListener(onPause: savePendingNote);
    currentNoteNotifier.addListener(onCurrentNoteChanged);

    // If this is a new note, force the editor to be in edit mode on first build
    if (widget.isNewNote) {
      isEditModeNotifier.value = true;
    }
  }

  @override
  void dispose() {
    appLifecycleListener.dispose();
    currentNoteNotifier.removeListener(onCurrentNoteChanged);

    unawaited(saveAndRemoveEmpty());

    fleatherControllerNotifier.value = null;
    _fleatherController?.dispose();

    super.dispose();
  }

  void requestEditorFocus() {
    editorFocusNode.requestFocus();
  }

  /// Saves the pending changes, then removes the empty notes.
  ///
  /// The save must be finished before looking for the empty notes: until then, a new note can still be empty in the
  /// database. Uses the global reference, as the one of this page cannot be used once it is disposed.
  Future<void> saveAndRemoveEmpty() async {
    await savePendingNote(globalRef);

    await globalRef.read(notesProvider(status: NoteStatus.available).notifier).removeEmpty();
    await globalRef.read(notesProvider(status: NoteStatus.archived).notifier).removeEmpty();
  }

  /// If a save is waiting to happen, performs it immediately.
  Future<void> savePendingNote([WidgetRef? widgetRef]) async {
    final note = pendingNote;
    if (note == null) {
      return;
    }

    saveDebounce?.cancel();
    await save(note, widgetRef);
  }

  /// Saves the pending changes when an action is about to move the note to another status and close the editor.
  ///
  /// The save must start before the status changes: a note that is already in the bin cannot be edited.
  void onCurrentNoteChanged() {
    if (currentNoteNotifier.value == null) {
      unawaited(savePendingNote());
    }
  }

  void scheduleSave(Note note) {
    pendingNote = note;

    saveDebounce?.cancel();
    saveDebounce = Timer(const Duration(milliseconds: 1000), () => save(note));
  }

  Future<void> save(Note note, [WidgetRef? widgetRef]) async {
    pendingNote = null;

    await editNote(widgetRef ?? ref, note);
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
            if (currentNote == null) {
              return const LoadingPlaceholder();
            }

            final showEditorModeButton = PreferenceKey.editorModeButton.preferenceOrDefault;
            final focusTitleOnNewNote = PreferenceKey.focusTitleOnNewNote.preferenceOrDefault;
            final enableLabels = PreferenceKey.enableLabels.preferenceOrDefault;
            final showLabelsListInEditorPage = PreferenceKey.showLabelsListInEditorPage.preferenceOrDefault;

            final readOnly = currentNote.deleted || (showEditorModeButton && !isEditorInEditMode);
            final autofocus = widget.isNewNote && !focusTitleOnNewNote;
            final showLabelsList =
                enableLabels && showLabelsListInEditorPage && currentNote.labelsVisibleSorted.isNotEmpty;

            Widget contentEditor;
            Widget? toolbar;
            switch (currentNote) {
              case PlainTextNote note:
                contentEditor = PlainTextEditor(
                  note: note,
                  readOnly: readOnly,
                  autofocus: autofocus,
                  onChanged: scheduleSave,
                );
              case RichTextNote note:
                final fleatherController = getFleatherController(note);
                fleatherControllerNotifier.value = fleatherController;
                contentEditor = RichTextEditor(
                  note: note,
                  fleatherController: fleatherController,
                  readOnly: readOnly,
                  autofocus: autofocus,
                  onChanged: scheduleSave,
                );
                toolbar = Toolbar(fleatherController: fleatherController);
              case MarkdownNote note:
                contentEditor = MarkdownEditor(
                  note: note,
                  readOnly: readOnly,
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
              appBar: const TopNavigation(appbar: EditorAppBar(), notesStatus: NoteStatus.available),
              body: Column(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        TitleEditor(readOnly: readOnly, isNewNote: widget.isNewNote, onSubmitted: requestEditorFocus),
                        Gap(8.0),
                        Expanded(child: contentEditor),
                      ],
                    ),
                  ),
                  SafeArea(
                    child: Column(
                      children: [
                        if (showLabelsList) EditorLabelsList(readOnly: readOnly),
                        if (toolbar != null && isEditorInEditMode && !currentNote.deleted) toolbar,
                      ],
                    ),
                  ),
                ],
              ),
            );

            // If the note should not be locked, directly return the editor
            if (!currentNote.requiresAuthentication) {
              return editor;
            }

            return ValueListenableBuilder(
              valueListenable: lockNoteNotifier,
              builder: (context, locked, child) {
                return locked
                    ? LockPage(
                        back: false,
                        lockNotifier: lockNoteNotifier,
                        description: context.l.lock_page_description_note,
                        reason: context.l.lock_page_reason_note,
                      )
                    : editor;
              },
            );
          },
        );
      },
    );
  }
}
