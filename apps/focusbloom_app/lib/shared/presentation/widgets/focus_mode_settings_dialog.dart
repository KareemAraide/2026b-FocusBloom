import 'package:flutter/material.dart';

Future<Set<String>?> showFocusModeSettingsDialog({
  required BuildContext context,
  required List<String> availableApps,
  required Set<String> initiallyBlockedApps,
}) {
  final local = <String>{...initiallyBlockedApps};

  return showDialog<Set<String>>(
    context: context,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Focus Mode Apps (Mock)'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: availableApps
                    .map((app) {
                      return CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(app),
                        value: local.contains(app),
                        onChanged: (selected) {
                          setDialogState(() {
                            if (selected == true) {
                              local.add(app);
                            } else {
                              local.remove(app);
                            }
                          });
                        },
                      );
                    })
                    .toList(growable: false),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(local),
                child: const Text('Save'),
              ),
            ],
          );
        },
      );
    },
  );
}
