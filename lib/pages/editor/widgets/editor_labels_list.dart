import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../common/actions/notes/labels.dart';
import '../../../common/constants/sizes.dart';
import '../../../common/widgets/labels/label_badge.dart';
import '../../../models/note/note.dart';

/// Editor labels list.
class EditorLabelsList extends ConsumerWidget {
  /// The list of labels of the [note] displayed at the bottom of the notes editor.
  const EditorLabelsList({super.key, required this.note, required this.readOnly});

  /// The note opened in the editor.
  final Note note;

  /// Whether the page is read only.
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = note.labelsVisibleSorted;

    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: readOnly ? null : () => selectLabels(context, ref, note: note),
          child: SizedBox(
            height: Sizes.editorLabelsListHeight.size,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: 8.0),
                itemBuilder: (context, index) => LabelBadge(label: labels[index]),
                separatorBuilder: (context, index) => Gap(4.0),
                itemCount: labels.length,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
