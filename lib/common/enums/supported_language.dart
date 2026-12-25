import 'package:dart_helper_utils/dart_helper_utils.dart';
import 'package:locale_names/locale_names.dart';
import 'package:material_ui/material_ui.dart';

/// Languages supported by the application.
enum SupportedLanguage {
  /// Czech.
  cs(Locale('cs'), .85),

  /// English.
  en(Locale('en'), 1),

  /// Spanish.
  es(Locale('es'), .93),

  /// French.
  fr(Locale('fr'), 1),

  /// German.
  de(Locale('de'), .91),

  /// Hindi.
  hi(Locale('hi'), .54),

  /// Italian.
  it(Locale('it'), .90),

  /// Polish.
  pl(Locale('pl'), .90),

  /// Portuguese.
  pt(Locale('pt'), .56),

  /// Russian.
  ru(Locale('ru'), .91),

  /// Turkish.
  tr(Locale('tr'), .91),

  /// Ukrainian.
  uk(Locale('uk'), .90),

  /// Chinese Simplified.
  zh(Locale('zh'), .93),

  /// Chinese Traditional.
  zhTW(Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), .90);

  /// The locale completion of this language.
  final Locale locale;

  /// The translation completion of this language.
  final num completion;

  /// A language supported by the application with its [locale] and its translation [completion].
  const SupportedLanguage(this.locale, this.completion);

  /// Returns the list of [locale] supported by the application.
  static List<Locale> locales = values.map((language) => language.locale).toList();

  /// Returns the native name of this language.
  String get nativeName => locale.nativeDisplayLanguage.capitalizeFirstLetter;

  /// Returns the translation completion of this language formatted as a percentage according to the [locale].
  String get completionFormatted => completion.formatAsPercentage(locale: locale.languageCode);
}
