import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/avatar/avatar_asset_preloader.dart';
import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/avatar/avatar_inventory_service.dart';
import '../../../shared/avatar/avatar_shop_catalog.dart';
import '../../../shared/data/auth_password_service.dart';
import '../../../shared/data/google_auth_service.dart';
import '../../../shared/data/user_gold_service.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/data/task_notification_service.dart';
import '../../../shared/data/user_settings_service.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/models/skin_package_selection_draft.dart';
import '../../../shared/models/history_event.dart';
import '../../../shared/models/task_list_filter.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/avatar_square_tile.dart';
import '../../../shared/presentation/widgets/change_email_dialog.dart';
import '../../../shared/presentation/widgets/change_password_dialog.dart';
import '../../../shared/presentation/widgets/delete_account_dialog.dart';
import '../../../shared/presentation/widgets/filter_dropdowns.dart';
import '../../../shared/presentation/widgets/focus_mode_settings_dialog.dart';
import '../../../shared/presentation/widgets/home_feed_filter_selector.dart';
import '../../../shared/presentation/widgets/add_email_sign_in_dialog.dart';
import '../../../shared/presentation/widgets/offline_logout_confirmation_dialog.dart';
import '../../../shared/presentation/widgets/offline_notice.dart';
import '../../../shared/state/app_connectivity_store.dart';
import '../../../shared/state/app_gold_store.dart';
import '../../../shared/state/app_life_store.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/focus_mode_store.dart';
import 'owned_skins_screen.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

class UserSettingsScreen extends StatefulWidget {
  const UserSettingsScreen({super.key});

  @override
  State<UserSettingsScreen> createState() => _UserSettingsScreenState();
}

enum _SettingsSection {
  profile,
  account,
  focusMode,
  appearance,
  timerDefaults,
  taskDefaults,
  historyDefaults,
  aiDefaults,
  homeFeedDefaults,
  avatar,
}

extension _SettingsSectionX on _SettingsSection {
  String get title => switch (this) {
    _SettingsSection.profile => 'Profile',
    _SettingsSection.account => 'Account',
    _SettingsSection.focusMode => 'Focus Mode',
    _SettingsSection.appearance => 'Appearance',
    _SettingsSection.timerDefaults => 'Timer Defaults',
    _SettingsSection.taskDefaults => 'Task Defaults',
    _SettingsSection.historyDefaults => 'History Defaults',
    _SettingsSection.aiDefaults => 'AI Defaults',
    _SettingsSection.homeFeedDefaults => 'Home Feed Defaults',
    _SettingsSection.avatar => 'Avatar',
  };

  String get subtitle => switch (this) {
    _SettingsSection.profile => 'Level, XP, focus time, and progress.',
    _SettingsSection.account =>
      'Password, email, logout, reset, and delete account.',
    _SettingsSection.focusMode => 'Default focus mode rules and blocked apps.',
    _SettingsSection.appearance => 'Theme mode and color palette.',
    _SettingsSection.timerDefaults => 'Standalone timer default duration.',
    _SettingsSection.taskDefaults => 'Task timer and task list defaults.',
    _SettingsSection.historyDefaults => 'Default history view filter.',
    _SettingsSection.aiDefaults => 'Preferred AI planning context.',
    _SettingsSection.homeFeedDefaults => 'Home task feed display rules.',
    _SettingsSection.avatar => 'Equipped avatar skin package.',
  };

  IconData get icon => switch (this) {
    _SettingsSection.profile => Icons.badge_outlined,
    _SettingsSection.account => Icons.person_outline,
    _SettingsSection.focusMode => Icons.center_focus_strong_outlined,
    _SettingsSection.appearance => Icons.palette_outlined,
    _SettingsSection.timerDefaults => Icons.timer_outlined,
    _SettingsSection.taskDefaults => Icons.checklist_outlined,
    _SettingsSection.historyDefaults => Icons.history_outlined,
    _SettingsSection.aiDefaults => Icons.auto_awesome_outlined,
    _SettingsSection.homeFeedDefaults => Icons.home_outlined,
    _SettingsSection.avatar => Icons.account_circle_outlined,
  };
}

class _UserSettingsScreenState extends State<UserSettingsScreen> {
  _SettingsSection? _activeSection;
  late AppThemeSetting _theme;
  late AppPaletteSetting _palette;
  late CompletionFilter _taskCompletionFilter;
  late HistoryCategoryFilter _historyCategoryFilter;
  late bool _defaultFocusModeEnabled;
  late bool _defaultFocusStrictMode;
  late bool _defaultFocusUseDoNotDisturb;
  late FocusRingerMode _defaultFocusRingerMode;
  late Set<String> _defaultFocusBlockedApps;
  late HomeFeedFilter _defaultHomeFeedFilter;
  late int _defaultHomeFeedCustomUpcomingDays;
  late String _selectedSkinPackageId;

  late final TextEditingController _standaloneHoursController;
  late final TextEditingController _standaloneMinutesController;
  late final TextEditingController _standaloneSecondsController;
  late final TextEditingController _taskHoursController;
  late final TextEditingController _taskMinutesController;
  late final TextEditingController _taskSecondsController;
  late final TextEditingController _aiHoursController;
  late final TextEditingController _aiMinutesController;
  late final TextEditingController _aiSecondsController;
  late final TextEditingController _aiBreakHoursController;
  late final TextEditingController _aiBreakMinutesController;
  late final TextEditingController _aiBreakSecondsController;
  late final TextEditingController _aiPreferenceController;
  late final TextEditingController _homeFeedUpcomingDaysController;
  late final TextEditingController _redController;
  late final TextEditingController _greenController;
  late final TextEditingController _blueController;
  Color _selectedCustomColor = Colors.black;

  bool _isSaving = false;
  bool _isConnectingGoogle = false;
  bool _isDisconnectingGoogle = false;
  int _saveRequestId = 0;
  Timer? _autoSaveTimer;
  OverlayEntry? _messageOverlayEntry;

