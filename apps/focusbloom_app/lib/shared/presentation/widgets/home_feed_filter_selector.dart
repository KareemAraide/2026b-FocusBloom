import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/app_settings.dart';

class HomeFeedFilterSelector extends StatelessWidget {
  const HomeFeedFilterSelector({
    super.key,
    required this.filter,
    required this.customDaysController,
    required this.onFilterChanged,
    required this.onCustomDaysChanged,
    this.compact = false,
  });

  final HomeFeedFilter filter;
  final TextEditingController customDaysController;
  final ValueChanged<HomeFeedFilter> onFilterChanged;
  final ValueChanged<String> onCustomDaysChanged;
  final bool compact;

  static const List<HomeFeedFilter> filters = <HomeFeedFilter>[
    HomeFeedFilter.today,
    HomeFeedFilter.tomorrow,
    HomeFeedFilter.week,
    HomeFeedFilter.custom,
    HomeFeedFilter.all,
  ];

  @override
  Widget build(BuildContext context) {
    final dropdown = DropdownButtonFormField<HomeFeedFilter>(
      initialValue: filter,
      decoration: InputDecoration(
        labelText: compact ? null : 'Feed Filter',
        isDense: compact,
        border: const OutlineInputBorder(),
        contentPadding: compact
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
            : null,
      ),
      items: filters
          .map(
            (value) => DropdownMenuItem<HomeFeedFilter>(
              value: value,
              child: Text(value.label),
            ),
          )
          .toList(growable: false),
      onChanged: (value) {
        if (value == null) return;
        onFilterChanged(value);
      },
    );

    final customField = TextField(
      controller: customDaysController,
      decoration: InputDecoration(
        labelText: compact ? null : 'Upcoming Days',
        hintText: 'Days',
        isDense: compact,
        border: const OutlineInputBorder(),
        contentPadding: compact
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
            : null,
      ),
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(3),
      ],
      onChanged: onCustomDaysChanged,
    );

    if (!filter.usesCustomDays) {
      return dropdown;
    }

    if (compact) {
      return Row(
        children: [
          Expanded(child: dropdown),
          const SizedBox(width: 8),
          SizedBox(width: 92, child: customField),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [dropdown, const SizedBox(height: 12), customField],
    );
  }
}
