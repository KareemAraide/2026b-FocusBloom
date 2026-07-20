import 'package:flutter/material.dart';

import '../../state/focus_mode_store.dart';
import 'focus_mode_settings_dialog.dart';

class FocusModeTaskControl extends StatelessWidget {
  const FocusModeTaskControl({
    required this.enabled,
    required this.blockedCount,
    required this.strictMode,
    required this.useDoNotDisturb,
    required this.targetRingerMode,
    required this.onEnabledChanged,
    required this.onOpenSettings,
    this.locked = false,
    super.key,
  });

  final bool enabled;
  final int blockedCount;
  final bool strictMode;
  final bool useDoNotDisturb;
  final FocusRingerMode targetRingerMode;
  final ValueChanged<bool> onEnabledChanged;
  final VoidCallback onOpenSettings;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final blockedLabel = enabled
        ? blockedCount == 1
              ? '1 app blocked'
              : '$blockedCount apps blocked'
        : 'App blocking off';
    final cardColor = enabled
        ? colorScheme.primaryContainer.withValues(alpha: 0.34)
        : colorScheme.surfaceContainerLowest;
    final summaryItems = <_FocusModeSummaryItem>[
      _FocusModeSummaryItem(
        icon: Icons.apps_rounded,
        label: 'Apps',
        value: blockedCount.toString(),
      ),
      _FocusModeSummaryItem(
        icon: Icons.lock_clock_rounded,
        label: 'Strict',
        value: strictMode ? 'On' : 'Off',
      ),
      _FocusModeSummaryItem(
        icon: Icons.do_not_disturb_on_outlined,
        label: 'DND',
        value: useDoNotDisturb ? 'On' : 'Off',
      ),
      _FocusModeSummaryItem(
        icon: Icons.volume_up_outlined,
        label: 'Sound',
        value: targetRingerMode.label,
      ),
    ];

    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: locked ? null : onOpenSettings,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 20,
                    color: enabled
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Focus Mode',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          blockedLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: enabled,
                    onChanged: locked ? null : onEnabledChanged,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in summaryItems)
                    _FocusModeSummaryChip(item: item, enabled: enabled),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: colorScheme.primary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: locked ? null : onOpenSettings,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Focus settings'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FocusModeSummaryItem {
  const _FocusModeSummaryItem({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;
}

class _FocusModeSummaryChip extends StatelessWidget {
  const _FocusModeSummaryChip({required this.item, required this.enabled});

  final _FocusModeSummaryItem item;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = enabled ? colors.onPrimaryContainer : colors.onSurface;
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: enabled
            ? colors.primaryContainer.withValues(alpha: 0.42)
            : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(item.icon, size: 15, color: foreground),
          const SizedBox(width: 6),
          Text(
            '${item.label}: ${item.value}',
            style: theme.textTheme.labelMedium?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showFocusModeTaskSettingsSheet({
  required BuildContext context,
  required FocusModeStore store,
  required bool enabled,
  required ValueChanged<bool> onEnabledChanged,
}) async {
  await store.refreshDeviceState();
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      return _FocusModeTaskSettingsSheet(
        store: store,
        initialEnabled: enabled,
        onEnabledChanged: onEnabledChanged,
      );
    },
  );
}

Future<void> showFocusModeDefaultsSettingsSheet({
  required BuildContext context,
  required FocusModeStore store,
  required FocusModeSettingsDraft initialDraft,
  required ValueChanged<FocusModeSettingsDraft> onDraftChanged,
  Future<void> Function(String message)? onPermissionWarning,
}) async {
  await store.refreshDeviceState(includeAvailableApps: true);
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      return _FocusModeDefaultsSettingsSheet(
        store: store,
        initialDraft: initialDraft,
        onDraftChanged: onDraftChanged,
        onPermissionWarning: onPermissionWarning,
      );
    },
  );
}

class _FocusModeTaskSettingsSheet extends StatefulWidget {
  const _FocusModeTaskSettingsSheet({
    required this.store,
    required this.initialEnabled,
    required this.onEnabledChanged,
  });

