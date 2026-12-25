// ignore_for_file: non_constant_identifier_names

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'build_context_extension.dart';

/// Extends the [DateTime] class with some utilities functions.
extension DateTimeExtensions on DateTime {
  /// Returns the date and time formatted to use in a file's name.
  ///
  /// Pattern: `dd-MM-yyyy_HH-mm-ss`.
  String get filename => DateFormat('dd-MM-yyyy_HH-mm-ss').format(this);

  /// Returns the date and time formatted to use in a log file.
  ///
  /// Pattern: `dd/MM/yyyy - HH:mm:ss`.
  String get log => DateFormat('dd/MM/yyyy - HH:mm:ss').format(this);

  /// Returns the date and time formatted in a readable manner, according to the current locale.
  ///
  /// Pattern: `{date} at {time}`.
  String yMMMMd_at_Hm(BuildContext context) {
    final localeName = context.l.localeName;
    final local = toLocal();

    final date = DateFormat.yMMMMd(localeName).format(local);
    final time = DateFormat.Hm(localeName).format(local);

    return '$date ${context.l.about_time_at} $time';
  }

  /// Returns the date formatted in a short and readable manner, according to the current locale.
  ///
  /// Pattern: `{abbreviated month} {day}, {year}` in English.
  String yMMMd(BuildContext context) => DateFormat.yMMMd(context.l.localeName).format(toLocal());
}
