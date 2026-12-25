import 'package:flag_secure/flag_secure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:settings_tiles/settings_tiles.dart';

import '../../../common/actions/authentication.dart';
import '../../../common/constants/constants.dart';
import '../../../common/constants/paddings.dart';
import '../../../common/extensions/build_context_extension.dart';
import '../../../common/navigation/app_bars/basic_app_bar.dart';
import '../../../common/navigation/top_navigation.dart';
import '../../../common/preferences/enums/swipe_actions/available_swipe_action.dart';
import '../../../common/preferences/preference_key.dart';
import '../../../common/system_utils.dart';
import '../../../providers/notifiers/notifiers.dart';

/// Settings related to the security of the application.
class SettingsSecurityPage extends ConsumerStatefulWidget {
  /// Default constructor.
  const SettingsSecurityPage({super.key});

  @override
  ConsumerState<SettingsSecurityPage> createState() => _SettingsBehaviorPageState();
}

class _SettingsBehaviorPageState extends ConsumerState<SettingsSecurityPage> {
  late final LocalAuthentication localAuthentication;

  @override
  void initState() {
    super.initState();

    localAuthentication = LocalAuthentication();
  }

  /// Toggles whether Android's `FLAG_SECURE` is enabled to [toggled].
  Future<void> toggledFlagSecure(bool toggled) async {
    await PreferenceKey.flagSecure.set(toggled);

    toggled ? await FlagSecure.set() : await FlagSecure.unset();

    setState(() {});
  }

  /// Toggles whether the application is locked to [toggled].
  Future<void> toggledLockApp(bool toggled) async {
    // If the lock is being disabled, ask for authentication
    if (!toggled) {
      final authenticated = await authenticate(context, reason: context.l.lock_page_reason_action);

      if (!authenticated) {
        return;
      }
    }

    await PreferenceKey.lockApp.set(toggled);

    lockAppNotifier.value = toggled;

    if (!mounted) {
      return;
    }

    setState(() {});
  }

  /// Sets the application lock delay to [delay].
  Future<void> submittedLockAppDelay(double delay) async {
    // Ask for authentication
    final authenticated = await authenticate(context, reason: context.l.lock_page_reason_action);

    if (!authenticated) {
      return;
    }

    setState(() {
      PreferenceKey.lockAppDelay.set(delay.toInt());
    });
  }

  /// Toggles whether the notes can be locked to [toggled].
  Future<void> toggledLockNote(bool toggled) async {
    // If the lock is being disabled, ask for authentication
    if (!toggled) {
      final authenticated = await authenticate(context, reason: context.l.lock_page_reason_action);

      if (!authenticated) {
        return;
      }
    }

    await PreferenceKey.lockNote.set(toggled);

    // If the note lock is disabled and the available swipe actions are 'Lock / Unlock', set them to disabled
    if (!toggled) {
      final availableSwipeActionsPreferences = (
        right: PreferenceKey.swipeRightAction.preferenceOrDefault,
        left: PreferenceKey.swipeLeftAction.preferenceOrDefault,
      );
      final availableSwipeActions = (
        right: AvailableSwipeAction.rightFromPreference(preference: availableSwipeActionsPreferences.right),
        left: AvailableSwipeAction.leftFromPreference(preference: availableSwipeActionsPreferences.left),
      );

      if (availableSwipeActions.right == AvailableSwipeAction.toggleLock) {
        await PreferenceKey.swipeRightAction.set(AvailableSwipeAction.disabled.name);
      }
      if (availableSwipeActions.left == AvailableSwipeAction.toggleLock) {
        await PreferenceKey.swipeLeftAction.set(AvailableSwipeAction.disabled.name);
      }
    }

    setState(() {});
  }

  /// Toggles whether the labels can be locked to [toggled].
  Future<void> toggledLockLabel(bool toggled) async {
    // If the lock is being disabled, ask for authentication
    if (!toggled) {
      final authenticated = await authenticate(context, reason: context.l.lock_page_reason_action);

      if (!authenticated) {
        return;
      }
    }

    await PreferenceKey.lockLabel.set(toggled);

    setState(() {});
  }

  /// Sets the note lock delay to [delay].
  Future<void> submittedLockNoteDelay(double delay) async {
    // Ask for authentication
    final authenticated = await authenticate(context, reason: context.l.lock_page_reason_action);

    if (!authenticated) {
      return;
    }

    setState(() {
      PreferenceKey.lockNoteDelay.set(delay.toInt());
    });
  }