  final FocusModeStore store;
  final bool initialEnabled;
  final ValueChanged<bool> onEnabledChanged;

  @override
  State<_FocusModeTaskSettingsSheet> createState() =>
      _FocusModeTaskSettingsSheetState();
}

class _FocusModeTaskSettingsSheetState
    extends State<_FocusModeTaskSettingsSheet> {
  late bool _enabled;

  FocusModeStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    _enabled = widget.initialEnabled;
  }

  void _setEnabled(bool value) {
    if (_enabled == value) return;
    setState(() {
      _enabled = value;
    });
    widget.onEnabledChanged(value);
  }

  Future<void> _openBlockedApps() async {
    final selected = await showFocusModeBlockedAppsSheet(
      context: context,
      store: _store,
    );
    if (selected == null) return;
    _store.setBlockedApps(selected);
    if (selected.isNotEmpty && !_enabled) {
      _setEnabled(true);
    } else {
      setState(() {});
    }
  }

  Future<void> _openDndSettings() async {
    await _store.openDoNotDisturbPermissionSettings();
    await _store.refreshDeviceState();
    if (mounted) setState(() {});
  }

  Future<void> _openAppBlockingSettings() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Focus Mode App Blocking'),
          content: const Text(
            'FocusBloom uses Android Accessibility only to enforce Focus Mode. '
            'During a focus session, it detects selected blocked apps and '
            'returns you to FocusBloom. It does not read messages, passwords, '
            'payment details, or screen text.',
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
    if (accepted != true) return;
    await _store.openAppBlockingPermissionSettings();
    await _store.refreshDeviceState(includeAvailableApps: true);
    if (mounted) setState(() {});
  }

  Future<void> _showPermissionMessage(String message) async {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _store,
      builder: (context, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
        return SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + bottomInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Focus Mode',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _FocusModeSettingTile(
                    icon: Icons.shield_outlined,
                    title: 'Enable Focus Mode',
                    subtitle: 'Use these settings when this timer starts.',
                    trailing: Switch(value: _enabled, onChanged: _setEnabled),
                    onTap: () => _setEnabled(!_enabled),
                  ),
                  const SizedBox(height: 10),
                  _FocusModeSettingTile(
                    icon: Icons.lock_clock_rounded,
                    title: 'Strict Focus',
                    subtitle: 'Keep the timer running if the app is closed.',
                    trailing: Switch(
                      value: _store.strictMode,
                      onChanged: (value) async {
                        if (value && !_store.hasAppBlockingPermission) {
                          await _showPermissionMessage(
                            'Grant app blocking permission first.',
                          );
                          return;
                        }
                        _store.setStrictMode(value);
                      },
                    ),
                    onTap: () async {
                      final next = !_store.strictMode;
                      if (next && !_store.hasAppBlockingPermission) {
                        await _showPermissionMessage(
                          'Grant app blocking permission first.',
                        );
                        return;
                      }
                      _store.setStrictMode(next);
                    },
                  ),
                  const SizedBox(height: 10),
                  _FocusModeSettingTile(
                    icon: Icons.do_not_disturb_on_outlined,
                    title: 'Do Not Disturb',
                    subtitle: _store.hasDoNotDisturbPermission
                        ? 'Quiet notifications during focus.'
                        : 'Permission required.',
                    trailing: Switch(
                      value: _store.useDoNotDisturb,
                      onChanged: (value) async {
                        if (value && !_store.hasDoNotDisturbPermission) {
                          await _showPermissionMessage(
                            'Grant DND permission first.',
                          );
                          return;
                        }
                        _store.setUseDoNotDisturb(value);
                      },
                    ),
                    onTap: () async {
                      final next = !_store.useDoNotDisturb;
                      if (next && !_store.hasDoNotDisturbPermission) {
                        await _showPermissionMessage(
                          'Grant DND permission first.',
                        );
                        return;
                      }
                      _store.setUseDoNotDisturb(next);
                    },
                  ),
                  if (!_store.hasDoNotDisturbPermission) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _openDndSettings,
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Open DND settings'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  _FocusModeSettingTile(
                    icon: Icons.apps_rounded,
                    title: 'Blocked Apps',
                    subtitle: _store.blockedCount == 1
                        ? '1 app selected'
                        : '${_store.blockedCount} apps selected',
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: colors.onSurfaceVariant,
                    ),
                    onTap: _openBlockedApps,
                  ),
                  if (!_store.hasAppBlockingPermission) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _openAppBlockingSettings,
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Open app blocking settings'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    'Ringer mode',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final mode in FocusRingerMode.values)
                        ChoiceChip(
                          label: Text(mode.label),
                          selected: _store.targetRingerMode == mode,
                          onSelected: (_) => _store.setTargetRingerMode(mode),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Current phone mode: ${_store.currentDeviceRingerMode.label}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FocusModeDefaultsSettingsSheet extends StatefulWidget {
  const _FocusModeDefaultsSettingsSheet({
    required this.store,
    required this.initialDraft,
    required this.onDraftChanged,
    this.onPermissionWarning,
  });

  final FocusModeStore store;
  final FocusModeSettingsDraft initialDraft;
  final ValueChanged<FocusModeSettingsDraft> onDraftChanged;
  final Future<void> Function(String message)? onPermissionWarning;

  @override
  State<_FocusModeDefaultsSettingsSheet> createState() =>
      _FocusModeDefaultsSettingsSheetState();
}

class _FocusModeDefaultsSettingsSheetState
    extends State<_FocusModeDefaultsSettingsSheet> {
  late FocusModeSettingsDraft _draft;

  FocusModeStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    _draft = widget.initialDraft;
  }

  void _updateDraft(FocusModeSettingsDraft next) {
    setState(() {
      _draft = next;
    });
    widget.onDraftChanged(next);
  }

  Future<void> _openBlockedApps() async {
    final selected = await showFocusModeBlockedAppsSheet(
      context: context,
      store: _store,
      initiallySelectedApps: _draft.blockedApps,
    );
    if (selected == null) return;
    _updateDraft(
      _draft.copyWith(
        enabled: selected.isNotEmpty ? true : _draft.enabled,
        blockedApps: selected,
      ),
    );
  }

  Future<void> _openDndSettings() async {
    await _store.openDoNotDisturbPermissionSettings();
    await _store.refreshDeviceState(includeAvailableApps: true);
    if (mounted) setState(() {});
  }

  Future<void> _openAppBlockingSettings() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Focus Mode App Blocking'),
          content: const Text(
            'FocusBloom uses Android Accessibility only to enforce Focus Mode. '
            'During a focus session, it detects selected blocked apps and '
            'returns you to FocusBloom. It does not read messages, passwords, '
            'payment details, or screen text.',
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
    if (accepted != true) return;
    await _store.openAppBlockingPermissionSettings();
    await _store.refreshDeviceState(includeAvailableApps: true);
    if (mounted) setState(() {});
  }

  Future<void> _showPermissionMessage(String message) async {
    if (widget.onPermissionWarning != null) {
      await widget.onPermissionWarning!(message);
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _store,
      builder: (context, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
        return SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + bottomInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Focus Mode Defaults',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _FocusModeSettingTile(
                    icon: Icons.shield_outlined,
                    title: 'Enable by default',
                    subtitle: 'Use Focus Mode when a timer starts.',
                    trailing: Switch(
                      value: _draft.enabled,
                      onChanged: (value) =>
                          _updateDraft(_draft.copyWith(enabled: value)),
                    ),
                    onTap: () =>
                        _updateDraft(_draft.copyWith(enabled: !_draft.enabled)),
                  ),
                  const SizedBox(height: 10),
                  _FocusModeSettingTile(
                    icon: Icons.lock_clock_rounded,
                    title: 'Strict Focus',
                    subtitle: _store.hasAppBlockingPermission
                        ? 'Keep the timer running if the app is closed.'
                        : 'App blocking permission required when used.',
                    trailing: Switch(
                      value: _draft.strictMode,
                      onChanged: (value) {
                        if (value && !_store.hasAppBlockingPermission) {
                          _showPermissionMessage(
                            'Grant app blocking permission before Strict Focus can be enforced.',
                          );
                        }
                        _updateDraft(_draft.copyWith(strictMode: value));
                      },
                    ),
                    onTap: () {
                      final next = !_draft.strictMode;
                      if (next && !_store.hasAppBlockingPermission) {
                        _showPermissionMessage(
                          'Grant app blocking permission before Strict Focus can be enforced.',
                        );
                      }
                      _updateDraft(_draft.copyWith(strictMode: next));
                    },
                  ),
                  const SizedBox(height: 10),
                  _FocusModeSettingTile(
                    icon: Icons.do_not_disturb_on_outlined,
                    title: 'Do Not Disturb',
                    subtitle: _store.hasDoNotDisturbPermission
                        ? 'Quiet notifications during focus.'
                        : 'DND permission required when used.',
                    trailing: Switch(
                      value: _draft.useDoNotDisturb,
                      onChanged: (value) {
                        if (value && !_store.hasDoNotDisturbPermission) {
                          _showPermissionMessage(
                            'Grant DND permission before it can be enforced.',
                          );
                        }
                        _updateDraft(_draft.copyWith(useDoNotDisturb: value));
                      },
                    ),
                    onTap: () {
                      final next = !_draft.useDoNotDisturb;
                      if (next && !_store.hasDoNotDisturbPermission) {
                        _showPermissionMessage(
                          'Grant DND permission before it can be enforced.',
                        );
                      }
                      _updateDraft(_draft.copyWith(useDoNotDisturb: next));
                    },
                  ),
                  if (!_store.hasDoNotDisturbPermission) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _openDndSettings,
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Open DND settings'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  _FocusModeSettingTile(
                    icon: Icons.apps_rounded,
                    title: 'Blocked Apps',
                    subtitle: _draft.blockedApps.length == 1
                        ? '1 app selected'
                        : '${_draft.blockedApps.length} apps selected',
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: colors.onSurfaceVariant,
                    ),
                    onTap: _openBlockedApps,
                  ),
                  if (!_store.hasAppBlockingPermission) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _openAppBlockingSettings,
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Open app blocking settings'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    'Ringer mode',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final mode in FocusRingerMode.values)
                        ChoiceChip(
                          label: Text(mode.label),
                          selected: _draft.targetRingerMode == mode,
                          onSelected: (_) => _updateDraft(
                            _draft.copyWith(targetRingerMode: mode),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Current phone mode: ${_store.currentDeviceRingerMode.label}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FocusModeSettingTile extends StatelessWidget {
  const _FocusModeSettingTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              Icon(icon, color: colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}

Future<Set<String>?> showFocusModeBlockedAppsSheet({
  required BuildContext context,
  required FocusModeStore store,
  Set<String>? initiallySelectedApps,
}) async {
  await store.refreshDeviceState();
  await store.refreshAvailableApps();
  if (!context.mounted) return null;

  return showModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final colorScheme = Theme.of(sheetContext).colorScheme;
      final theme = Theme.of(sheetContext);
      final searchController = TextEditingController();
      var query = '';
      var selectedApps = initiallySelectedApps ?? store.blockedApps;

      return AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          return StatefulBuilder(
            builder: (context, setSheetState) {
              final normalizedQuery = query.trim().toLowerCase();
              final filteredApps = normalizedQuery.isEmpty
                  ? store.availableApps
                  : store.availableApps
                        .where(
                          (app) =>
                              app.label.toLowerCase().contains(normalizedQuery),
                        )
                        .toList(growable: false);
              final canEdit = store.hasAppBlockingPermission;
              final selectedVisibleCount = filteredApps
                  .where((app) => selectedApps.contains(app.id))
                  .length;

              void selectVisible() {
                setSheetState(() {
                  selectedApps = <String>{
                    ...selectedApps,
                    ...filteredApps.map((app) => app.id),
                  };
                });
              }

              void clearVisible() {
                final visibleIds = filteredApps.map((app) => app.id).toSet();
                setSheetState(() {
                  selectedApps = selectedApps
                      .where((id) => !visibleIds.contains(id))
                      .toSet();
                });
              }

              return SafeArea(
                child: SizedBox(
                  height: MediaQuery.sizeOf(context).height * 0.86,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      4,
                      20,
                      16 + MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Blocked Apps',
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0,
                                        ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${selectedApps.length} selected',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Close',
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                        if (!canEdit) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: colorScheme.errorContainer.withValues(
                                alpha: 0.42,
                              ),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.lock_outline_rounded,
                                  color: colorScheme.onErrorContainer,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Grant app blocking permission to select apps.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onErrorContainer,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    await store
                                        .openAppBlockingPermissionSettings();
                                    await store.refreshDeviceState(
                                      includeAvailableApps: true,
                                    );
                                    setSheetState(() {});
                                  },
                                  child: const Text('Open'),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        TextField(
                          autofocus: true,
                          controller: searchController,
                          decoration: InputDecoration(
                            hintText: 'Search apps',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear search',
                                    onPressed: () {
                                      searchController.clear();
                                      setSheetState(() {
                                        query = '';
                                      });
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                            filled: true,
                            fillColor: colorScheme.surfaceContainerLowest,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onChanged: (value) {
                            setSheetState(() {
                              query = value;
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: canEdit && filteredApps.isNotEmpty
                                    ? selectVisible
                                    : null,
                                child: const Text('Select shown'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton(
                                onPressed:
                                    canEdit &&
                                        filteredApps.isNotEmpty &&
                                        selectedVisibleCount > 0
                                    ? clearVisible
                                    : null,
                                child: const Text('Clear shown'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: store.availableApps.isEmpty
                              ? const Center(
                                  child: Text('No launchable apps found.'),
                                )
                              : filteredApps.isEmpty
                              ? const Center(
                                  child: Text('No apps match your search.'),
                                )
                              : ListView.separated(
                                  itemCount: filteredApps.length,
                                  separatorBuilder: (context, index) =>
                                      const SizedBox(height: 6),
                                  itemBuilder: (context, index) {
                                    final app = filteredApps[index];
                                    final selected = selectedApps.contains(
                                      app.id,
                                    );
                                    return Material(
                                      color: selected
                                          ? colorScheme.primaryContainer
                                                .withValues(alpha: 0.55)
                                          : colorScheme.surfaceContainerLowest,
                                      borderRadius: BorderRadius.circular(18),
                                      child: CheckboxListTile(
                                        enabled: canEdit,
                                        value: selected,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 3,
                                            ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                        ),
                                        secondary: app.iconBytes == null
                                            ? Icon(
                                                Icons.apps_rounded,
                                                color: canEdit
                                                    ? colorScheme
                                                          .onSurfaceVariant
                                                    : theme.disabledColor,
                                              )
                                            : Opacity(
                                                opacity: canEdit ? 1 : 0.38,
                                                child: ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  child: Image.memory(
                                                    app.iconBytes!,
                                                    width: 30,
                                                    height: 30,
                                                    fit: BoxFit.cover,
                                                    filterQuality:
                                                        FilterQuality.medium,
                                                  ),
                                                ),
                                              ),
                                        title: Text(
                                          app.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        onChanged: canEdit
                                            ? (value) {
                                                setSheetState(() {
                                                  final next = <String>{
                                                    ...selectedApps,
                                                  };
                                                  if (value == true) {
                                                    next.add(app.id);
                                                  } else {
                                                    next.remove(app.id);
                                                  }
                                                  selectedApps = next;
                                                });
                                              }
                                            : null,
                                      ),
                                    );
                                  },
                                ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: canEdit
                              ? () => Navigator.of(context).pop(selectedApps)
                              : null,
                          child: const Text('Apply blocked apps'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
    },
  );
}
