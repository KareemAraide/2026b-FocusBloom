import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/data/user_gold_service.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/data/user_settings_service.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/models/history_event.dart';
import '../../../shared/models/task_list_filter.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/change_password_dialog.dart';
import '../../../shared/presentation/widgets/filter_dropdowns.dart';
import '../../../shared/state/app_gold_store.dart';
import '../../../shared/state/app_settings_store.dart';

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

  late final TextEditingController _hoursController;
  late final TextEditingController _minutesController;
  late final TextEditingController _secondsController;
  late final TextEditingController _redController;
  late final TextEditingController _greenController;
  late final TextEditingController _blueController;

  bool _isSaving = false;
  OverlayEntry? _messageOverlayEntry;

  @override
  void initState() {
    super.initState();
    _hoursController = TextEditingController();
    _minutesController = TextEditingController();
    _secondsController = TextEditingController();
    _redController = TextEditingController();
    _greenController = TextEditingController();
    _blueController = TextEditingController();
    _loadFromStore();
  }

  @override
  void dispose() {
    _removeMessageOverlay();
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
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
    final duration = Duration(seconds: settings.defaultStandaloneTimerSeconds);
    _setDuration(duration);
    final color = settings.resolvedSeedColor;
    _setRgbFromColor(color);
  }

  void _setDuration(Duration duration) {
    final safe = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final h = (safe ~/ 3600).clamp(0, 99);
    final m = ((safe % 3600) ~/ 60).clamp(0, 59);
    final s = (safe % 60).clamp(0, 59);
    _hoursController.text = h.toString().padLeft(2, '0');
    _minutesController.text = m.toString().padLeft(2, '0');
    _secondsController.text = s.toString().padLeft(2, '0');
  }

  int _readPart(TextEditingController controller) {
    final value = int.tryParse(controller.text.trim());
    return value ?? 0;
  }

  int _readDurationSeconds() {
    final h = _readPart(_hoursController).clamp(0, 99);
    final m = _readPart(_minutesController).clamp(0, 59);
    final s = _readPart(_secondsController).clamp(0, 59);
    final total = (h * 3600) + (m * 60) + s;
    return total <= 0 ? AppSettings.kDefaultFocusSeconds : total;
  }

  String? _validateSettingsInput() {
    final hhText = _hoursController.text.trim();
    final mmText = _minutesController.text.trim();
    final ssText = _secondsController.text.trim();

    if (hhText.isEmpty || mmText.isEmpty || ssText.isEmpty) {
      return 'Default work time must include HH, MM, and SS.';
    }

    final hh = int.tryParse(hhText);
    final mm = int.tryParse(mmText);
    final ss = int.tryParse(ssText);
    if (hh == null || mm == null || ss == null) {
      return 'Default work time must use valid numbers.';
    }
    if (hh < 0 || hh > 99 || mm < 0 || mm > 59 || ss < 0 || ss > 59) {
      return 'Default work time is out of range (HH: 0-99, MM/SS: 0-59).';
    }
    if ((hh * 3600) + (mm * 60) + ss <= 0) {
      return 'Default work time must be greater than 00:00:00.';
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
                      ? Theme.of(context).colorScheme.errorContainer
                          .withValues(alpha: 0.94)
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
      final seconds = _readDurationSeconds();
      final current = AppSettingsStore.instance.settings;
      final customColorValue = _palette == AppPaletteSetting.custom
          ? _readCustomColorValue()
          : null;
      final next = current.copyWith(
        theme: _theme,
        palette: _palette,
        customSeedColorValue: customColorValue,
        clearCustomSeedColor: _palette != AppPaletteSetting.custom,
        defaultStandaloneTimerSeconds: seconds,
        defaultTaskWorkTimeSeconds: seconds,
        defaultTaskFilterCompletion: _taskCompletionFilter,
        defaultTaskFilterCategoryIds: const <String>{},
        defaultHistoryFilterCategory: _historyCategoryFilter,
      );
      await UserSettingsService.instance.updateSettings(next);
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

  Future<void> _openAvatarMock() async {
    await UserSettingsService.instance.logAvatarMockTap();
    if (!mounted) return;
    _showMessage('Avatar customization is not implemented yet (mock).');
  }

  Future<void> _logout() async {
    await HistoryService.instance.logSessionEvent(
      action: 'logout',
      email: FirebaseAuth.instance.currentUser?.email,
    );
    await FirebaseAuth.instance.signOut();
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
                                    (item) =>
                                        DropdownMenuItem<AppThemeSetting>(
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
                                    _setRgbFromColor(_palette.seedColor);
                                  }
                                });
                              },
                            ),
                            const SizedBox(height: 10),
                            Text('Custom RGB', style: theme.textTheme.labelLarge),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                _rgbBox(
                                  controller: _redController,
                                  label: 'R',
                                  enabled: _palette == AppPaletteSetting.custom,
                                ),
                                const SizedBox(width: 8),
                                _rgbBox(
                                  controller: _greenController,
                                  label: 'G',
                                  enabled: _palette == AppPaletteSetting.custom,
                                ),
                                const SizedBox(width: 8),
                                _rgbBox(
                                  controller: _blueController,
                                  label: 'B',
                                  enabled: _palette == AppPaletteSetting.custom,
                                ),
                              ],
                            ),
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
                            Text('Defaults', style: theme.textTheme.titleMedium),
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
                                  Text('Tasks', style: theme.textTheme.labelLarge),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Default Focus Duration (also used as default Work Time for new tasks)',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      _timeBox(
                                        controller: _hoursController,
                                        label: 'HH',
                                      ),
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        child: Text(':'),
                                      ),
                                      _timeBox(
                                        controller: _minutesController,
                                        label: 'MM',
                                      ),
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        child: Text(':'),
                                      ),
                                      _timeBox(
                                        controller: _secondsController,
                                        label: 'SS',
                                      ),
                                    ],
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
                            Text('Avatar', style: theme.textTheme.titleMedium),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _openAvatarMock,
                              icon: const Icon(
                                Icons.face_retouching_natural_outlined,
                              ),
                              label: const Text('Avatar Customization (Mock)'),
                            ),
                          ],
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
                  top: BorderSide(
                    color: theme.colorScheme.outlineVariant,
                  ),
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
