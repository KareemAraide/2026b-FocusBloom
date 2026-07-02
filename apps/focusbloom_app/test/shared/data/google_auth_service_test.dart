import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:focusbloom/shared/data/google_auth_service.dart';

class MockUser extends Mock implements User {}

class MockUserInfo extends Mock implements UserInfo {}

void main() {
  group('GoogleAuthService', () {
    test('isGoogleLinked returns false for null user', () {
      expect(GoogleAuthService.isGoogleLinked(null), isFalse);
    });

    test('isGoogleLinked returns false when Google provider is absent', () {
      final user = MockUser();
      final passwordProvider = MockUserInfo();
      when(() => passwordProvider.providerId).thenReturn('password');
      when(() => user.providerData).thenReturn([passwordProvider]);

      expect(GoogleAuthService.isGoogleLinked(user), isFalse);
    });

    test('isGoogleLinked returns true when Google provider is present', () {
      final user = MockUser();
      final googleProvider = MockUserInfo();
      when(() => googleProvider.providerId).thenReturn('google.com');
      when(() => user.providerData).thenReturn([googleProvider]);

      expect(GoogleAuthService.isGoogleLinked(user), isTrue);
    });
  });
}
