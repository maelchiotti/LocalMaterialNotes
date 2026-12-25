import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../common/constants/sizes.dart';
import '../../../common/extensions/build_context_extension.dart';
import '../../../common/extensions/date_time_extensions.dart';
import '../../../common/preferences/preference_key.dart';
import '../../../models/note/note.dart';

/// Note about sheet.
class AboutSheet extends StatelessWidget {
  /// Bottom sheet that displays information about the [note].
  const AboutSheet({super.key, required this.note});

  /// The note to display.
  final Note note;

  @override
  Widget build(BuildContext context) {
    final areLabelsEnabled = PreferenceKey.enableLabels.preferenceOrDefault;

    return ListView(
      shrinkWrap: true,
      children: [
        ListTile(
          title: Text(context.l.about_type),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(note.type.icon, size: Sizes.iconSmall.size),
              Gap(8.0),
              Text(note.type.title(context)),
            ],
          ),
        ),
        ListTile(title: Text(context.l.about_created), trailing: Text(note.createdTime.yMMMMd_at_Hm(context))),
        ListTile(title: Text(context.l.about_last_edited), trailing: Text(note.editedTime.yMMMMd_at_Hm(context))),
        if (note.archived && note.archivedTime != null)
          ListTile(title: Text(context.l.about_archived), trailing: Text(note.archivedTime!.yMMMMd_at_Hm(context))),
        if (note.deleted && note.deletedTime != null)
          ListTile(title: Text(context.l.about_deleted), trailing: Text(note.deletedTime!.yMMMMd_at_Hm(context))),
        if (areLabelsEnabled) ListTile(title: Text(context.l.about_labels), trailing: Text('${note.labelsCount}')),
        ListTile(title: Text(context.l.about_words), trailing: Text('${note.wordsCount}')),
        ListTile(title: Text(context.l.about_characters), trailing: Text('${note.charactersCount}')),
      ],
    );
  }
}
