import '../models/focus_task.dart';

List<FocusTask> orderTasksForDisplay(List<FocusTask> tasks) {
  final ordered = [...tasks];
  ordered.sort((a, b) {
    if (a.completed == b.completed) {
      return a.startAt.compareTo(b.startAt);
    }
    return a.completed ? 1 : -1;
  });
  return ordered;
}
