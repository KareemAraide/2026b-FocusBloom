import 'dart:async';

import 'package:flutter/material.dart';

import '../../platform/focus_mode_platform_service.dart';
import '../../state/focus_mode_store.dart';

class FocusModeSettingsResult {
  const FocusModeSettingsResult({
    required this.strictMode,
    required this.useDoNotDisturb,
    required this.targetRingerMode,
    required this.blockedApps,
  });

  final bool strictMode;
  final bool useDoNotDisturb;
  final FocusRingerMode targetRingerMode;
  final Set<String> blockedApps;
}

class FocusModeSettingsDraft {
  const FocusModeSettingsDraft({
    required this.enabled,
    required this.strictMode,
    required this.useDoNotDisturb,
    required this.targetRingerMode,
    required this.blockedApps,
  });

  final bool enabled;
  final bool strictMode;
  final bool useDoNotDisturb;
  final FocusRingerMode targetRingerMode;
  final Set<String> blockedApps;

  FocusModeSettingsDraft copyWith({
    bool? enabled,
    bool? strictMode,
    bool? useDoNotDisturb,
    FocusRingerMode? targetRingerMode,
    Set<String>? blockedApps,
  }) {
    return FocusModeSettingsDraft(
      enabled: enabled ?? this.enabled,
      strictMode: strictMode ?? this.strictMode,
      useDoNotDisturb: useDoNotDisturb ?? this.useDoNotDisturb,
      targetRingerMode: targetRingerMode ?? this.targetRingerMode,
      blockedApps: blockedApps ?? this.blockedApps,
    );
  }
}

class FocusModeSettingsSection extends StatefulWidget {
  const FocusModeSettingsSection({
    super.key,
    required this.draft,
    required this.availableApps,
    required this.currentDeviceMode,
    required this.hasDoNotDisturbPermission,
    required this.hasAppBlockingPermission,
    required this.onChanged,
    required this.onOpenDoNotDisturbSettings,
    required this.onOpenAppBlockingSettings,
    this.readOnly = false,
    this.showEnabledToggle = true,
    this.enforcePermissionOnSelection = true,
    this.onPermissionWarning,
    this.onSearchChanged,
  });

  final FocusModeSettingsDraft draft;
  final List<FocusModeAppInfo> availableApps;
  final FocusRingerMode currentDeviceMode;
  final bool hasDoNotDisturbPermission;
  final bool hasAppBlockingPermission;
  final ValueChanged<FocusModeSettingsDraft> onChanged;
  final Future<void> Function() onOpenDoNotDisturbSettings;
  final Future<void> Function() onOpenAppBlockingSettings;
  final bool readOnly;
  final bool showEnabledToggle;
  final bool enforcePermissionOnSelection;
  final Future<void> Function(String message)? onPermissionWarning;
  final ValueChanged<String>? onSearchChanged;

  @override
  State<FocusModeSettingsSection> createState() =>
      _FocusModeSettingsSectionState();
}

class _FocusModeSettingsSectionState extends State<FocusModeSettingsSection> {
  String _searchQuery = '';

