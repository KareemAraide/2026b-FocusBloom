import 'package:flutter/material.dart';

import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_add_task_fab.dart';
import '../../../shared/presentation/widgets/calendar_month_header.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import 'day_task_list_screen.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  static const List<String> _monthNames = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _weekdays = <String>[
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];

  late DateTime _visibleMonth;
  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _visibleMonth = DateTime(now.year, now.month);
    _selectedDay = DateTime(now.year, now.month, now.day);
  }

  void _goToPreviousMonth() {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month - 1);
    });
  }

  void _goToNextMonth() {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + 1);
    });
  }

  bool _isSameDate(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final firstDayOfMonth = DateTime(
      _visibleMonth.year,
      _visibleMonth.month,
      1,
    );
    final firstWeekdayOffset = firstDayOfMonth.weekday % 7;
    final firstCellDate = firstDayOfMonth.subtract(
      Duration(days: firstWeekdayOffset),
    );
    final todayWeekdayIndex = now.weekday % 7;

    final cells = List<Widget>.generate(42, (index) {
      final dayDate = firstCellDate.add(Duration(days: index));
      final isInCurrentMonth =
          dayDate.month == _visibleMonth.month &&
          dayDate.year == _visibleMonth.year;
      final isToday = _isSameDate(dayDate, now);
      final isSelected =
          _selectedDay != null && _isSameDate(dayDate, _selectedDay!);
      return LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 95;
          final onCurrentMonthColor = theme.colorScheme.onSurface;
          final onOtherMonthColor = theme.colorScheme.onSurfaceVariant
              .withValues(alpha: 0.7);

          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              setState(() {
                _selectedDay = dayDate;
              });
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DayTaskListScreen(selectedDate: dayDate),
                ),
              );
            },
            child: Container(
              padding: EdgeInsets.fromLTRB(
                compact ? 4 : 6,
                compact ? 4 : 6,
                compact ? 4 : 6,
                compact ? 3 : 5,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isSelected
                      ? theme.colorScheme.primary.withValues(alpha: 0.9)
                      : theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.25,
                        ),
                  width: isSelected ? 1.8 : 1,
                ),
                color: isInCurrentMonth
                    ? theme.colorScheme.surfaceContainerLowest
                    : theme.colorScheme.surface.withValues(alpha: 0.9),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 8 : 10,
                        vertical: compact ? 3 : 4,
                      ),
                      decoration: BoxDecoration(
                        color: isToday || isSelected
                            ? theme.colorScheme.primary.withValues(alpha: 0.92)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${dayDate.day}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: compact ? 14 : 15.5,
                          color: isToday || isSelected
                              ? theme.colorScheme.onPrimary
                              : (isInCurrentMonth
                                    ? onCurrentMonthColor
                                    : onOtherMonthColor),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    });

    return AppScaffold(
      title: 'Calendar',
      currentRoute: AppRoutes.calendar,
      body: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  theme.colorScheme.surfaceContainerLowest,
                  theme.colorScheme.surface,
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 86),
              child: Column(
                children: [
                  CalendarMonthHeader(
                    label:
                        '${_monthNames[_visibleMonth.month - 1]} ${_visibleMonth.year}',
                    titleKey: const Key('calendar_month_title'),
                    onPrevious: _goToPreviousMonth,
                    onNext: _goToNextMonth,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: _weekdays
                        .map((day) {
                          return Expanded(
                            child: Center(
                              child: Text(
                                day,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color:
                                      _weekdays.indexOf(day) ==
                                          todayWeekdayIndex
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          );
                        })
                        .toList(growable: false),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: GridView.count(
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: 7,
                      crossAxisSpacing: 6,
                      mainAxisSpacing: 6,
                      childAspectRatio: 0.67,
                      children: cells,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AppAddTaskFabAnchor(
            fabKey: const Key('calendar_add_task_fab'),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Add Task flow will be connected next.'),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
