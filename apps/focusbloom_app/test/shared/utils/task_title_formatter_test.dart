import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/utils/task_title_formatter.dart';

void main() {
  group('formatTaskTitle', () {
    test('returns untitled placeholder for empty string', () {
      expect(formatTaskTitle(''), '(Untitled task)');
    });

    test('returns untitled placeholder for whitespace-only string', () {
      expect(formatTaskTitle('   '), '(Untitled task)');
      expect(formatTaskTitle('\t'), '(Untitled task)');
      expect(formatTaskTitle('\n'), '(Untitled task)');
    });

    test('trims and returns normal title', () {
      expect(formatTaskTitle('  My Task  '), 'My Task');
      expect(formatTaskTitle('\tBuild Feature\n'), 'Build Feature');
    });

    test('preserves internal spaces', () {
      expect(formatTaskTitle('  Fix login bug  '), 'Fix login bug');
    });

    test('preserves special characters in title', () {
      expect(formatTaskTitle('  API: v2.0 - Update  '), 'API: v2.0 - Update');
    });

    test('handles single character title', () {
      expect(formatTaskTitle('  A  '), 'A');
    });

    test('handles very long title', () {
      final longTitle = 'This is a very long task title that contains a lot of text';
      expect(formatTaskTitle('  $longTitle  '), longTitle);
    });
  });
}