  @override
  void initState() {
    super.initState();
    _standaloneHoursController = TextEditingController();
    _standaloneMinutesController = TextEditingController();
    _standaloneSecondsController = TextEditingController();
    _taskHoursController = TextEditingController();
    _taskMinutesController = TextEditingController();
    _taskSecondsController = TextEditingController();
    _aiHoursController = TextEditingController();
    _aiMinutesController = TextEditingController();
    _aiSecondsController = TextEditingController();
    _aiBreakHoursController = TextEditingController();
    _aiBreakMinutesController = TextEditingController();
    _aiBreakSecondsController = TextEditingController();
    _aiPreferenceController = TextEditingController();
    _homeFeedUpcomingDaysController = TextEditingController();
    _redController = TextEditingController();
    _greenController = TextEditingController();
    _blueController = TextEditingController();
    _loadFromStore();
    unawaited(
      FocusModeStore.instance.refreshDeviceState(includeAvailableApps: true),
    );
    AvatarInventoryService.instance.ensureDefaultsForCurrentUser();
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _removeMessageOverlay();
    _standaloneHoursController.dispose();
    _standaloneMinutesController.dispose();
    _standaloneSecondsController.dispose();
    _taskHoursController.dispose();
    _taskMinutesController.dispose();
    _taskSecondsController.dispose();
    _aiHoursController.dispose();
    _aiMinutesController.dispose();
    _aiSecondsController.dispose();
    _aiBreakHoursController.dispose();
    _aiBreakMinutesController.dispose();
    _aiBreakSecondsController.dispose();
    _aiPreferenceController.dispose();
    _homeFeedUpcomingDaysController.dispose();
    _redController.dispose();
    _greenController.dispose();
    _blueController.dispose();
    super.dispose();
  }

  void _loadFromStore() {
    final settings = AppSettingsStore.instance.settings;
    _theme = settings.theme;
    _palette = settings.palette;
    _taskCompletionFilter = settings.defaultTaskFilterCompletion;
    _historyCategoryFilter = settings.defaultHistoryFilterCategory;
    _defaultFocusModeEnabled = settings.defaultFocusModeEnabled;
    _defaultFocusStrictMode = settings.defaultFocusModeStrictMode;
    _defaultFocusUseDoNotDisturb = settings.defaultFocusModeUseDoNotDisturb;
    _defaultFocusRingerMode = FocusRingerModeX.fromPlatformValue(
      settings.defaultFocusModeTargetRingerMode,
    );
    _defaultFocusBlockedApps = Set<String>.from(
      settings.defaultFocusModeBlockedApps,
    );
    _defaultHomeFeedFilter = settings.defaultHomeFeedFilter;
    _defaultHomeFeedCustomUpcomingDays =
        settings.defaultHomeFeedCustomUpcomingDays;
    _homeFeedUpcomingDaysController.text = _defaultHomeFeedCustomUpcomingDays
        .toString();
    _selectedSkinPackageId = settings.selectedSkinPackageId;
    _setDuration(
      Duration(seconds: settings.defaultStandaloneTimerSeconds),
      hoursController: _standaloneHoursController,
      minutesController: _standaloneMinutesController,
      secondsController: _standaloneSecondsController,
    );
    _setDuration(
      Duration(seconds: settings.defaultTaskWorkTimeSeconds),
      hoursController: _taskHoursController,
      minutesController: _taskMinutesController,
      secondsController: _taskSecondsController,
    );
    _setDuration(
      Duration(seconds: settings.defaultAiPlanSessionSeconds),
      hoursController: _aiHoursController,
      minutesController: _aiMinutesController,
      secondsController: _aiSecondsController,
    );
    _setDuration(
      Duration(seconds: settings.defaultAiPlanBreakSeconds),
      hoursController: _aiBreakHoursController,
      minutesController: _aiBreakMinutesController,
      secondsController: _aiBreakSecondsController,
    );
    _aiPreferenceController.text = settings.defaultAiPlanPersonalPreference;
    final color = settings.resolvedSeedColor;

    _selectedCustomColor = color;

    _setRgbFromColor(color);
  }

  void _setDuration(
    Duration duration, {
    required TextEditingController hoursController,
    required TextEditingController minutesController,
    required TextEditingController secondsController,
  }) {
    final safe = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final h = (safe ~/ 3600).clamp(0, 99);
    final m = ((safe % 3600) ~/ 60).clamp(0, 59);
    final s = (safe % 60).clamp(0, 59);
    hoursController.text = h.toString().padLeft(2, '0');
    minutesController.text = m.toString().padLeft(2, '0');
    secondsController.text = s.toString().padLeft(2, '0');
  }

  int _readPart(TextEditingController controller) {
    final value = int.tryParse(controller.text.trim());
    return value ?? 0;
  }

  int _readDurationSeconds({
    required TextEditingController hoursController,
    required TextEditingController minutesController,
    required TextEditingController secondsController,
  }) {
    final h = _readPart(hoursController).clamp(0, 99);
    final m = _readPart(minutesController).clamp(0, 59);
    final s = _readPart(secondsController).clamp(0, 59);
    final total = (h * 3600) + (m * 60) + s;
    return total;
  }

