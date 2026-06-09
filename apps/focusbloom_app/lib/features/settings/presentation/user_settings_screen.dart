import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/avatar/avatar_inventory_service.dart';
import '../../../shared/avatar/avatar_shop_catalog.dart';
import '../../../shared/data/user_gold_service.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/data/task_notification_service.dart';
import '../../../shared/data/user_settings_service.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/models/avatar_selection_draft.dart';
import '../../../shared/models/history_event.dart';
import '../../../shared/models/task_list_filter.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/avatar_square_tile.dart';
import '../../../shared/presentation/widgets/change_email_dialog.dart';
import '../../../shared/presentation/widgets/change_password_dialog.dart';
import '../../../shared/presentation/widgets/filter_dropdowns.dart';
import '../../../shared/presentation/widgets/focus_mode_settings_dialog.dart';
import '../../../shared/presentation/widgets/offline_logout_confirmation_dialog.dart';
import '../../../shared/presentation/widgets/offline_notice.dart';
import '../../../shared/state/app_connectivity_store.dart';
import '../../../shared/state/app_gold_store.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/focus_mode_store.dart';
import 'owned_avatars_screen.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

class UserSettingsScreen extends StatefulWidget {
  const UserSettingsScreen({super.key});

  @override
  State<UserSettingsScreen> createState() => _UserSettingsScreenState();
}

