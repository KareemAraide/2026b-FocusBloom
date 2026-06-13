import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/timer_launch_request.dart';

void main() {
  group('TimerLaunchRequest', () {
    test('creates request with all parameters', () {
      final request = TimerLaunchRequest(
        taskId: 'task-123',
        taskTitle: 'Important Task',
        totalSeconds: 1800,
        startImmediately: true,
        focusModeEnabled: true,
      );
      expect(request.taskId, 'task-123');
      expect(request.taskTitle, 'Important Task');
      expect(request.totalSeconds, 1800);
      expect(request.startImmediately, true);
      expect(request.focusModeEnabled, true);
    });

    test('allows null taskId and taskTitle for standalone timer', () {
      final request = TimerLaunchRequest(
        totalSeconds: 900,
        startImmediately: false,
        focusModeEnabled: false,
      );
      expect(request.taskId, isNull);
      expect(request.taskTitle, isNull);
      expect(request.totalSeconds, 900);
    });

    test('validates with zero total seconds', () {
      final request = TimerLaunchRequest(
        totalSeconds: 0,
        startImmediately: false,
        focusModeEnabled: false,
      );
      expect(request.totalSeconds, 0);
    });

    test('creates standalone timer with typical defaults', () {
      final request = TimerLaunchRequest(
        totalSeconds: 1500,
        startImmediately: false,
        focusModeEnabled: true,
      );
      expect(request.taskId, isNull);
      expect(request.focusModeEnabled, true);
    });
  });
}
