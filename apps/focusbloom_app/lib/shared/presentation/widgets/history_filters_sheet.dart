import 'package:flutter/material.dart';

import '../../models/history_event.dart';
import '../../models/history_list_filter.dart';

Future<HistoryListFilter?> showHistoryFiltersSheet({
  required BuildContext context,
  required HistoryListFilter current,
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

  return showModalBottomSheet<HistoryListFilter>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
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

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'History Filters',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<HistoryCategoryFilter>(
                    initialValue: selectedCategory,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      border: OutlineInputBorder(),
                    ),
                    items: HistoryCategoryFilter.values
                        .map(
                          (option) => DropdownMenuItem<HistoryCategoryFilter>(
                            value: option,
                            child: Text(option.label),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (next) {
                      if (next == null) return;
                      setModalState(() {
                        selectedCategory = next;
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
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
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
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
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          setModalState(() {
                            selectedCategory = HistoryCategoryFilter.all;
                            from = null;
                            to = null;
                          });
                        },
                        child: const Text('Reset'),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () => Navigator.of(sheetContext).pop(
                          HistoryListFilter(
                            category: selectedCategory,
                            from: from,
                            to: to,
                          ),
                        ),
                        child: const Text('Apply'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
