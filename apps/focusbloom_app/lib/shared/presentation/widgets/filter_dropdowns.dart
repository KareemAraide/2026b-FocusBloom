import 'package:flutter/material.dart';

import '../../models/history_event.dart';
import '../../models/task_list_filter.dart';

class CompletionFilterDropdown extends StatelessWidget {
  const CompletionFilterDropdown({
    required this.value,
    required this.onChanged,
    this.labelText = 'Completion',
    super.key,
  });

  final CompletionFilter value;
  final ValueChanged<CompletionFilter> onChanged;
  final String labelText;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<CompletionFilter>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: labelText,
        border: const OutlineInputBorder(),
      ),
      items: CompletionFilterX.dropdownOrder
          .map(
            (item) => DropdownMenuItem<CompletionFilter>(
              value: item,
              child: Text(item.label),
            ),
          )
          .toList(growable: false),
      onChanged: (next) {
        if (next == null) return;
        onChanged(next);
      },
    );
  }
}

class HistoryCategoryFilterDropdown extends StatelessWidget {
  const HistoryCategoryFilterDropdown({
    required this.value,
    required this.onChanged,
    this.labelText = 'Category',
    super.key,
  });

  final HistoryCategoryFilter value;
  final ValueChanged<HistoryCategoryFilter> onChanged;
  final String labelText;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<HistoryCategoryFilter>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: labelText,
        border: const OutlineInputBorder(),
      ),
      items: HistoryCategoryFilterX.dropdownOrder
          .map(
            (item) => DropdownMenuItem<HistoryCategoryFilter>(
              value: item,
              child: Text(item.label),
            ),
          )
          .toList(growable: false),
      onChanged: (next) {
        if (next == null) return;
        onChanged(next);
      },
    );
  }
}
