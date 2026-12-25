import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/label/label.dart';
import '../../../providers/labels/labels/labels_provider.dart';
import '../../extensions/build_context_extension.dart';
import '../authentication.dart';
import 'select.dart';

/// Toggles whether the [labels] are locked.
Future<bool> toggleLockLabels(BuildContext context, WidgetRef ref, {required List<Label> labels}) async {
  // The selection can be empty, as unselecting all the labels doesn't exit the selection mode
  if (labels.isEmpty) {
    return false;
  }

  // If required, ask for authentication
  final requiresAuthentication = labels.any((label) => label.requiresAuthentication);
  if (requiresAuthentication) {
    final authenticated = await authenticate(context, reason: context.l.lock_page_reason_action);

    if (!authenticated) {
      return false;
    }
  }

  final toggled = await ref.read(labelsProvider.notifier).toggleLock(labels);

  exitLabelsSelectionMode(ref);

  return toggled;
}