  String? _validateSettingsInput() {
    String? validateDuration(
      String label, {
      required TextEditingController h,
      required TextEditingController m,
      required TextEditingController s,
      required bool allowZero,
    }) {
      final hhText = h.text.trim();
      final mmText = m.text.trim();
      final ssText = s.text.trim();

      if (hhText.isEmpty || mmText.isEmpty || ssText.isEmpty) {
        return '$label must include HH, MM, and SS.';
      }

      final hh = int.tryParse(hhText);
      final mm = int.tryParse(mmText);
      final ss = int.tryParse(ssText);
      if (hh == null || mm == null || ss == null) {
        return '$label must use valid numbers.';
      }
      if (hh < 0 || hh > 99 || mm < 0 || mm > 59 || ss < 0 || ss > 59) {
        return '$label is out of range (HH: 0-99, MM/SS: 0-59).';
      }
      final total = (hh * 3600) + (mm * 60) + ss;
      if (!allowZero && total <= 0) {
        return '$label must be greater than 00:00:00.';
      }
      return null;
    }

    final standaloneError = validateDuration(
      'Default standalone timer',
      h: _standaloneHoursController,
      m: _standaloneMinutesController,
      s: _standaloneSecondsController,
      allowZero: true,
    );
    if (standaloneError != null) return standaloneError;

    final taskWorkError = validateDuration(
      'Default task work time',
      h: _taskHoursController,
      m: _taskMinutesController,
      s: _taskSecondsController,
      allowZero: false,
    );
    if (taskWorkError != null) return taskWorkError;

    final aiSessionError = validateDuration(
      'Preferred AI work time',
      h: _aiHoursController,
      m: _aiMinutesController,
      s: _aiSecondsController,
      allowZero: false,
    );
    if (aiSessionError != null) return aiSessionError;

    final aiBreakError = validateDuration(
      'Preferred AI break time',
      h: _aiBreakHoursController,
      m: _aiBreakMinutesController,
      s: _aiBreakSecondsController,
      allowZero: true,
    );
    if (aiBreakError != null) return aiBreakError;

    if (_defaultHomeFeedFilter.usesCustomDays) {
      final homeFeedDays = int.tryParse(
        _homeFeedUpcomingDaysController.text.trim(),
      );
      if (homeFeedDays == null || homeFeedDays <= 0) {
        return 'Home feed upcoming days must be an integer greater than 0.';
      }
    }

    if (_palette == AppPaletteSetting.custom) {
      final rText = _redController.text.trim();
      final gText = _greenController.text.trim();
      final bText = _blueController.text.trim();
      if (rText.isEmpty || gText.isEmpty || bText.isEmpty) {
        return 'Custom RGB requires R, G, and B values.';
      }
      final r = int.tryParse(rText);
      final g = int.tryParse(gText);
      final b = int.tryParse(bText);
      if (r == null || g == null || b == null) {
        return 'Custom RGB must use valid numbers.';
      }
      if (r < 0 || r > 255 || g < 0 || g > 255 || b < 0 || b > 255) {
        return 'Custom RGB values must be in range 0-255.';
      }
    }

    return null;
  }

  void _setRgbFromColor(Color color) {
    final argb = color.toARGB32();
    final r = (argb >> 16) & 0xFF;
    final g = (argb >> 8) & 0xFF;
    final b = argb & 0xFF;
    _redController.text = r.toString();
    _greenController.text = g.toString();
    _blueController.text = b.toString();
  }

  void _setCustomColor(Color color, {bool debounce = true}) {
    _saveAfterChange(() {
      _selectedCustomColor = color;
      _setRgbFromColor(color);
    }, debounce: debounce);
  }

  void _setCustomColorFromRgbInputs() {
    final r = int.tryParse(_redController.text.trim());
    final g = int.tryParse(_greenController.text.trim());
    final b = int.tryParse(_blueController.text.trim());
    if (r == null ||
        g == null ||
        b == null ||
        r < 0 ||
        r > 255 ||
        g < 0 ||
        g > 255 ||
        b < 0 ||
        b > 255) {
      setState(() {});
      return;
    }
    final color = Color.fromARGB(255, r, g, b);
    _saveAfterChange(() {
      _selectedCustomColor = color;
    }, debounce: true);
  }

  int _clampRgb(TextEditingController controller) {
    final raw = int.tryParse(controller.text.trim()) ?? 0;
    return raw.clamp(0, 255);
  }

  int _readCustomColorValue() {
    final r = _clampRgb(_redController);
    final g = _clampRgb(_greenController);
    final b = _clampRgb(_blueController);
    return Color.fromARGB(255, r, g, b).toARGB32();
  }

  String _skinPackageSelectionSummary({required String skinPackageId}) {
    final skinPackageName = AvatarShopCatalog.skinPackageName(skinPackageId);
    return '$skinPackageName skin package';
  }

  void _removeMessageOverlay() {
    _messageOverlayEntry?.remove();
    _messageOverlayEntry = null;
  }

