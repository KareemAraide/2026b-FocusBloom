import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/auth/password_validation.dart';

void main() {
  group('validatePassword', () {
    test('returns error message for empty password', () {
      expect(validatePassword(''), isNotNull);
      expect(validatePassword(''), contains('required'));
    });

    test('returns error message for null password', () {
      expect(validatePassword(null), isNotNull);
      expect(validatePassword(null), contains('required'));
    });

    test('returns error message for password shorter than 6 characters', () {
      expect(validatePassword('12345'), isNotNull);
      expect(validatePassword('12345'), contains('6 characters'));
    });

    test('accepts password exactly 6 characters', () {
      expect(validatePassword('123456'), isNull);
    });

    test('accepts password longer than 6 characters', () {
      expect(validatePassword('verylongpassword1234'), isNull);
    });

    test('validates with requireMinLength false allows short passwords', () {
      expect(validatePassword('123', requireMinLength: false), isNull);
      expect(validatePassword('', requireMinLength: false), isNotNull);
    });

    test('requireMinLength false still requires non-empty password', () {
      expect(validatePassword('', requireMinLength: false), isNotNull);
      expect(validatePassword(null, requireMinLength: false), isNotNull);
    });

    test('accepts passwords with special characters', () {
      expect(validatePassword('P@ssw0rd!'), isNull);
    });

    test('accepts passwords with spaces', () {
      expect(validatePassword('pass word'), isNull);
    });
  });
}
