import 'package:material_ui/material_ui.dart';

/// Localization delegate with a fallback.
class FallbackLocalizationDelegate<T> extends LocalizationsDelegate<T> {
  /// The fallback locale.
  final Locale _fallbackLocale = Locale('en');

  /// The target locale.
  final LocalizationsDelegate<T> target;

  /// Localization delegate of the [target] locale that falls back to `en` if the localizations are not available.
  FallbackLocalizationDelegate({required this.target});

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<T> load(Locale locale) {
    // Not `async`: an asynchronous delegate leaves every `Localizations` that loads it empty for a frame, and the
    // navigator has to be built at the first layout. The targets are generated, they fail synchronously
    try {
      return target.load(locale);
    } catch (e) {
      return target.load(_fallbackLocale);
    }
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<T> old) => false;
}