  void _showMessage(String text, {bool isError = false}) {
    _removeMessageOverlay();
    final overlay = Overlay.of(context);
    if (overlay.mounted == false) return;

    _messageOverlayEntry = OverlayEntry(
      builder: (context) => IgnorePointer(
        child: SafeArea(
          child: Center(
            child: Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 320),
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isError
                      ? Theme.of(
                          context,
                        ).colorScheme.errorContainer.withValues(alpha: 0.94)
                      : Theme.of(context).colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: isError
                        ? Theme.of(context).colorScheme.onErrorContainer
                        : Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(_messageOverlayEntry!);
    Future<void>.delayed(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      _removeMessageOverlay();
    });
  }

  Future<void> _showCenteredWarning(String message) async {
    await showDialog<void>(
      context: context,
      builder: (warningContext) {
        return AlertDialog(
          title: const Text('Permission required'),
          content: Text(message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(warningContext).pop(),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  void _saveAfterChange(VoidCallback update, {bool debounce = false}) {
    setState(update);
    if (debounce) {
      _scheduleAutoSave();
      return;
    }
    unawaited(_saveCurrentSettings());
  }

  void _scheduleAutoSave() {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      unawaited(_saveCurrentSettings());
    });
  }

  AppSettings? _draftSettings({bool showValidationError = true}) {
    final validationError = _validateSettingsInput();
    if (validationError != null) {
      if (showValidationError) {
        _showMessage(validationError, isError: true);
      }
      return null;
    }

    final current = AppSettingsStore.instance.settings;
    final standaloneSeconds = _readDurationSeconds(
      hoursController: _standaloneHoursController,
      minutesController: _standaloneMinutesController,
      secondsController: _standaloneSecondsController,
    );
    final taskWorkSeconds = _readDurationSeconds(
      hoursController: _taskHoursController,
      minutesController: _taskMinutesController,
      secondsController: _taskSecondsController,
    );
    final aiSessionSeconds = _readDurationSeconds(
      hoursController: _aiHoursController,
      minutesController: _aiMinutesController,
      secondsController: _aiSecondsController,
    );
    final aiBreakSeconds = _readDurationSeconds(
      hoursController: _aiBreakHoursController,
      minutesController: _aiBreakMinutesController,
      secondsController: _aiBreakSecondsController,
    );
    final customColorValue = _palette == AppPaletteSetting.custom
        ? _readCustomColorValue()
        : null;

    return current.copyWith(
      theme: _theme,
      palette: _palette,
      customSeedColorValue: customColorValue,
      clearCustomSeedColor: _palette != AppPaletteSetting.custom,
      defaultStandaloneTimerSeconds: standaloneSeconds,
      defaultTaskWorkTimeSeconds: taskWorkSeconds,
      defaultTaskFilterCompletion: _taskCompletionFilter,
      defaultTaskFilterCategoryIds: const <String>{},
      defaultHistoryFilterCategory: _historyCategoryFilter,
      defaultFocusModeEnabled: _defaultFocusModeEnabled,
      defaultFocusModeStrictMode: _defaultFocusStrictMode,
      defaultFocusModeUseDoNotDisturb: _defaultFocusUseDoNotDisturb,
      defaultFocusModeTargetRingerMode: _defaultFocusRingerMode.platformValue,
      defaultFocusModeBlockedApps: _defaultFocusBlockedApps,
      defaultAiPlanSessionSeconds: aiSessionSeconds,
      defaultAiPlanBreakSeconds: aiBreakSeconds,
      defaultAiPlanPersonalPreference: _aiPreferenceController.text.trim(),
      defaultHomeFeedFilter: _defaultHomeFeedFilter,
      defaultHomeFeedCustomUpcomingDays: _defaultHomeFeedFilter.usesCustomDays
          ? AppSettings.clampHomeFeedCustomUpcomingDays(
              int.parse(_homeFeedUpcomingDaysController.text.trim()),
            )
          : current.defaultHomeFeedCustomUpcomingDays,
      selectedSkinPackageId: _selectedSkinPackageId,
    );
  }

  Future<void> _saveCurrentSettings({bool showSuccess = false}) async {
    _autoSaveTimer?.cancel();
    final next = _draftSettings();
    if (next == null) return;

    final requestId = ++_saveRequestId;
    final current = AppSettingsStore.instance.settings;
    final skinPackageChanged =
        current.selectedSkinPackageId != next.selectedSkinPackageId;
    final previousSkinPackageSummary = _skinPackageSelectionSummary(
      skinPackageId: current.selectedSkinPackageId,
    );
    final nextSkinPackageSummary = _skinPackageSelectionSummary(
      skinPackageId: next.selectedSkinPackageId,
    );

    setState(() {
      _isSaving = true;
    });
    try {
      await UserSettingsService.instance.updateSettings(next);
      await FocusModeStore.instance.applyDefaultsFromUserSettings();
      if (skinPackageChanged) {
        await HistoryService.instance.logAvatarCustomization(
          action: 'equip',
          detail: 'Applied skin package selection from User Settings.',
          previousValue: previousSkinPackageSummary,
          newValue: nextSkinPackageSummary,
          extra: <String, dynamic>{'skinPackageId': next.selectedSkinPackageId},
        );
      }
      if (!mounted) return;
      if (showSuccess) {
        _showMessage('Settings saved.');
      }
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not save settings.', isError: true);
    } finally {
      if (mounted && requestId == _saveRequestId) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _resetSettings() async {
    _autoSaveTimer?.cancel();
    setState(() {
      _isSaving = true;
    });
    try {
      await UserSettingsService.instance.resetToDefaults();
      if (!mounted) return;
      setState(() {
        _loadFromStore();
      });
      _showMessage('Settings reset to defaults.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not reset settings.', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _changePassword() async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (_) => const ChangePasswordDialog(),
    );
    if (updated != true || !mounted) return;
    _showMessage('Password changed successfully.');
  }

  Future<void> _addEmailSignIn() async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (_) => const AddEmailSignInDialog(),
    );
    if (updated != true || !mounted) return;
    setState(() {});
    _showMessage('Email sign-in added successfully.');
  }

  Future<void> _changeEmail() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const ChangeEmailDialog(),
    );
  }

  Future<void> _sendVerificationEmailForGoogleDisconnect() async {
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      if (!mounted) return;
      _showMessage(
        'Sending verification email requires an internet connection.',
        isError: true,
      );
      return;
    }

    try {
      await AuthPasswordService.instance.sendVerificationEmail();
      if (!mounted) return;
      _showMessage('Verification email sent.');
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      _showMessage(
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Could not send verification email (${error.code}).',
        isError: true,
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not send verification email.', isError: true);
    }
  }

  Future<void> _connectGoogleAccount() async {
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      if (!mounted) return;
      _showMessage(
        'Connecting Google requires an internet connection.',
        isError: true,
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showMessage('No signed-in account found.', isError: true);
      return;
    }
    if (GoogleAuthService.isGoogleLinked(user)) {
      _showMessage('Google is already connected.');
      return;
    }

    setState(() {
      _isConnectingGoogle = true;
    });

    try {
      final draft = await GoogleAuthService.instance.requestGoogleCredential();
      if (draft == null) {
        return;
      }

      final currentEmail = user.email?.trim();
      final googleEmail = draft.email?.trim();
      final emailsDiffer =
          currentEmail?.isNotEmpty == true &&
          googleEmail?.isNotEmpty == true &&
          currentEmail!.toLowerCase() != googleEmail!.toLowerCase();
      if (emailsDiffer && mounted) {
        final confirmed = await _confirmDifferentGoogleEmail(
          currentEmail: currentEmail,
          googleEmail: googleEmail,
        );
        if (!confirmed) return;
      }

      await GoogleAuthService.instance.linkCurrentUserWithGoogle(draft);
      if (!mounted) return;
      setState(() {});
      _showMessage('Google connected to this account.');
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      _showMessage(_googleLinkErrorMessage(error), isError: true);
    } on StateError catch (error) {
      if (!mounted) return;
      _showMessage(error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not connect Google.', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isConnectingGoogle = false;
        });
      }
    }
  }

  Future<void> _disconnectGoogleAccount() async {
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      if (!mounted) return;
      _showMessage(
        'Disconnecting Google requires an internet connection.',
        isError: true,
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showMessage('No signed-in account found.', isError: true);
      return;
    }
    if (!GoogleAuthService.canDisconnectGoogle(user)) {
      final message = GoogleAuthService.hasEmailSignIn(user)
          ? 'Verify your email before disconnecting Google.'
          : 'Add email sign-in before disconnecting Google.';
      _showMessage(message);
      return;
    }

    final confirmed = await _confirmDisconnectGoogle();
    if (!confirmed || !mounted) return;

    setState(() {
      _isDisconnectingGoogle = true;
    });

    try {
      await GoogleAuthService.instance.disconnectGoogleFromCurrentUser();
      if (!mounted) return;
      setState(() {});
      _showMessage('Google disconnected from this account.');
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      _showMessage(_googleDisconnectErrorMessage(error), isError: true);
    } on StateError catch (error) {
      if (!mounted) return;
      _showMessage(error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not disconnect Google.', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isDisconnectingGoogle = false;
        });
      }
    }
  }

