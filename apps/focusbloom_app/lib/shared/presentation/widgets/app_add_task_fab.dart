import 'package:flutter/material.dart';

class AppAddTaskFab extends StatelessWidget {
  const AppAddTaskFab({required this.onPressed, this.fabKey, super.key});

  final VoidCallback onPressed;
  final Key? fabKey;

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      key: fabKey,
      onPressed: onPressed,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: const Icon(Icons.add_rounded, size: 34),
    );
  }
}

class AppAddTaskFabAnchor extends StatelessWidget {
  const AppAddTaskFabAnchor({required this.onPressed, this.fabKey, super.key});

  final VoidCallback onPressed;
  final Key? fabKey;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 16,
      bottom: 16,
      child: SafeArea(
        minimum: const EdgeInsets.only(right: 16, bottom: 16),
        child: AppAddTaskFab(fabKey: fabKey, onPressed: onPressed),
      ),
    );
  }
}
