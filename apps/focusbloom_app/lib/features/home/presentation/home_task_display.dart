import '../../../shared/models/app_settings.dart';
import '../../../shared/models/focus_task.dart';

class HomeTaskDisplay {
  const HomeTaskDisplay._();

  static String sectionTitle(HomeFeedFilter filter) {
    return switch (filter) {
      HomeFeedFilter.today => "TODAY'S TASKS",
      HomeFeedFilter.tomorrow => "TOMORROW'S TASKS",
      HomeFeedFilter.week => "THIS WEEK'S TASKS",
      HomeFeedFilter.custom => 'CUSTOM TASKS',
      HomeFeedFilter.all => 'ALL TASKS',
    };
  }

  static List<FocusTask> sortByDueTime(Iterable<FocusTask> tasks) {
    return tasks.toList()..sort(compareByDueTime);
  }

  static int compareByDueTime(FocusTask a, FocusTask b) {
    final aDeadline = a.deadlineAt;
    final bDeadline = b.deadlineAt;
    if (aDeadline != null && bDeadline != null) {
      final deadlineCompare = aDeadline.compareTo(bDeadline);
      if (deadlineCompare != 0) return deadlineCompare;
    } else if (aDeadline != null) {
      return -1;
    } else if (bDeadline != null) {
      return 1;
    }

    final startCompare = a.startAt.compareTo(b.startAt);
    if (startCompare != 0) return startCompare;
    return a.endAt.compareTo(b.endAt);
  }
}
