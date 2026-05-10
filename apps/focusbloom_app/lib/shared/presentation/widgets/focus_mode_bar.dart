import 'package:flutter/material.dart';

class FocusModeBar extends StatelessWidget {
  const FocusModeBar({
    required this.enabled,
    required this.blockedCount,
    this.strictMode = false,
    this.useDoNotDisturb = false,
    this.locked = false,
    required this.onToggle,
    required this.onSettings,
    super.key,
  });

  final bool enabled;
  final int blockedCount;
  final bool strictMode;
  final bool useDoNotDisturb;
  final bool locked;
  final ValueChanged<bool> onToggle;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Focus Mode',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    blockedCount == 0
                        ? 'No blocked apps selected'
                        : '$blockedCount apps selected',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Strict: ${strictMode ? 'On' : 'Off'} • DND: ${useDoNotDisturb ? 'On' : 'Off'}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Switch(value: enabled, onChanged: locked ? null : onToggle),
            IconButton(
              onPressed: locked ? null : onSettings,
              icon: const Icon(Icons.tune_rounded),
              tooltip: 'Focus mode settings',
            ),
          ],
        ),
      ),
    );
  }
}

class FocusModeBarAnchor extends StatelessWidget {
  const FocusModeBarAnchor({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 16,
      right: 16,
      bottom: 0,
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(0, 0, 0, 12),
        child: child,
      ),
    );
  }
}
