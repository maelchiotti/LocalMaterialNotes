import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/label/label.dart';
import '../../../providers/labels/labels/labels_provider.dart';
import 'select.dart';

/// Toggles whether the [labels] are visible.
Future<void> toggleVisibleLabels(WidgetRef ref, {required List<Label> labels}) async {
  // The selection can be empty, as unselecting all the labels doesn't exit the selection mode
  if (labels.isEmpty) {
    return;
  }

  await ref.read(labelsProvider.notifier).toggleVisible(labels);

  exitLabelsSelectionMode(ref);
}