  Future<void> _openAppBlockingSettingsWithDisclosure() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Focus Mode App Blocking'),
          content: const Text(
            'FocusBloom uses the Android Accessibility Service only for '
            'Focus Mode app blocking. During an active focus session, it '
            'detects when you open an app you selected to block and redirects '
            'you back to FocusBloom.\n\n'
            'FocusBloom does not use Accessibility access to read messages, '
            'passwords, payment details, or screen text, and does not collect '
            'or share personal or sensitive data through the Accessibility '
            'Service. You can turn this permission off at any time in Android '
            'settings.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('I agree'),
            ),
          ],
        );
      },
    );
    if (accepted != true || !mounted) return;
    await widget.onOpenAppBlockingSettings();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _searchQuery.trim().toLowerCase();
    final filteredApps = query.isEmpty
        ? widget.availableApps
        : widget.availableApps
              .where((app) => app.label.toLowerCase().contains(query))
              .toList(growable: false);
    final canEditBlockedApps =
        !widget.readOnly && widget.hasAppBlockingPermission;
    final selectedVisibleCount = filteredApps
        .where((app) => widget.draft.blockedApps.contains(app.id))
        .length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showEnabledToggle) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable Focus Mode'),
            subtitle: const Text('Use these defaults when opening task timer.'),
            value: widget.draft.enabled,
            onChanged: widget.readOnly
                ? null
                : (value) {
                    widget.onChanged(widget.draft.copyWith(enabled: value));
                  },
          ),
          const SizedBox(height: 8),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Strict Focus'),
          subtitle: const Text(
            'If app is closed from overview, keep timer running.',
          ),
          value: widget.draft.strictMode,
          onChanged: widget.readOnly
              ? null
              : (value) async {
                  if (widget.enforcePermissionOnSelection &&
                      value &&
                      !widget.hasAppBlockingPermission) {
                    await widget.onPermissionWarning?.call(
                      'Grant app blocking permission first to enable Strict Focus.',
                    );
                    return;
                  }
                  widget.onChanged(widget.draft.copyWith(strictMode: value));
                },
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Enable Do Not Disturb'),
          subtitle: Text(
            widget.hasDoNotDisturbPermission
                ? 'Permission granted'
                : 'Permission required',
          ),
          value: widget.draft.useDoNotDisturb,
          onChanged: widget.readOnly
              ? null
              : (value) async {
                  if (widget.enforcePermissionOnSelection &&
                      value &&
                      !widget.hasDoNotDisturbPermission) {
                    await widget.onPermissionWarning?.call(
                      'Grant DND permission first from settings.',
                    );
                    return;
                  }
                  widget.onChanged(
                    widget.draft.copyWith(useDoNotDisturb: value),
                  );
                },
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.readOnly
                ? null
                : widget.onOpenDoNotDisturbSettings,
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Open DND settings'),
          ),
        ),
        const SizedBox(height: 8),
        InputDecorator(
          decoration: const InputDecoration(
            labelText: 'Focus ringer mode',
            border: OutlineInputBorder(),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<FocusRingerMode>(
              value: widget.draft.targetRingerMode,
              isExpanded: true,
              items: FocusRingerMode.values
                  .map(
                    (mode) => DropdownMenuItem<FocusRingerMode>(
                      value: mode,
                      child: Text(mode.label),
                    ),
                  )
                  .toList(growable: false),
              onChanged: widget.readOnly
                  ? null
                  : (value) {
                      if (value == null) return;
                      widget.onChanged(
                        widget.draft.copyWith(targetRingerMode: value),
                      );
                    },
            ),
          ),
        ),
        const SizedBox(height: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Current phone mode: ${widget.currentDeviceMode.label}',
              style: theme.textTheme.bodySmall,
            ),
            Text(
              'Selected focus mode: ${widget.draft.targetRingerMode.label}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Blocked apps',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          decoration: const InputDecoration(
            hintText: 'Search apps...',
            prefixIcon: Icon(Icons.search),
            border: OutlineInputBorder(),
          ),
          onChanged: (value) {
            setState(() {
              _searchQuery = value;
            });
            widget.onSearchChanged?.call(value);
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: canEditBlockedApps && filteredApps.isNotEmpty
                    ? () {
                        final nextBlocked = <String>{
                          ...widget.draft.blockedApps,
                          ...filteredApps.map((app) => app.id),
                        };
                        widget.onChanged(
                          widget.draft.copyWith(blockedApps: nextBlocked),
                        );
                      }
                    : null,
                child: const Text('Select All'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed:
                    canEditBlockedApps &&
                        filteredApps.isNotEmpty &&
                        selectedVisibleCount > 0
                    ? () {
                        final visibleIds = filteredApps
                            .map((app) => app.id)
                            .toSet();
                        final nextBlocked = widget.draft.blockedApps
                            .where((id) => !visibleIds.contains(id))
                            .toSet();
                        widget.onChanged(
                          widget.draft.copyWith(blockedApps: nextBlocked),
                        );
                      }
                    : null,
                child: const Text('Clear All'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          widget.hasAppBlockingPermission
              ? 'Permission granted'
              : 'Permission required to enforce app blocking',
          style: theme.textTheme.bodySmall,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.readOnly
                ? null
                : _openAppBlockingSettingsWithDisclosure,
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Open app blocking settings'),
          ),
        ),
        const SizedBox(height: 8),
        if (widget.availableApps.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No launchable apps found on device.'),
          )
        else if (query.isNotEmpty && filteredApps.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('No blocked apps match your search')),
          ),
        ...filteredApps.map((app) {
          final selected = widget.draft.blockedApps.contains(app.id);
          return CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            enabled: canEditBlockedApps,
            title: Text(app.label),
            secondary: app.iconBytes == null
                ? Icon(
                    Icons.apps_outlined,
                    color: canEditBlockedApps
                        ? null
                        : theme.disabledColor.withValues(alpha: 0.7),
                  )
                : Opacity(
                    opacity: canEditBlockedApps ? 1 : 0.38,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(
                        app.iconBytes!,
                        width: 28,
                        height: 28,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ),
            value: selected,
            onChanged: canEditBlockedApps
                ? (selected) {
                    final nextBlocked = <String>{...widget.draft.blockedApps};
                    if (selected == true) {
                      nextBlocked.add(app.id);
                    } else {
                      nextBlocked.remove(app.id);
                    }
                    widget.onChanged(
                      widget.draft.copyWith(blockedApps: nextBlocked),
                    );
                  }
                : null,
          );
        }),
      ],
    );
  }
}

