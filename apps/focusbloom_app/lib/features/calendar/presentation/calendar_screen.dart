import 'package:flutter/material.dart';

import '../../../shared/data/task_service.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_add_task_fab.dart';
import '../../../shared/presentation/widgets/calendar_month_header.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/screens/task_editor_screen.dart';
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

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openCreateFromCalendar() async {
    final now = DateTime.now();
    final draft = await showTaskEditorScreen(
      context: context,
      initialStartAt: now,
    );
    if (draft == null) return;
    try {
      await TaskService.instance.createTask(draft);
      if (!mounted) return;
      _showMessage('Task created.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not create task.');
    }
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
    final firstCellRangeEnd = firstCellDate.add(const Duration(days: 42));
    final todayWeekdayIndex = now.weekday % 7;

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
                    child: StreamBuilder<Map<DateTime, int>>(
                      stream: TaskService.instance.watchTaskCountsForRange(
                        firstCellDate,
                        firstCellRangeEnd,
                      ),
                      builder: (context, snapshot) {
                        final taskCounts =
                            snapshot.data ?? const <DateTime, int>{};
                        final cells = List<Widget>.generate(42, (index) {
                          final dayDate = firstCellDate.add(
                            Duration(days: index),
                          );
                          final dayKey = DateTime(
                            dayDate.year,
                            dayDate.month,
                            dayDate.day,
                          );
                          final count = taskCounts[dayKey] ?? 0;
                          final isInCurrentMonth =
                              dayDate.month == _visibleMonth.month &&
                              dayDate.year == _visibleMonth.year;
                          final isToday = _isSameDate(dayDate, now);
                          final isSelected =
                              _selectedDay != null &&
                              _isSameDate(dayDate, _selectedDay!);
                          return LayoutBuilder(
                            builder: (context, constraints) {
                              final compact = constraints.maxHeight < 95;
                              final onCurrentMonthColor =
                                  theme.colorScheme.onSurface;
                              final onOtherMonthColor = theme
                                  .colorScheme
                                  .onSurfaceVariant
                                  .withValues(alpha: 0.7);

                              return InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () {
                                  setState(() {
                                    _selectedDay = dayDate;
                                  });
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => DayTaskListScreen(
                                        selectedDate: dayDate,
                                      ),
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
                                          ? theme.colorScheme.primary
                                                .withValues(alpha: 0.9)
                                          : theme.colorScheme.outlineVariant
                                                .withValues(alpha: 0.25),
                                      width: isSelected ? 1.8 : 1,
                                    ),
                                    color: isInCurrentMonth
                                        ? theme
                                              .colorScheme
                                              .surfaceContainerLowest
                                        : theme.colorScheme.surface.withValues(
                                            alpha: 0.9,
                                          ),
                                  ),
                                  child: Column(
                                    children: [
                                      Center(
                                        child: Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: compact ? 8 : 10,
                                            vertical: compact ? 3 : 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isToday || isSelected
                                                ? theme.colorScheme.primary
                                                      .withValues(alpha: 0.92)
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Text(
                                            '${dayDate.day}',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: compact ? 14 : 15.5,
                                                  color: isToday || isSelected
                                                      ? theme
                                                            .colorScheme
                                                            .onPrimary
                                                      : (isInCurrentMonth
                                                            ? onCurrentMonthColor
                                                            : onOtherMonthColor),
                                                ),
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      if (count > 0)
                                        Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: compact ? 6 : 7,
                                            vertical: compact ? 2 : 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: theme
                                                .colorScheme
                                                .secondaryContainer,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Text(
                                            count == 1
                                                ? '1 task'
                                                : '$count tasks',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  color: theme
                                                      .colorScheme
                                                      .onSecondaryContainer,
                                                  fontSize: compact ? 9 : 10,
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

                        return Stack(
                          children: [
                            GridView.count(
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisCount: 7,
                              crossAxisSpacing: 6,
                              mainAxisSpacing: 6,
                              childAspectRatio: 0.67,
                              children: cells,
                            ),
                            if (snapshot.hasError)
                              Align(
                                alignment: Alignment.topCenter,
                                child: Container(
                                  margin: const EdgeInsets.only(top: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.errorContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Task indicators unavailable',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: theme
                                              .colorScheme
                                              .onErrorContainer,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          AppAddTaskFabAnchor(
            fabKey: const Key('calendar_add_task_fab'),
            onPressed: _openCreateFromCalendar,
          ),
        ],
      ),
    );
  }
}
