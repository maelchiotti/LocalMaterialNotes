import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart' as framework;
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:markdown/markdown.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../common/constants/paddings.dart';
import '../../../../common/extensions/build_context_extension.dart';
import '../../../../common/system_utils.dart';
import '../../../../models/note/note.dart';

/// Markdown editor.
class MarkdownEditor extends ConsumerStatefulWidget {
  /// Markdown allowing to edit the markdown text content of a [MarkdownNote].
  const MarkdownEditor({
    super.key,
    required this.note,
    required this.readOnly,
    required this.focusNode,
    required this.autofocus,
    required this.onChanged,
  });

  /// The note to display.
  final MarkdownNote note;

  /// Whether the text fields are read only.
  final bool readOnly;

  /// The focus node of the text field.
  final FocusNode focusNode;

  /// Whether the text field should request focus.
  final bool autofocus;

  /// Called when the note has changed.
  final ValueChanged<Note> onChanged;

  @override
  ConsumerState<MarkdownEditor> createState() => _MarkdownEditorState();
}

class _MarkdownEditorState extends ConsumerState<MarkdownEditor> {
  late final TextEditingController contentTextController;

  @override
  void initState() {
    super.initState();

    contentTextController = TextEditingController(text: widget.note.content);
  }

  @override
  void dispose() {
    contentTextController.dispose();

    super.dispose();
  }

  void onChanged() {
    final note = widget.note..content = contentTextController.text;

    widget.onChanged(note);
  }

  void onOpenLink(String text, String? href, String title) => unawaited(SystemUtils().openLink(href));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: Paddings.pageHorizontal,
      child: widget.readOnly && !widget.note.isContentEmpty
          ? Markdown(
              data: widget.note.content,
              padding: EdgeInsets.zero,
              selectable: true,
              extensionSet: ExtensionSet(ExtensionSet.gitHubFlavored.blockSyntaxes, <InlineSyntax>[
                EmojiSyntax(),
                ...ExtensionSet.gitHubFlavored.inlineSyntaxes,
              ]),
              // flutter_markdown_plus still takes the theme of the Material library of the framework
              styleSheet: MarkdownStyleSheet.fromTheme(framework.Theme.of(context)).copyWith(
                blockquoteDecoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(2.0),
                ),
                codeblockDecoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(2.0),
                ),
              ),
              onTapLink: onOpenLink,
            )
          : TextField(
              controller: contentTextController,
              focusNode: widget.focusNode,
              readOnly: widget.readOnly && widget.note.isContentEmpty,
              autofocus: widget.autofocus,
              maxLines: null,
              expands: true,
              decoration: InputDecoration.collapsed(hintText: context.l.hint_content),
              spellCheckConfiguration: SpellCheckConfiguration(spellCheckService: DefaultSpellCheckService()),
              onChanged: (_) => onChanged(),
            ),
    );
  }
}
