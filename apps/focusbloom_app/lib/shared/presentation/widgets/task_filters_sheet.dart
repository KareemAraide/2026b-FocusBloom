import 'package:flutter/material.dart';

import '../../models/task_category.dart';
import '../../models/task_list_filter.dart';
import 'filter_dropdowns.dart';

Widget _completionDropdown({
  required CompletionFilter completion,
  required ValueChanged<CompletionFilter> onChanged,
}) {
  return CompletionFilterDropdown(
    value: completion,
    onChanged: onChanged,
  );
}

Future<TaskListFilter?> showTaskFiltersSheet({
  required BuildContext context,
  required TaskListFilter current,
  required TaskListFilter defaults,
  required List<TaskCategory> categories,
}) {
  var completion = current.completion;
  final selectedCategories = current.categoryIds.toSet();

  return showDialog<TaskListFilter>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Task Filters'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _completionDropdown(
                      completion: completion,
                      onChanged: (value) {
                        setDialogState(() {
                          completion = value;
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Categories',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: categories.map((category) {
                        final isSelected = selectedCategories.contains(
                          category.id,
                        );
                        return FilterChip(
                          showCheckmark: false,
                          label: Text(
                            category.name,
                            maxLines: 1,
                            softWrap: false,
                          ),
                          selected: isSelected,
                          onSelected: (selected) {
                            setDialogState(() {
                              if (selected) {
                                selectedCategories.add(category.id);
                              } else {
                                selectedCategories.remove(category.id);
                              }
                            });
                          },
                        );
                      }).toList(growable: false),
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
                  setDialogState(() {
                    completion = defaults.completion;
                    selectedCategories
                      ..clear()
                      ..addAll(defaults.categoryIds);
                  });
                },
                child: const Text('Reset'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop(
                    TaskListFilter(
                      completion: completion,
                      categoryIds: selectedCategories,
                    ),
                  );
                },
                child: const Text('Apply'),
              ),
            ],
          );
        },
      );
    },
  );
}