Future<FocusModeSettingsResult?> showFocusModeSettingsDialog({
  required BuildContext context,
  required List<FocusModeAppInfo> availableApps,
  required bool initialStrictMode,
  required bool initialUseDoNotDisturb,
  required FocusRingerMode initialTargetRingerMode,
  required Set<String> initiallyBlockedApps,
  required Future<void> Function() onOpenDoNotDisturbSettings,
  required Future<void> Function() onOpenAppBlockingSettings,
  required Future<void> Function() onRefreshPermissions,
  Future<FocusModeSettingsDraft?> Function()? onReloadDefaults,
  bool readOnly = false,
}) {
  return showDialog<FocusModeSettingsResult>(
    context: context,
    builder: (dialogContext) {
      return _FocusModeSettingsDialog(
        availableApps: availableApps,
        initialStrictMode: initialStrictMode,
        initialUseDoNotDisturb: initialUseDoNotDisturb,
        initialTargetRingerMode: initialTargetRingerMode,
        initiallyBlockedApps: initiallyBlockedApps,
        onOpenDoNotDisturbSettings: onOpenDoNotDisturbSettings,
        onOpenAppBlockingSettings: onOpenAppBlockingSettings,
        onRefreshPermissions: onRefreshPermissions,
        onReloadDefaults: onReloadDefaults,
        readOnly: readOnly,
      );
    },
  );
}

class _FocusModeSettingsDialog extends StatefulWidget {
  const _FocusModeSettingsDialog({
    required this.availableApps,
    required this.initialStrictMode,
    required this.initialUseDoNotDisturb,
    required this.initialTargetRingerMode,
    required this.initiallyBlockedApps,
    required this.onOpenDoNotDisturbSettings,
    required this.onOpenAppBlockingSettings,
    required this.onRefreshPermissions,
    this.onReloadDefaults,
    required this.readOnly,
  });

  final List<FocusModeAppInfo> availableApps;
  final bool initialStrictMode;
  final bool initialUseDoNotDisturb;
  final FocusRingerMode initialTargetRingerMode;
  final Set<String> initiallyBlockedApps;
  final Future<void> Function() onOpenDoNotDisturbSettings;
  final Future<void> Function() onOpenAppBlockingSettings;
  final Future<void> Function() onRefreshPermissions;
  final Future<FocusModeSettingsDraft?> Function()? onReloadDefaults;
  final bool readOnly;

  @override
  State<_FocusModeSettingsDialog> createState() =>
      _FocusModeSettingsDialogState();
}

class _FocusModeSettingsDialogState extends State<_FocusModeSettingsDialog> {
  late FocusModeSettingsDraft _draft;
  Timer? _pollTimer;
  bool _refreshInFlight = false;
  bool _lastDndPermission = false;
  bool _lastAppBlockingPermission = false;