enum _SettingsSection {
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
    _SettingsSection.account => 'Password, email, logout, and reset.',
    _SettingsSection.focusMode => 'Default focus mode rules and blocked apps.',
    _SettingsSection.appearance => 'Theme mode and color palette.',
    _SettingsSection.timerDefaults => 'Standalone timer default duration.',
    _SettingsSection.taskDefaults => 'Task timer and task list defaults.',
    _SettingsSection.historyDefaults => 'Default history view filter.',
    _SettingsSection.aiDefaults => 'Preferred AI planning context.',
    _SettingsSection.homeFeedDefaults => 'Home task feed display rules.',
    _SettingsSection.avatar => 'Equipped avatar and state variants.',
  };

  IconData get icon => switch (this) {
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
  late bool _defaultHomeFeedShowAllTasks;
  late int _defaultHomeFeedUpcomingDays;
  late bool _defaultHomeFeedShowCompletedToday;
  late String _selectedAvatarId;
  late String _selectedIdleVariant;
  late String _selectedFocusedVariant;
  late String _selectedCelebratingVariant;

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
    _defaultHomeFeedShowAllTasks = settings.defaultHomeFeedShowAllTasks;
    _defaultHomeFeedUpcomingDays = settings.defaultHomeFeedUpcomingDays;
    _defaultHomeFeedShowCompletedToday =
        settings.defaultHomeFeedShowCompletedToday;
    _homeFeedUpcomingDaysController.text = _defaultHomeFeedShowAllTasks
        ? ''
        : _defaultHomeFeedUpcomingDays.toString();
    _selectedAvatarId = settings.selectedAvatarId;
    _selectedIdleVariant = settings.selectedIdleVariant;
    _selectedFocusedVariant = settings.selectedFocusedVariant;
    _selectedCelebratingVariant = settings.selectedCelebratingVariant;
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

    if (!_defaultHomeFeedShowAllTasks) {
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

  String _avatarSelectionSummary({
    required String avatarId,
    required String idleVariant,
    required String focusedVariant,
    required String celebratingVariant,
  }) {
    final avatarName = AvatarShopCatalog.avatarName(avatarId);
    final idleLabel = AvatarShopCatalog.variantLabel(
      avatarId: avatarId,
      state: AvatarVisualState.idle,
      variant: idleVariant,
    );
    final focusedLabel = AvatarShopCatalog.variantLabel(
      avatarId: avatarId,
      state: AvatarVisualState.focused,
      variant: focusedVariant,
    );
    final celebratingLabel = AvatarShopCatalog.variantLabel(
      avatarId: avatarId,
      state: AvatarVisualState.celebrating,
      variant: celebratingVariant,
    );
    return '$avatarName (idle: $idleLabel, focused: $focusedLabel, celebrating: $celebratingLabel)';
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
      defaultHomeFeedShowAllTasks: _defaultHomeFeedShowAllTasks,
      defaultHomeFeedUpcomingDays: _defaultHomeFeedShowAllTasks
          ? current.defaultHomeFeedUpcomingDays
          : int.parse(_homeFeedUpcomingDaysController.text.trim()),
      defaultHomeFeedShowCompletedToday: _defaultHomeFeedShowCompletedToday,
      selectedAvatarId: _selectedAvatarId,
      selectedIdleVariant: _selectedIdleVariant,
      selectedFocusedVariant: _selectedFocusedVariant,
      selectedCelebratingVariant: _selectedCelebratingVariant,
    );
  }

  Future<void> _saveCurrentSettings({bool showSuccess = false}) async {
    _autoSaveTimer?.cancel();
    final next = _draftSettings();
    if (next == null) return;

    final requestId = ++_saveRequestId;
    final current = AppSettingsStore.instance.settings;
    final avatarChanged =
        current.selectedAvatarId != next.selectedAvatarId ||
        current.selectedIdleVariant != next.selectedIdleVariant ||
        current.selectedFocusedVariant != next.selectedFocusedVariant ||
        current.selectedCelebratingVariant != next.selectedCelebratingVariant;
    final previousAvatarSummary = _avatarSelectionSummary(
      avatarId: current.selectedAvatarId,
      idleVariant: current.selectedIdleVariant,
      focusedVariant: current.selectedFocusedVariant,
      celebratingVariant: current.selectedCelebratingVariant,
    );
    final nextAvatarSummary = _avatarSelectionSummary(
      avatarId: next.selectedAvatarId,
      idleVariant: next.selectedIdleVariant,
      focusedVariant: next.selectedFocusedVariant,
      celebratingVariant: next.selectedCelebratingVariant,
    );

    setState(() {
      _isSaving = true;
    });
    try {
      await UserSettingsService.instance.updateSettings(next);
      await FocusModeStore.instance.applyDefaultsFromUserSettings();
      if (avatarChanged) {
        await HistoryService.instance.logAvatarCustomization(
          action: 'equip',
          detail: 'Applied avatar selection from User Settings.',
          previousValue: previousAvatarSummary,
          newValue: nextAvatarSummary,
          extra: <String, dynamic>{
            'avatarId': next.selectedAvatarId,
            'idleVariant': next.selectedIdleVariant,
            'focusedVariant': next.selectedFocusedVariant,
            'celebratingVariant': next.selectedCelebratingVariant,
          },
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

  Future<void> _changeEmail() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const ChangeEmailDialog(),
    );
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

  List<String> _availableVariantsForState({
    required AvatarInventory inventory,
    required String avatarId,
    required AvatarVisualState state,
  }) {
    final variants = inventory
        .variantsForState(avatarId: avatarId, state: state)
        .toList(growable: false);
    variants.sort();
    return variants;
  }

  void _syncAvatarSelectionWithInventory(AvatarInventory inventory) {
    final ownedAvatarIds = inventory.ownedAvatarIds.toList(growable: false)
      ..sort();
    if (ownedAvatarIds.isEmpty) return;
    final preferredAvatar = ownedAvatarIds.contains(_selectedAvatarId)
        ? _selectedAvatarId
        : ownedAvatarIds.first;

    final idleVariants = _availableVariantsForState(
      inventory: inventory,
      avatarId: preferredAvatar,
      state: AvatarVisualState.idle,
    );
    final focusedVariants = _availableVariantsForState(
      inventory: inventory,
      avatarId: preferredAvatar,
      state: AvatarVisualState.focused,
    );
    final celebratingVariants = _availableVariantsForState(
      inventory: inventory,
      avatarId: preferredAvatar,
      state: AvatarVisualState.celebrating,
    );

    final nextIdle = idleVariants.contains(_selectedIdleVariant)
        ? _selectedIdleVariant
        : AvatarAssetCatalog.defaultVariant;
    final nextFocused = focusedVariants.contains(_selectedFocusedVariant)
        ? _selectedFocusedVariant
        : AvatarAssetCatalog.defaultVariant;
    final nextCelebrating =
        celebratingVariants.contains(_selectedCelebratingVariant)
        ? _selectedCelebratingVariant
        : AvatarAssetCatalog.defaultVariant;

    if (preferredAvatar == _selectedAvatarId &&
        nextIdle == _selectedIdleVariant &&
        nextFocused == _selectedFocusedVariant &&
        nextCelebrating == _selectedCelebratingVariant) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _selectedAvatarId = preferredAvatar;
        _selectedIdleVariant = nextIdle;
        _selectedFocusedVariant = nextFocused;
        _selectedCelebratingVariant = nextCelebrating;
      });
    });
  }

  Future<void> _openOwnedAvatars(AvatarInventory inventory) async {
    final selection = AvatarSelectionDraft(
      avatarId: _selectedAvatarId,
      idleVariant: _selectedIdleVariant,
      focusedVariant: _selectedFocusedVariant,
      celebratingVariant: _selectedCelebratingVariant,
    );

    final result = await Navigator.of(context).push<AvatarSelectionDraft>(
      MaterialPageRoute<AvatarSelectionDraft>(
        builder: (_) => OwnedAvatarsScreen(selection: selection),
      ),
    );

    if (result == null || !mounted) return;
    setState(() {
      _selectedAvatarId = result.avatarId;
      _selectedIdleVariant = result.idleVariant;
      _selectedFocusedVariant = result.focusedVariant;
      _selectedCelebratingVariant = result.celebratingVariant;
    });
    unawaited(_saveCurrentSettings());
  }

  Widget _buildSectionIndex() {
    const sections = <_SettingsSection>[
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
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (isOffline) ...[
                                    const OfflineNotice(
                                      title: 'Account changes unavailable',
                                      message:
                                          'Changing your password or email requires an internet connection.',
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  _settingsListCard(
                                    icon: Icons.lock_reset_outlined,
                                    title: 'Change Password',
                                    subtitle: isOffline
                                        ? 'Requires an internet connection.'
                                        : 'Update the password for this account.',
                                    onTap: isOffline ? null : _changePassword,
                                  ),
                                  const SizedBox(height: 8),
                                  _settingsListCard(
                                    icon: Icons.alternate_email_outlined,
                                    title: 'Change Email',
                                    subtitle: isOffline
                                        ? 'Requires an internet connection.'
                                        : 'Send a verification link for a new email.',
                                    onTap: isOffline ? null : _changeEmail,
                                  ),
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
                                onSelectAll: () {
                                  _saveAfterChange(() {
                                    _defaultFocusBlockedApps = availableApps
                                        .map((app) => app.id)
                                        .toSet();
                                  });
                                },
                                onClearAll: () {
                                  _saveAfterChange(() {
                                    _defaultFocusBlockedApps.clear();
                                  });
                                },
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
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Show All Tasks'),
                              subtitle: const Text(
                                'Ignore the upcoming-days limit on Home.',
                              ),
                              value: _defaultHomeFeedShowAllTasks,
                              onChanged: (value) {
                                _saveAfterChange(() {
                                  _defaultHomeFeedShowAllTasks = value;
                                  if (value) {
                                    _homeFeedUpcomingDaysController.text = '';
                                  } else if (_homeFeedUpcomingDaysController
                                      .text
                                      .trim()
                                      .isEmpty) {
                                    _homeFeedUpcomingDaysController.text =
                                        _defaultHomeFeedUpcomingDays.toString();
                                  }
                                });
                              },
                            ),
                          if (activeSection ==
                              _SettingsSection.homeFeedDefaults)
                            const SizedBox(height: 12),
                          if (activeSection ==
                              _SettingsSection.homeFeedDefaults)
                            TextField(
                              controller: _homeFeedUpcomingDaysController,
                              enabled: !_defaultHomeFeedShowAllTasks,
                              decoration: InputDecoration(
                                labelText: 'Upcoming Days',
                                hintText: _defaultHomeFeedShowAllTasks
                                    ? 'All tasks'
                                    : 'Example: 3',
                                border: OutlineInputBorder(),
                              ),
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(3),
                              ],
                              onChanged: (_) => _scheduleAutoSave(),
                            ),
                          if (activeSection ==
                              _SettingsSection.homeFeedDefaults)
                            const SizedBox(height: 12),
                          if (activeSection ==
                              _SettingsSection.homeFeedDefaults)
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Show Completed Today'),
                              subtitle: const Text(
                                'Keep today\'s completed tasks visible on Home.',
                              ),
                              value: _defaultHomeFeedShowCompletedToday,
                              onChanged: (value) {
                                _saveAfterChange(() {
                                  _defaultHomeFeedShowCompletedToday = value;
                                });
                              },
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
                                _syncAvatarSelectionWithInventory(inventory);
                              }

                              final ownedAvatarIds =
                                  inventory.ownedAvatarIds.toList(
                                    growable: false,
                                  )..sort();
                              final selectedAvatar =
                                  ownedAvatarIds.contains(_selectedAvatarId)
                                  ? _selectedAvatarId
                                  : (ownedAvatarIds.isNotEmpty
                                        ? ownedAvatarIds.first
                                        : AvatarAssetCatalog.defaultAvatarId);

                              final idleVariants = _availableVariantsForState(
                                inventory: inventory,
                                avatarId: selectedAvatar,
                                state: AvatarVisualState.idle,
                              );
                              final focusedVariants =
                                  _availableVariantsForState(
                                    inventory: inventory,
                                    avatarId: selectedAvatar,
                                    state: AvatarVisualState.focused,
                                  );
                              final celebratingVariants =
                                  _availableVariantsForState(
                                    inventory: inventory,
                                    avatarId: selectedAvatar,
                                    state: AvatarVisualState.celebrating,
                                  );

                              final selectedIdle =
                                  idleVariants.contains(_selectedIdleVariant)
                                  ? _selectedIdleVariant
                                  : AvatarAssetCatalog.defaultVariant;
                              final selectedFocused =
                                  focusedVariants.contains(
                                    _selectedFocusedVariant,
                                  )
                                  ? _selectedFocusedVariant
                                  : AvatarAssetCatalog.defaultVariant;
                              final selectedCelebrating =
                                  celebratingVariants.contains(
                                    _selectedCelebratingVariant,
                                  )
                                  ? _selectedCelebratingVariant
                                  : AvatarAssetCatalog.defaultVariant;
                              final avatarName = AvatarShopCatalog.avatarName(
                                selectedAvatar,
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
                                          'Equipped Avatar',
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          avatarName,
                                          style: theme.textTheme.headlineSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                        const SizedBox(height: 16),
                                        AvatarStatePreviewColumn(
                                          avatarId: selectedAvatar,
                                          idleVariant: selectedIdle,
                                          focusedVariant: selectedFocused,
                                          celebratingVariant:
                                              selectedCelebrating,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  FilledButton.icon(
                                    onPressed: ownedAvatarIds.isEmpty
                                        ? null
                                        : () => _openOwnedAvatars(inventory),
                                    icon: const Icon(
                                      Icons.account_circle_outlined,
                                    ),
                                    label: const Text('Change Avatar'),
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