  Future<bool> _confirmDifferentGoogleEmail({
    required String currentEmail,
    required String googleEmail,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Connect different email?'),
          content: Text(
            'This account uses $currentEmail, but the selected Google account is $googleEmail.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Connect'),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  Future<bool> _confirmDisconnectGoogle() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Disconnect Google?'),
          content: const Text(
            'Verified email sign-in will still work for this account.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Disconnect'),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  String _googleLinkErrorMessage(FirebaseAuthException error) {
    return switch (error.code) {
      'credential-already-in-use' =>
        'That Google account is already connected to another FocusBloom account.',
      'provider-already-linked' => 'Google is already connected.',
      'account-exists-with-different-credential' =>
        'A different sign-in method already exists for that Google email.',
      'network-request-failed' =>
        'Connecting Google needs an internet connection.',
      _ =>
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Could not connect Google (${error.code}).',
    };
  }

  String _googleDisconnectErrorMessage(FirebaseAuthException error) {
    return switch (error.code) {
      'no-such-provider' => 'Google is already disconnected.',
      'requires-recent-login' => 'Sign in again before disconnecting Google.',
      'network-request-failed' =>
        'Disconnecting Google needs an internet connection.',
      _ =>
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Could not disconnect Google (${error.code}).',
    };
  }

  String _googleConnectionSubtitle({
    required bool isOffline,
    required bool isConnected,
    required bool canDisconnect,
    required String? googleEmail,
  }) {
    if (isConnected) {
      if (_isDisconnectingGoogle) {
        return 'Disconnecting Google...';
      }
      if (!canDisconnect) {
        return googleEmail?.isNotEmpty == true
            ? 'Connected as $googleEmail.'
            : 'Google is the sign-in method for this account.';
      }
      return googleEmail?.isNotEmpty == true
          ? 'Connected as $googleEmail.'
          : 'Google is connected to this account.';
    }
    if (_isConnectingGoogle) {
      return 'Connecting Google...';
    }
    return isOffline
        ? 'Requires an internet connection.'
        : 'Connect Google as another way to sign in.';
  }

  Future<void> _deleteAccount() async {
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const DeleteAccountDialog(),
    );
    if (deleted != true) return;

    await TaskNotificationService.instance.stop();
    UserGoldService.instance.stopGoldSync();
    UserSettingsService.instance.stopSync();
    AppGoldStore.instance.reset();
    AppLifeStore.instance.reset();
    AppSettingsStore.instance.reset();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _logout() async {
    final isOffline = AppConnectivityStore.instance.isOffline;
    if (isOffline) {
      final confirmed = await showOfflineLogoutConfirmationDialog(context);
      if (!confirmed) return;
    }
    final logoutHistory = HistoryService.instance.logSessionEvent(
      action: 'logout',
      email: FirebaseAuth.instance.currentUser?.email,
    );
    if (isOffline) {
      unawaited(logoutHistory.catchError((_) {}));
    } else {
      await logoutHistory;
    }
    await FirebaseAuth.instance.signOut();
    await TaskNotificationService.instance.stop();
    UserGoldService.instance.stopGoldSync();
    UserSettingsService.instance.stopSync();
    AppGoldStore.instance.reset();
    AppLifeStore.instance.reset();
    AppSettingsStore.instance.reset();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Widget _settingsListCard({
    Key? key,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
    Color? color,
  }) {
    final theme = Theme.of(context);
    final effectiveColor = color ?? theme.colorScheme.onSurface;
    return Card(
      key: key,
      child: ListTile(
        leading: Icon(icon, color: effectiveColor),
        title: Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(color: effectiveColor),
        ),
        subtitle: Text(subtitle),
        enabled: onTap != null,
        onTap: onTap,
      ),
    );
  }

  Widget _rgbInput({
    required TextEditingController controller,
    required String label,
  }) {
    return Expanded(
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
        onChanged: (_) => _setCustomColorFromRgbInputs(),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _timeBox({
    required TextEditingController controller,
    required String label,
  }) {
    return Expanded(
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(2),
        ],
        onChanged: (_) => _scheduleAutoSave(),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          hintText: '00',
        ),
      ),
    );
  }

  Widget _durationInputRow({
    required TextEditingController hoursController,
    required TextEditingController minutesController,
    required TextEditingController secondsController,
  }) {
    return Row(
      children: [
        _timeBox(controller: hoursController, label: 'HH'),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Text(':'),
        ),
        _timeBox(controller: minutesController, label: 'MM'),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Text(':'),
        ),
        _timeBox(controller: secondsController, label: 'SS'),
      ],
    );
  }

  void _syncSkinPackageSelectionWithInventory(AvatarInventory inventory) {
    final ownedSkinPackageIds = inventory.ownedSkinPackageIds.toList(
      growable: false,
    )..sort();
    if (ownedSkinPackageIds.isEmpty) return;
    final preferredSkinPackage =
        ownedSkinPackageIds.contains(_selectedSkinPackageId)
        ? _selectedSkinPackageId
        : ownedSkinPackageIds.first;

    if (preferredSkinPackage == _selectedSkinPackageId) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _selectedSkinPackageId = preferredSkinPackage;
      });
    });
  }

  Future<void> _openOwnedSkins(AvatarInventory inventory) async {
    final selection = SkinPackageSelectionDraft(
      skinPackageId: _selectedSkinPackageId,
    );

    final result = await Navigator.of(context).push<SkinPackageSelectionDraft>(
      MaterialPageRoute<SkinPackageSelectionDraft>(
        builder: (_) => OwnedSkinsScreen(selection: selection),
      ),
    );

    if (result == null || !mounted) return;
    setState(() {
      _selectedSkinPackageId = result.skinPackageId;
    });
    unawaited(
      AvatarAssetPreloader.instance
          .preloadSkinPackage(
            context,
            skinPackageId: result.skinPackageId,
            minimumDuration: Duration.zero,
          )
          .catchError((_) {}),
    );
    unawaited(_saveCurrentSettings());
  }

  Widget _buildSectionIndex() {
    const sections = <_SettingsSection>[
      _SettingsSection.profile,
      _SettingsSection.account,
      _SettingsSection.focusMode,
      _SettingsSection.appearance,
      _SettingsSection.timerDefaults,
      _SettingsSection.taskDefaults,
      _SettingsSection.historyDefaults,
      _SettingsSection.aiDefaults,
      _SettingsSection.homeFeedDefaults,
      _SettingsSection.avatar,
    ];

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: sections.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final section = sections[index];
        return _settingsListCard(
          icon: section.icon,
          title: section.title,
          subtitle: section.subtitle,
          onTap: () {
            if (section == _SettingsSection.profile) {
              Navigator.of(context).pushNamed(AppRoutes.profile);
              return;
            }
            setState(() {
              _activeSection = section;
            });
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeSection = _activeSection;
    return PopScope(
      canPop: activeSection == null,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _activeSection == null) return;
        setState(() {
          _activeSection = null;
        });
      },
      child: AppScaffold(
        title: activeSection?.title ?? 'User Settings',
        currentRoute: AppRoutes.settings,
        onSelectedDrawerRouteTap: (route) {
          if (route != AppRoutes.settings || _activeSection == null) return;
          setState(() {
            _activeSection = null;
          });
        },
        onBlockedBack: () {
          if (_activeSection == null) return;
          setState(() {
            _activeSection = null;
          });
        },
        body: SafeArea(
          child: activeSection == null
              ? _buildSectionIndex()
              : Scrollbar(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (activeSection == _SettingsSection.account) ...[
                          AnimatedBuilder(
                            animation: AppConnectivityStore.instance,
                            builder: (context, _) {
                              final isOffline =
                                  AppConnectivityStore.instance.isOffline;
                              final user = FirebaseAuth.instance.currentUser;
                              final hasEmailSignIn =
                                  GoogleAuthService.hasEmailSignIn(user);
                              final hasVerifiedEmail =
                                  user?.emailVerified == true;
                              final googleConnected =
                                  GoogleAuthService.isGoogleLinked(user);
                              final canDisconnectGoogle =
                                  GoogleAuthService.canDisconnectGoogle(user);
                              final googleEmail =
                                  GoogleAuthService.connectedGoogleEmail(user);
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (isOffline) ...[
                                    const OfflineNotice(
                                      title: 'Account changes unavailable',
                                      message:
                                          'Changing your password, email, Google connection, or deleting your account requires an internet connection.',
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  _settingsListCard(
                                    icon: Icons.lock_reset_outlined,
                                    title: 'Change Password',
                                    subtitle: isOffline
                                        ? 'Requires an internet connection.'
                                        : hasEmailSignIn
                                        ? 'Update the password for this account.'
                                        : 'Add email sign-in before changing it.',
                                    onTap: isOffline || !hasEmailSignIn
                                        ? null
                                        : _changePassword,
                                  ),
                                  const SizedBox(height: 8),
                                  _settingsListCard(
                                    icon: Icons.alternate_email_outlined,
                                    title: 'Change Email',
                                    subtitle: isOffline
                                        ? 'Requires an internet connection.'
                                        : hasEmailSignIn
                                        ? 'Send a verification link for a new email.'
                                        : 'Add email sign-in before changing email.',
                                    onTap: isOffline || !hasEmailSignIn
                                        ? null
                                        : _changeEmail,
                                  ),
                                  const SizedBox(height: 8),
                                  _settingsListCard(
                                    key: const Key('connect_google_button'),
                                    icon: googleConnected && canDisconnectGoogle
                                        ? Icons.link_off_outlined
                                        : googleConnected
                                        ? Icons.verified_user_outlined
                                        : Icons.g_mobiledata_rounded,
                                    title:
                                        googleConnected && canDisconnectGoogle
                                        ? 'Disconnect Google'
                                        : googleConnected
                                        ? 'Google Connected'
                                        : 'Connect Google',
                                    subtitle: _googleConnectionSubtitle(
                                      isOffline: isOffline,
                                      isConnected: googleConnected,
                                      canDisconnect: canDisconnectGoogle,
                                      googleEmail: googleEmail,
                                    ),
                                    onTap: isOffline
                                        ? null
                                        : googleConnected
                                        ? canDisconnectGoogle &&
                                                  !_isDisconnectingGoogle
                                              ? _disconnectGoogleAccount
                                              : null
                                        : _isConnectingGoogle
                                        ? null
                                        : _connectGoogleAccount,
                                  ),
                                  if (googleConnected &&
                                      !canDisconnectGoogle) ...[
                                    const SizedBox(height: 8),
                                    _settingsListCard(
                                      key: const Key(
                                        'add_email_sign_in_button',
                                      ),
                                      icon: hasEmailSignIn
                                          ? Icons.mark_email_read_outlined
                                          : Icons.alternate_email_outlined,
                                      title: hasEmailSignIn
                                          ? 'Verify Email'
                                          : 'Add Email Sign-In',
                                      subtitle: isOffline
                                          ? 'Requires an internet connection.'
                                          : hasEmailSignIn && !hasVerifiedEmail
                                          ? 'Verify your email before disconnecting Google.'
                                          : 'Add verified email sign-in before disconnecting Google.',
                                      onTap: isOffline
                                          ? null
                                          : hasEmailSignIn && !hasVerifiedEmail
                                          ? _sendVerificationEmailForGoogleDisconnect
                                          : hasEmailSignIn
                                          ? null
                                          : _addEmailSignIn,
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  _settingsListCard(
                                    key: const Key('logout_button'),
                                    icon: Icons.logout,
                                    title: 'Log Out',
                                    subtitle:
                                        'End the current session on this device.',
                                    onTap: _logout,
                                  ),
                                  const SizedBox(height: 8),
                                  _settingsListCard(
                                    key: const Key('delete_account_button'),
                                    icon: Icons.delete_forever_outlined,
                                    title: 'Delete Account',
                                    subtitle: isOffline
                                        ? 'Requires an internet connection.'
                                        : 'Permanently delete your account and saved data.',
                                    onTap: isOffline ? null : _deleteAccount,
                                    color: theme.colorScheme.error,
                                  ),
                                  const SizedBox(height: 8),
                                  _settingsListCard(
                                    icon: Icons.restart_alt_outlined,
                                    title: 'Reset Settings',
                                    subtitle: 'Restore default preferences.',
                                    onTap: _isSaving ? null : _resetSettings,
                                    color: theme.colorScheme.error,
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                        if (activeSection == _SettingsSection.focusMode) ...[
                          AnimatedBuilder(
                            animation: FocusModeStore.instance,
                            builder: (context, _) {
                              final store = FocusModeStore.instance;
                              final availableApps = store.availableApps;

                              final draft = FocusModeSettingsDraft(
                                enabled: _defaultFocusModeEnabled,
                                strictMode: _defaultFocusStrictMode,
                                useDoNotDisturb: _defaultFocusUseDoNotDisturb,
                                targetRingerMode: _defaultFocusRingerMode,
                                blockedApps: _defaultFocusBlockedApps,
                              );

                              return FocusModeSettingsSection(
                                draft: draft,
                                availableApps: availableApps,
                                currentDeviceMode:
                                    store.currentDeviceRingerMode,
                                hasDoNotDisturbPermission:
                                    store.hasDoNotDisturbPermission,
                                hasAppBlockingPermission:
                                    store.hasAppBlockingPermission,
                                showEnabledToggle: true,
                                enforcePermissionOnSelection: false,
                                onChanged: (next) {
                                  _saveAfterChange(() {
                                    _defaultFocusModeEnabled = next.enabled;
                                    _defaultFocusStrictMode = next.strictMode;
                                    _defaultFocusUseDoNotDisturb =
                                        next.useDoNotDisturb;
                                    _defaultFocusRingerMode =
                                        next.targetRingerMode;
                                    _defaultFocusBlockedApps = next.blockedApps;
                                  });
                                },
                                onOpenDoNotDisturbSettings: () async {
                                  await store
                                      .openDoNotDisturbPermissionSettings();
                                  if (!context.mounted) return;
                                  await store.refreshDeviceState(
                                    includeAvailableApps: true,
                                  );
                                },
                                onOpenAppBlockingSettings: () async {
                                  await store
                                      .openAppBlockingPermissionSettings();
                                  if (!context.mounted) return;
                                  await store.refreshDeviceState(
                                    includeAvailableApps: true,
                                  );
                                },
                                onPermissionWarning: _showCenteredWarning,
                              );
                            },
                          ),
                        ],
                        if (activeSection == _SettingsSection.appearance) ...[
                          DropdownButtonFormField<AppThemeSetting>(
                            initialValue: _theme,
                            decoration: const InputDecoration(
                              labelText: 'Theme Mode',
                              border: OutlineInputBorder(),
                            ),
                            items: AppThemeSetting.values
                                .map(
                                  (item) => DropdownMenuItem<AppThemeSetting>(
                                    value: item,
                                    child: Text(item.label),
                                  ),
                                )
                                .toList(growable: false),
                            onChanged: (value) {
                              if (value == null) return;
                              _saveAfterChange(() {
                                _theme = value;
                              });
                            },
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<AppPaletteSetting>(
                            initialValue: _palette,
                            decoration: const InputDecoration(
                              labelText: 'Palette',
                              border: OutlineInputBorder(),
                            ),
                            items: AppPaletteSetting.values
                                .map(
                                  (item) => DropdownMenuItem<AppPaletteSetting>(
                                    value: item,
                                    child: Text(item.label),
                                  ),
                                )
                                .toList(growable: false),
                            onChanged: (value) {
                              if (value == null) return;
                              _saveAfterChange(() {
                                _palette = value;
                                if (_palette != AppPaletteSetting.custom) {
                                  _selectedCustomColor = _palette.seedColor;
                                  _setRgbFromColor(_palette.seedColor);
                                }
                              });
                            },
                          ),
                          if (_palette == AppPaletteSetting.custom) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 48,
                                        height: 48,
                                        decoration: BoxDecoration(
                                          color: _selectedCustomColor,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          border: Border.all(
                                            color: theme
                                                .colorScheme
                                                .outlineVariant,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          'Custom Color',
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      _rgbInput(
                                        controller: _redController,
                                        label: 'R',
                                      ),
                                      const SizedBox(width: 8),
                                      _rgbInput(
                                        controller: _greenController,
                                        label: 'G',
                                      ),
                                      const SizedBox(width: 8),
                                      _rgbInput(
                                        controller: _blueController,
                                        label: 'B',
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  ColorPicker(
                                    pickerColor: _selectedCustomColor,
                                    onColorChanged: _setCustomColor,
                                    enableAlpha: false,
                                    displayThumbColor: true,
                                    labelTypes: const [],
                                    pickerAreaHeightPercent: 0.72,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                        if (activeSection == _SettingsSection.timerDefaults ||
                            activeSection == _SettingsSection.taskDefaults ||
                            activeSection == _SettingsSection.historyDefaults ||
                            activeSection == _SettingsSection.aiDefaults ||
                            activeSection ==
                                _SettingsSection.homeFeedDefaults) ...[
                          if (activeSection == _SettingsSection.timerDefaults)
                            Text(
                              'Standalone Timer Duration',
                              style: theme.textTheme.labelLarge,
                            ),
                          if (activeSection == _SettingsSection.timerDefaults)
                            const SizedBox(height: 8),
                          if (activeSection == _SettingsSection.timerDefaults)
                            _durationInputRow(
                              hoursController: _standaloneHoursController,
                              minutesController: _standaloneMinutesController,
                              secondsController: _standaloneSecondsController,
                            ),
                          if (activeSection == _SettingsSection.taskDefaults)
                            Text(
                              'Task Work Duration',
                              style: theme.textTheme.labelLarge,
                            ),
                          if (activeSection == _SettingsSection.taskDefaults)
                            const SizedBox(height: 8),
                          if (activeSection == _SettingsSection.taskDefaults)
                            _durationInputRow(
                              hoursController: _taskHoursController,
                              minutesController: _taskMinutesController,
                              secondsController: _taskSecondsController,
                            ),
                          if (activeSection == _SettingsSection.taskDefaults)
                            const SizedBox(height: 16),
                          if (activeSection == _SettingsSection.taskDefaults)
                            CompletionFilterDropdown(
                              value: _taskCompletionFilter,
                              labelText: 'Task List Filter',
                              onChanged: (value) {
                                _saveAfterChange(() {
                                  _taskCompletionFilter = value;
                                });
                              },
                            ),
                          if (activeSection == _SettingsSection.historyDefaults)
                            HistoryCategoryFilterDropdown(
                              value: _historyCategoryFilter,
                              labelText: 'History Category Filter',
                              onChanged: (value) {
                                _saveAfterChange(() {
                                  _historyCategoryFilter = value;
                                });
                              },
                            ),
                          if (activeSection == _SettingsSection.aiDefaults)
                            Text(
                              'Preferred Work Duration',
                              style: theme.textTheme.labelLarge,
                            ),
                          if (activeSection == _SettingsSection.aiDefaults)
                            const SizedBox(height: 8),
                          if (activeSection == _SettingsSection.aiDefaults)
                            _durationInputRow(
                              hoursController: _aiHoursController,
                              minutesController: _aiMinutesController,
                              secondsController: _aiSecondsController,
                            ),
                          if (activeSection == _SettingsSection.aiDefaults)
                            const SizedBox(height: 16),
                          if (activeSection == _SettingsSection.aiDefaults)
                            Text(
                              'Preferred Break Duration',
                              style: theme.textTheme.labelLarge,
                            ),
                          if (activeSection == _SettingsSection.aiDefaults)
                            const SizedBox(height: 8),
                          if (activeSection == _SettingsSection.aiDefaults)
                            _durationInputRow(
                              hoursController: _aiBreakHoursController,
                              minutesController: _aiBreakMinutesController,
                              secondsController: _aiBreakSecondsController,
                            ),
                          if (activeSection == _SettingsSection.aiDefaults)
                            const SizedBox(height: 16),
                          if (activeSection == _SettingsSection.aiDefaults)
                            TextField(
                              controller: _aiPreferenceController,
                              minLines: 2,
                              maxLines: 4,
                              textInputAction: TextInputAction.newline,
                              decoration: const InputDecoration(
                                labelText: 'Personal Preference',
                                hintText:
                                    'Example: Keep tasks short and add review time.',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) => _scheduleAutoSave(),
                            ),
                          if (activeSection ==
                              _SettingsSection.homeFeedDefaults)
                            HomeFeedFilterSelector(
                              filter: _defaultHomeFeedFilter,
                              customDaysController:
                                  _homeFeedUpcomingDaysController,
                              onFilterChanged: (value) {
                                _saveAfterChange(() {
                                  _defaultHomeFeedFilter = value;
                                  if (value.usesCustomDays &&
                                      _homeFeedUpcomingDaysController.text
                                          .trim()
                                          .isEmpty) {
                                    _homeFeedUpcomingDaysController.text =
                                        _defaultHomeFeedCustomUpcomingDays
                                            .toString();
                                  }
                                });
                              },
                              onCustomDaysChanged: (_) => _scheduleAutoSave(),
                            ),
                        ],
                        if (activeSection == _SettingsSection.avatar) ...[
                          StreamBuilder<AvatarInventory>(
                            stream: AvatarInventoryService.instance
                                .watchInventory(),
                            builder: (context, inventorySnapshot) {
                              final hasInventory = inventorySnapshot.hasData;
                              final inventory =
                                  inventorySnapshot.data ??
                                  AvatarInventory.defaults;
                              if (hasInventory) {
                                _syncSkinPackageSelectionWithInventory(
                                  inventory,
                                );
                              }

                              final ownedSkinPackageIds =
                                  inventory.ownedSkinPackageIds.toList(
                                    growable: false,
                                  )..sort();
                              final selectedSkinPackage =
                                  ownedSkinPackageIds.contains(
                                    _selectedSkinPackageId,
                                  )
                                  ? _selectedSkinPackageId
                                  : (ownedSkinPackageIds.isNotEmpty
                                        ? ownedSkinPackageIds.first
                                        : AvatarAssetCatalog
                                              .defaultSkinPackageId);

                              final skinPackageName =
                                  AvatarShopCatalog.skinPackageName(
                                    selectedSkinPackage,
                                  );

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.surfaceContainer,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: theme.colorScheme.outlineVariant,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          'Equipped Skin',
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          skinPackageName,
                                          style: theme.textTheme.headlineSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                        const SizedBox(height: 16),
                                        AvatarStatePreviewColumn(
                                          skinPackageId: selectedSkinPackage,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  FilledButton.icon(
                                    onPressed: ownedSkinPackageIds.isEmpty
                                        ? null
                                        : () => _openOwnedSkins(inventory),
                                    icon: const Icon(
                                      Icons.account_circle_outlined,
                                    ),
                                    label: const Text('Change Skin'),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
