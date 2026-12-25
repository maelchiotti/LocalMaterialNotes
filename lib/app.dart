import 'dart:async';

import 'package:after_layout/after_layout.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:fleather/fleather.dart';
import 'package:flutter_checklist/checklist.dart';
import 'package:flutter_fgbg/flutter_fgbg.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'common/actions/backup.dart';
import 'common/constants/constants.dart';
import 'common/enums/supported_language.dart';
import 'common/extensions/locale_extension.dart';
import 'common/preferences/preference_key.dart';
import 'common/system_utils.dart';
import 'common/ui/theme_utils.dart';
import 'l10n/app_localizations/app_localizations.g.dart';
import 'l10n/fallback_localization_delegate.dart';
import 'navigation/router.dart';
import 'providers/labels/labels_list/labels_list_provider.dart';
import 'providers/labels/labels_navigation/labels_navigation_provider.dart';
import 'providers/notifiers/notifiers.dart';
import 'providers/preferences/preferences_provider.dart';
import 'services/backup/auto_backup_service.dart';

/// MaterialNotes application.
class App extends ConsumerStatefulWidget {
  /// Default constructor.
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with AfterLayoutMixin<App> {
  /// Stream of data shared from other applications.
  late StreamSubscription _stream;

  /// Whether the application was launched by another one sharing data, which opened a new note with it.
  late final Future<bool> _launchedByShare;

  @override
  void initState() {
    super.initState();

    globalRef = ref;

    // Read the potential data shared from other applications
    _launchedByShare = SystemUtils().readSharedData();
    _stream = SystemUtils().listenSharedData();

    // Eagerly get the labels for the full list and the navigation
    ref.read(labelsListProvider.notifier).get();
    ref.read(labelsNavigationProvider.notifier).get();

    canPopNotifier.update();
  }

  @override
  Future<void> afterFirstLayout(BuildContext context) async {
    // Using the context provided by afterFirstLayout doesn't work
    SystemUtils().setQuickActions(rootNavigatorKey.currentContext!);

    // Don't ask for the backup directory over the note opened with the shared data, it will be asked at the next launch
    if (await _launchedByShare) {
      return;
    }

    // If the backup directory is still the default or is no longer accessible, ask to select it
    await AutoExportUtils().directoryInitialized;
    final directoryLost = AutoExportUtils().isAutoExportDirectoryLost;
    if (await AutoExportUtils().isAutoExportDirectoryDefault || directoryLost) {
      await requireBackupDirectory(rootNavigatorKey.currentContext!, directoryLost: directoryLost);
    }

    await warnIfAutoExportFailed(rootNavigatorKey.currentContext!);
  }

  @override
  void dispose() {
    _stream.cancel();

    super.dispose();
  }

  /// Called when the application goes to the background or the foreground.
  void onFGBGEvent(FGBGType value) {
    switch (value) {
      case FGBGType.background:
        lastForegroundTimestamp = DateTime.timestamp();
      case FGBGType.foreground:
        final now = DateTime.timestamp();

        // Application lock
        final lockApp = PreferenceKey.lockApp.preferenceOrDefault;
        if (lockApp) {
          final lockAppDelayPreference = PreferenceKey.lockAppDelay.preferenceOrDefault;

          if (!isNeverDelay(lockAppDelayPreference)) {
            final lockAppDelay = Duration(seconds: lockAppDelayPreference);
            final timeSinceBackground = now.difference(lastForegroundTimestamp);
            if (timeSinceBackground > lockAppDelay) {
              lockAppNotifier.lock();
            }
          }
        }

        // Note lock (it doesn't matter if the note itself should not be locked, it just triggers a rebuild)
        final lockNote = PreferenceKey.lockNote.preferenceOrDefault;
        final lockLabel = PreferenceKey.lockLabel.preferenceOrDefault;
        if (lockNote || lockLabel) {
          final lockNoteDelayPreference = PreferenceKey.lockNoteDelay.preferenceOrDefault;

          if (!isNeverDelay(lockNoteDelayPreference)) {
            final lockNoteDelay = Duration(seconds: lockNoteDelayPreference);
            final timeSinceBackground = now.difference(lastForegroundTimestamp);
            if (timeSinceBackground > lockNoteDelay) {
              lockNoteNotifier.lock();
            }
          }
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(preferencesProvider.select((preferences) => preferences.themeMode));
    final blackTheming = ref.watch(preferencesProvider.select((preferences) => preferences.blackTheming));
    final dynamicTheming = ref.watch(preferencesProvider.select((preferences) => preferences.dynamicTheming));
    final appFont = ref.watch(preferencesProvider.select((preferences) => preferences.appFont));
    final textScaling = ref.watch(preferencesProvider.select((preferences) => preferences.textScaling));
    final useWhiteTextDarkMode = ref.watch(
      preferencesProvider.select((preferences) => preferences.useWhiteTextDarkMode),
    );

    return DynamicColorBuilder(
      builder: (lightDynamicColorScheme, darkDynamicColorScheme) {
        final lightTheme = ThemeUtils().getLightTheme(lightDynamicColorScheme, dynamicTheming, appFont);
        final darkTheme = ThemeUtils().getDarkTheme(
          darkDynamicColorScheme,
          dynamicTheming,
          blackTheming,
          appFont,
          useWhiteTextDarkMode,
        );

        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScaling)),
          child: Directionality(
            textDirection: SystemUtils().deviceLocale.textDirection,
            child: FGBGNotifier(
              onEvent: onFGBGEvent,
              child: MaterialApp.router(
                title: SystemUtils().appName,
                routerConfig: router,
                // flutter_checklist and flutter_markdown_plus still use the Material library of the framework, which
                // needs its own theme and localizations. It is set above the navigator, so that the text selection
                // menus, shown in its overlay, have them too. To remove once these packages use material_ui
                // ignore: deprecated_member_use
                builder: (context, child) => MaterialUiCompatibilityBridge(child: child!),
                theme: lightTheme,
                darkTheme: darkTheme,
                themeMode: themeMode,
                localizationsDelegates: [
                  ...AppLocalizations.localizationsDelegates,
                  FallbackLocalizationDelegate<ChecklistLocalizations>(target: ChecklistLocalizations.delegate),
                  FallbackLocalizationDelegate<FleatherLocalizations>(target: FleatherLocalizations.delegate),
                ],
                supportedLocales: SupportedLanguage.locales,
                locale: SystemUtils().appLocale,
                debugShowCheckedModeBanner: false,
              ),
            ),
          ),
        );
      },
    );
  }
}
