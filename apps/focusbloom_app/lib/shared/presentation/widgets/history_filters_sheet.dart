import 'package:flutter/material.dart';

import '../../models/history_list_filter.dart';
import 'filter_dropdowns.dart';

Future<HistoryListFilter?> showHistoryFiltersSheet({
  required BuildContext context,
  required HistoryListFilter current,
  required HistoryListFilter defaults,
}) {
  var selectedCategory = current.category;
  DateTime? from = current.from;
  DateTime? to = current.to;

  Future<DateTime?> pickDateTime(
    BuildContext context, {
    required DateTime initial,
  }) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null) return null;
    if (!context.mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  return showDialog<HistoryListFilter>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          final localizations = MaterialLocalizations.of(context);
          String formatDateTime(DateTime? value) {
            if (value == null) return 'Any';
            final date = localizations.formatCompactDate(value);
            final time = localizations.formatTimeOfDay(
              TimeOfDay.fromDateTime(value),
              alwaysUse24HourFormat: true,
            );
            return '$date $time';
          }

          return AlertDialog(
            title: const Text('History Filters'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HistoryCategoryFilterDropdown(
                      value: selectedCategory,
                      onChanged: (next) {
                        setModalState(() {
                          selectedCategory = next;
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton(
                      onPressed: () async {
                        final picked = await pickDateTime(
                          context,
                          initial: from ?? DateTime.now(),
                        );
                        if (picked == null) return;
                        setModalState(() {
                          from = picked;
                          if (to != null && to!.isBefore(from!)) {
                            to = from;
                          }
                        });
                      },
                      child: Text('From: ${formatDateTime(from)}'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () async {
                        final picked = await pickDateTime(
                          context,
                          initial: to ?? from ?? DateTime.now(),
                        );
                        if (picked == null) return;
                        setModalState(() {
                          to = picked;
                          if (from != null && from!.isAfter(to!)) {
                            from = to;
                          }
                        });
                      },
                      child: Text('To: ${formatDateTime(to)}'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  setModalState(() {
                    selectedCategory = defaults.category;
                    from = defaults.from;
                    to = defaults.to;
                  });
                },
                child: const Text('Reset'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(
                  HistoryListFilter(
                    category: selectedCategory,
                    from: from,
                    to: to,
                  ),
                ),
                child: const Text('Apply'),
              ),
            ],
          );
        },
      );
    },
  );
}