  @override
  void initState() {
    super.initState();
    final initialStore = FocusModeStore.instance;
    _lastDndPermission = initialStore.hasDoNotDisturbPermission;
    _lastAppBlockingPermission = initialStore.hasAppBlockingPermission;
    _draft = FocusModeSettingsDraft(
      enabled: true,
      strictMode: widget.initialStrictMode,
      useDoNotDisturb: widget.initialUseDoNotDisturb,
      targetRingerMode: widget.initialTargetRingerMode,
      blockedApps: <String>{...widget.initiallyBlockedApps},
    );
    unawaited(_refreshNow());
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(_refreshNow());
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshNow() async {
    if (_refreshInFlight) return;
    _refreshInFlight = true;
    try {
      await widget.onRefreshPermissions();
      if (!mounted) return;
      final store = FocusModeStore.instance;
      final dndPermissionGained =
          !_lastDndPermission && store.hasDoNotDisturbPermission;
      final appBlockingPermissionGained =
          !_lastAppBlockingPermission && store.hasAppBlockingPermission;

      if ((dndPermissionGained || appBlockingPermissionGained) &&
          widget.onReloadDefaults != null) {
        final reloaded = await widget.onReloadDefaults!.call();
        if (!mounted) return;
        if (reloaded != null) {
          setState(() {
            _draft = reloaded;
          });
        }
      }

      var next = _draft;
      if (!store.hasAppBlockingPermission) {
        if (next.strictMode) {
          next = next.copyWith(strictMode: false);
        }
      }
      if (!store.hasDoNotDisturbPermission && next.useDoNotDisturb) {
        next = next.copyWith(useDoNotDisturb: false);
      }
      if (next != _draft) {
        setState(() {
          _draft = next;
        });
      }
      _lastDndPermission = store.hasDoNotDisturbPermission;
      _lastAppBlockingPermission = store.hasAppBlockingPermission;
    } finally {
      _refreshInFlight = false;
    }
  }

  Future<void> _refreshAndReloadDefaultsIfAny() async {
    await _refreshNow();
    if (widget.onReloadDefaults == null) return;
    final next = await widget.onReloadDefaults!.call();
    if (!mounted || next == null) return;
    setState(() {
      _draft = next;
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

  @override
  Widget build(BuildContext context) {
    final store = FocusModeStore.instance;
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final dndPermission = store.hasDoNotDisturbPermission;
        final appBlockingPermission = store.hasAppBlockingPermission;
        final deviceMode = store.currentDeviceRingerMode;
        final availableApps = store.availableApps.isEmpty
            ? widget.availableApps
            : store.availableApps;

        return AlertDialog(
          title: const Text('Focus Mode Settings'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.readOnly)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Settings are locked while the timer is running.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),

                  const SizedBox(height: 12),
                  FocusModeSettingsSection(
                    draft: _draft,
                    availableApps: availableApps,
                    currentDeviceMode: deviceMode,
                    hasDoNotDisturbPermission: dndPermission,
                    hasAppBlockingPermission: appBlockingPermission,
                    readOnly: widget.readOnly,
                    showEnabledToggle: false,
                    onChanged: (next) {
                      setState(() {
                        _draft = next;
                      });
                    },
                    onOpenDoNotDisturbSettings: () async {
                      await widget.onOpenDoNotDisturbSettings();
                      if (!context.mounted) return;
                      await _refreshAndReloadDefaultsIfAny();
                    },
                    onOpenAppBlockingSettings: () async {
                      await widget.onOpenAppBlockingSettings();
                      if (!context.mounted) return;
                      await _refreshAndReloadDefaultsIfAny();
                    },
                    onPermissionWarning: _showCenteredWarning,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: widget.readOnly
                  ? null
                  : () {
                      Navigator.of(context).pop(
                        FocusModeSettingsResult(
                          strictMode: _draft.strictMode,
                          useDoNotDisturb: _draft.useDoNotDisturb,
                          targetRingerMode: _draft.targetRingerMode,
                          blockedApps: _draft.blockedApps,
                        ),
                      );
                    },
              child: Text(widget.readOnly ? 'Locked' : 'Save'),
            ),
          ],
        );
      },
    );
  }
}
