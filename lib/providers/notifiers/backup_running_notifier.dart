import 'package:material_ui/material_ui.dart';

import '../../common/constants/constants.dart';

/// Backup running notifier.
class BackupRunningNotifier extends ValueNotifier<bool> {
  /// Notifier for whether an import or an export of the backups is running.
  BackupRunningNotifier() : super(false);

  /// Runs the [backup], unless another one is already running.
  ///
  /// The [backup] must include its dialogs and pickers, so that another one can't be started behind them.
  Future<void> run(Future<void> Function() backup) async {
    if (value) {
      logger.w('An import or an export was not started because another one is already running');

      return;
    }

    value = true;

    try {
      await backup();
    } finally {
      value = false;
    }
  }
}
