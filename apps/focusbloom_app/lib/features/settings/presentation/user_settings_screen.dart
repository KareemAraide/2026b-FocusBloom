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
import '../../../shared/presentation/widgets/change_password_dialog.dart';
import '../../../shared/presentation/widgets/filter_dropdowns.dart';
import '../../../shared/presentation/widgets/focus_mode_settings_dialog.dart';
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

class _UserSettingsScreenState extends State<UserSettingsScreen> {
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
  late final TextEditingController _homeFeedUpcomingDaysController;
  late final TextEditingController _redController;
  late final TextEditingController _greenController;
  late final TextEditingController _blueController;
  Color _selectedCustomColor = Colors.black;
  String _appSearchQuery = '';

  bool _isSaving = false;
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

  int _clampRgb(TextEditingController controller) {
    final raw = int.tryParse(controller.text.trim()) ?? 0;
    return raw.clamp(0, 255);
  }

  void _sanitizeRgbController(TextEditingController controller) {
    final input = controller.text.trim();
    if (input.isEmpty) return;
    final parsed = int.tryParse(input);
    final normalized = (parsed ?? 0).clamp(0, 255).toString();
    if (controller.text == normalized) return;
    controller.value = TextEditingValue(
      text: normalized,
      selection: TextSelection.collapsed(offset: normalized.length),
    );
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

  Future<void> _saveSettings() async {
    final validationError = _validateSettingsInput();
    if (validationError != null) {
      _showMessage(validationError, isError: true);
      return;
    }

    setState(() {
      _isSaving = true;
    });
    try {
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
      final current = AppSettingsStore.instance.settings;
      final avatarChanged =
          current.selectedAvatarId != _selectedAvatarId ||
          current.selectedIdleVariant != _selectedIdleVariant ||
          current.selectedFocusedVariant != _selectedFocusedVariant ||
          current.selectedCelebratingVariant != _selectedCelebratingVariant;
      final previousAvatarSummary = _avatarSelectionSummary(
        avatarId: current.selectedAvatarId,
        idleVariant: current.selectedIdleVariant,
        focusedVariant: current.selectedFocusedVariant,
        celebratingVariant: current.selectedCelebratingVariant,
      );
      final nextAvatarSummary = _avatarSelectionSummary(
        avatarId: _selectedAvatarId,
        idleVariant: _selectedIdleVariant,
        focusedVariant: _selectedFocusedVariant,
        celebratingVariant: _selectedCelebratingVariant,
      );
      final customColorValue = _palette == AppPaletteSetting.custom
          ? _readCustomColorValue()
          : null;
      final next = current.copyWith(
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
      await UserSettingsService.instance.updateSettings(next);
      await FocusModeStore.instance.applyDefaultsFromUserSettings();
      if (avatarChanged) {
        await HistoryService.instance.logAvatarCustomization(
          action: 'equip',
          detail: 'Applied avatar selection from User Settings.',
          previousValue: previousAvatarSummary,
          newValue: nextAvatarSummary,
          extra: <String, dynamic>{
            'avatarId': _selectedAvatarId,
            'idleVariant': _selectedIdleVariant,
            'focusedVariant': _selectedFocusedVariant,
            'celebratingVariant': _selectedCelebratingVariant,
          },
        );
      }
      if (!mounted) return;
      _showMessage('Settings saved.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not save settings.', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _resetSettings() async {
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

  Future<void> _logout() async {
    await HistoryService.instance.logSessionEvent(
      action: 'logout',
      email: FirebaseAuth.instance.currentUser?.email,
    );
    await FirebaseAuth.instance.signOut();
    await TaskNotificationService.instance.stop();
    UserGoldService.instance.stopGoldSync();
    UserSettingsService.instance.stopSync();
    AppGoldStore.instance.reset();
    AppSettingsStore.instance.reset();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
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

  Widget _rgbBox({
    required TextEditingController controller,
    required String label,
    required bool enabled,
  }) {
    return Expanded(
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        enabled: enabled,
        onChanged: enabled ? (_) => _sanitizeRgbController(controller) : null,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          hintText: '0-255',
        ),
      ),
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
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppScaffold(
      title: 'User Settings',
      currentRoute: AppRoutes.settings,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Account', style: theme.textTheme.titleMedium),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _changePassword,
                              icon: const Icon(Icons.lock_reset_outlined),
                              label: const Text('Change Password'),
                            ),
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              key: const Key('logout_button'),
                              onPressed: _logout,
                              icon: const Icon(Icons.logout),
                              label: const Text('Log out'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: AnimatedBuilder(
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

                            final filteredApps = _appSearchQuery.trim().isEmpty
                                ? availableApps.where(
                                    (app) => draft.blockedApps.contains(app.id),
                                  ).toList()
                                : availableApps.where(
                                    (app) => app.label.toLowerCase().contains(
                                      _appSearchQuery.toLowerCase(),
                                    ),
                                  ).toList();
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Focus Mode Defaults',
                                  style: theme.textTheme.titleMedium,
                                ),
                                
                                const SizedBox(height: 10),
                                const SizedBox(height: 10),
                               

                                const SizedBox(height: 10),
                                FocusModeSettingsSection(
                                  draft: draft,
                                  availableApps: filteredApps,
                                  currentDeviceMode:
                                      store.currentDeviceRingerMode,
                                  hasDoNotDisturbPermission:
                                      store.hasDoNotDisturbPermission,
                                  hasAppBlockingPermission:
                                      store.hasAppBlockingPermission,
                                  showEnabledToggle: true,
                                  enforcePermissionOnSelection: false,
                                  onSearchChanged: (value) {
                                    setState(() {
                                      _appSearchQuery = value;
                                    });
                                  },
                                  onChanged: (next) {
                                    setState(() {
                                      _defaultFocusModeEnabled = next.enabled;
                                      _defaultFocusStrictMode = next.strictMode;
                                      _defaultFocusUseDoNotDisturb =
                                          next.useDoNotDisturb;
                                      _defaultFocusRingerMode =
                                          next.targetRingerMode;
                                      _defaultFocusBlockedApps =
                                          next.blockedApps;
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
                                  setState(() {
                                    _defaultFocusBlockedApps =
                                        availableApps.map((app) => app.id).toSet();
                                  });
                                },

                                onClearAll: () {
                                  setState(() {
                                    _defaultFocusBlockedApps.clear();
                                  });
                                },
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Appearance',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 10),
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
                                setState(() {
                                  _theme = value;
                                });
                              },
                            ),
                            const SizedBox(height: 10),
                            DropdownButtonFormField<AppPaletteSetting>(
                              initialValue: _palette,
                              decoration: const InputDecoration(
                                labelText: 'Palette',
                                border: OutlineInputBorder(),
                              ),
                              items: AppPaletteSetting.values
                                  .map(
                                    (item) =>
                                        DropdownMenuItem<AppPaletteSetting>(
                                          value: item,
                                          child: Text(item.label),
                                        ),
                                  )
                                  .toList(growable: false),
                              onChanged: (value) {
                                if (value == null) return;
                                setState(() {
                                  _palette = value;
                                  if (_palette != AppPaletteSetting.custom) {
  _selectedCustomColor = _palette.seedColor;
  _setRgbFromColor(_palette.seedColor);
}
                                });
                              },
                            ),
                            if (_palette == AppPaletteSetting.custom) ...[
                                const SizedBox(height: 10),

                                ColorPicker(
                                  pickerColor: _selectedCustomColor,
                                 onColorChanged: (Color color) {
  setState(() {
    _selectedCustomColor = color;
    _setRgbFromColor(color);
  });
},
                                  enableAlpha: false,
                                  displayThumbColor: true,
                                  pickerAreaHeightPercent: 0.8,
                                ),
                              ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Defaults',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Timer',
                                    style: theme.textTheme.labelLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Default Standalone Timer',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 8),
                                  _durationInputRow(
                                    hoursController: _standaloneHoursController,
                                    minutesController:
                                        _standaloneMinutesController,
                                    secondsController:
                                        _standaloneSecondsController,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Tasks',
                                    style: theme.textTheme.labelLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Default Task Work Time',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 8),
                                  _durationInputRow(
                                    hoursController: _taskHoursController,
                                    minutesController: _taskMinutesController,
                                    secondsController: _taskSecondsController,
                                  ),
                                  const SizedBox(height: 12),
                                  CompletionFilterDropdown(
                                    value: _taskCompletionFilter,
                                    labelText: 'Default Task List Filter',
                                    onChanged: (value) {
                                      setState(() {
                                        _taskCompletionFilter = value;
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'History',
                                    style: theme.textTheme.labelLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  HistoryCategoryFilterDropdown(
                                    value: _historyCategoryFilter,
                                    labelText:
                                        'Default History Category Filter',
                                    onChanged: (value) {
                                      setState(() {
                                        _historyCategoryFilter = value;
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'AI Plan Defaults',
                                    style: theme.textTheme.labelLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Preferred Work Time',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 8),
                                  _durationInputRow(
                                    hoursController: _aiHoursController,
                                    minutesController: _aiMinutesController,
                                    secondsController: _aiSecondsController,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Preferred Break Time',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 8),
                                  _durationInputRow(
                                    hoursController: _aiBreakHoursController,
                                    minutesController:
                                        _aiBreakMinutesController,
                                    secondsController:
                                        _aiBreakSecondsController,
                                  ),
                                  const SizedBox(height: 12),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Home Feed Defaults',
                                    style: theme.textTheme.labelLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text('Show All Tasks'),
                                    value: _defaultHomeFeedShowAllTasks,
                                    onChanged: (value) {
                                      setState(() {
                                        _defaultHomeFeedShowAllTasks = value;
                                        if (value) {
                                          _homeFeedUpcomingDaysController.text =
                                              '';
                                        }
                                      });
                                    },
                                  ),
                                  const SizedBox(height: 8),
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
                                  ),
                                  const SizedBox(height: 12),
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text('Show Completed Today'),
                                    value: _defaultHomeFeedShowCompletedToday,
                                    onChanged: (value) {
                                      setState(() {
                                        _defaultHomeFeedShowCompletedToday =
                                            value;
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: StreamBuilder<AvatarInventory>(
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
                                inventory.ownedAvatarIds.toList(growable: false)
                                  ..sort();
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
                            final focusedVariants = _availableVariantsForState(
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

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Avatar',
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: theme.colorScheme.outlineVariant,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        'Equipped Avatar: ${AvatarShopCatalog.avatarName(selectedAvatar)}',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      const SizedBox(height: 10),
                                      AvatarStatePreviewStack(
                                        avatarId: selectedAvatar,
                                        idleVariant: selectedIdle,
                                        focusedVariant: selectedFocused,
                                        celebratingVariant: selectedCelebrating,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                FilledButton.icon(
                                  onPressed: ownedAvatarIds.isEmpty
                                      ? null
                                      : () => _openOwnedAvatars(inventory),
                                  icon: const Icon(
                                    Icons.account_circle_outlined,
                                  ),
                                  label: const Text('Owned Avatars'),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSaving ? null : _resetSettings,
                      icon: const Icon(Icons.restart_alt_outlined),
                      label: const Text('Reset Settings'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _isSaving ? null : _saveSettings,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined),
                      label: const Text('Save Settings'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
