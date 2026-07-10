import 'package:flutter/material.dart';

class HomeCreateTaskFab extends StatelessWidget {
  const HomeCreateTaskFab({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Tooltip(
      message: 'Create task',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        elevation: colorScheme.brightness == Brightness.dark ? 3 : 10,
        shadowColor: colorScheme.shadow.withValues(alpha: 0.18),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Ink(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  colorScheme.primary,
                  Color.lerp(colorScheme.primary, colorScheme.tertiary, 0.58)!,
                ],
              ),
              border: Border.all(color: colorScheme.surface, width: 4),
            ),
            child: Icon(
              Icons.add_rounded,
              color: colorScheme.onPrimary,
              size: 36,
            ),
          ),
        ),
      ),
    );
  }
}
