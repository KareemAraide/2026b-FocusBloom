import 'package:flutter/material.dart';

import '../../models/task_category.dart';
import '../../models/task_list_filter.dart';

Widget _completionSegments({
  required CompletionFilter completion,
  required void Function(CompletionFilter value) onChanged,
}) {
  return SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: SegmentedButton<CompletionFilter>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: CompletionFilter.all, label: Text('All')),
        ButtonSegment(
          value: CompletionFilter.uncompleted,
          label: Text('Uncompleted'),
        ),
        ButtonSegment(
          value: CompletionFilter.completed,
          label: Text('Completed'),
        ),
      ],
      selected: {completion},
      onSelectionChanged: (selected) {
        onChanged(selected.first);
      },
    ),
  );
}

Future<TaskListFilter?> showTaskFiltersSheet({
  required BuildContext context,
  required TaskListFilter current,
  required List<TaskCategory> categories,
}) {
  var completion = current.completion;
  final selectedCategories = current.categoryIds.toSet();

  return showModalBottomSheet<TaskListFilter>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Task Filters',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  _completionSegments(
                    completion: completion,
                    onChanged: (value) {
                      setSheetState(() {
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
                      final isSelected = selectedCategories.contains(category.id);
                      return FilterChip(
                        showCheckmark: false,
                        label: Text(
                          category.name,
                          maxLines: 1,
                          softWrap: false,
                        ),
                        selected: isSelected,
                        onSelected: (selected) {
                          setSheetState(() {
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
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          setSheetState(() {
                            completion = CompletionFilter.all;
                            selectedCategories.clear();
                          });
                        },
                        child: const Text('Reset'),
                      ),
                      const Spacer(),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () {
                          Navigator.of(context).pop(
                            TaskListFilter(
                              completion: completion,
                              categoryIds: selectedCategories,
                            ),
                          );
                        },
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