  @override
  Widget build(BuildContext context) {
    final flagSecure = PreferenceKey.flagSecure.preferenceOrDefault;

    final lockApp = PreferenceKey.lockApp.preferenceOrDefault;
    final lockAppDelay = PreferenceKey.lockAppDelay.preferenceOrDefault;

    final lockNote = PreferenceKey.lockNote.preferenceOrDefault;
    final lockLabel = PreferenceKey.lockLabel.preferenceOrDefault;
    final lockNoteDelay = PreferenceKey.lockNoteDelay.preferenceOrDefault;

    final isSystemAuthenticationAvailable = SystemUtils().isSystemAuthenticationAvailable;

    return Scaffold(
      appBar: TopNavigation(appbar: BasicAppBar(title: context.l.navigation_settings_security)),
      body: SingleChildScrollView(
        child: Padding(
          padding: Paddings.bottomSystemUi,
          child: Column(
            children: [
              SettingSection(
                title: SettingSectionTitle(context.l.settings_security_application),
                tiles: [
                  SettingSwitchTile(
                    icon: SettingTileIcon(Icons.screenshot),
                    title: Text(context.l.settings_flag_secure),
                    description: Text(context.l.settings_flag_secure_description),
                    toggled: flagSecure,
                    onChanged: toggledFlagSecure,
                  ),
                ],
              ),
              SettingSection(
                title: SettingSectionTitle(context.l.settings_security_application_lock),
                tiles: [
                  SettingSwitchTile(
                    enabled: isSystemAuthenticationAvailable,
                    icon: SettingTileIcon(Icons.lock),
                    title: Text(context.l.settings_application_lock_title),
                    description: Text(context.l.settings_application_lock_description),
                    toggled: lockApp,
                    onChanged: toggledLockApp,
                  ),
                  SettingCustomSliderTile(
                    enabled: isSystemAuthenticationAvailable && lockApp,
                    icon: SettingTileIcon(Icons.timelapse),
                    title: Text(context.l.settings_application_lock_delay_title),
                    value: SettingTileValue(
                      context.l.settings_lock_delay_value(lockAppDelay.toString()),
                      enabled: isSystemAuthenticationAvailable && lockApp,
                    ),
                    description: Text(context.l.settings_application_lock_delay_description),
                    dialogTitle: context.l.settings_application_lock_delay_title,
                    label: (delay) => context.l.settings_lock_delay_value(delay.toInt().toString()),
                    values: lockDelayValues,
                    initialValue: lockAppDelay.toDouble(),
                    onSubmitted: submittedLockAppDelay,
                  ),
                ],
              ),
              SettingSection(
                title: SettingSectionTitle(context.l.settings_security_note_lock),
                tiles: [
                  SettingSwitchTile(
                    enabled: isSystemAuthenticationAvailable,
                    icon: SettingTileIcon(Icons.notes),
                    title: Text(context.l.settings_note_lock_title),
                    description: Text(context.l.settings_note_lock_description),
                    toggled: lockNote,
                    onChanged: toggledLockNote,
                  ),
                  SettingSwitchTile(
                    enabled: isSystemAuthenticationAvailable,
                    icon: SettingTileIcon(Icons.label),
                    title: Text(context.l.settings_label_lock_title),
                    description: Text(context.l.settings_label_lock_description),
                    toggled: lockLabel,
                    onChanged: toggledLockLabel,
                  ),
                  SettingCustomSliderTile(
                    enabled: isSystemAuthenticationAvailable && lockNote,
                    icon: SettingTileIcon(Icons.timelapse),
                    title: Text(context.l.settings_note_lock_delay_title),
                    value: SettingTileValue(
                      context.l.settings_lock_delay_value(lockNoteDelay.toString()),
                      enabled: isSystemAuthenticationAvailable && lockNote,
                    ),
                    description: Text(context.l.settings_note_lock_delay_description),
                    dialogTitle: context.l.settings_note_lock_delay_title,
                    label: (delay) => context.l.settings_lock_delay_value(delay.toInt().toString()),
                    values: lockDelayValues,
                    initialValue: lockNoteDelay.toDouble(),
                    onSubmitted: submittedLockNoteDelay,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
