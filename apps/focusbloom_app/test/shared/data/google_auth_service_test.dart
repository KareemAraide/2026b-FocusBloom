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

    test('hasEmailSignIn returns true when email sign-in is present', () {
      final user = MockUser();
      final emailProvider = MockUserInfo();
      when(() => emailProvider.providerId).thenReturn('password');
      when(() => user.providerData).thenReturn([emailProvider]);

      expect(GoogleAuthService.hasEmailSignIn(user), isTrue);
    });

    test('canDisconnectGoogle is false for Google-only accounts', () {
      final user = MockUser();
      final googleProvider = MockUserInfo();
      when(() => googleProvider.providerId).thenReturn('google.com');
      when(() => user.providerData).thenReturn([googleProvider]);

      expect(GoogleAuthService.canDisconnectGoogle(user), isFalse);
    });

    test('isGoogleOnly is true when Google is the only sign-in method', () {
      final user = MockUser();
      final googleProvider = MockUserInfo();
      when(() => googleProvider.providerId).thenReturn('google.com');
      when(() => user.providerData).thenReturn([googleProvider]);

      expect(GoogleAuthService.isGoogleOnly(user), isTrue);
    });

    test('isGoogleOnly is false when email sign-in is present', () {
      final user = MockUser();
      final emailProvider = MockUserInfo();
      final googleProvider = MockUserInfo();
      when(() => emailProvider.providerId).thenReturn('password');
      when(() => googleProvider.providerId).thenReturn('google.com');
      when(() => user.providerData).thenReturn([emailProvider, googleProvider]);

      expect(GoogleAuthService.isGoogleOnly(user), isFalse);
    });

    test('canDisconnectGoogle is true for email and Google accounts', () {
      final user = MockUser();
      final emailProvider = MockUserInfo();
      final googleProvider = MockUserInfo();
      when(() => emailProvider.providerId).thenReturn('password');
      when(() => googleProvider.providerId).thenReturn('google.com');
      when(() => user.emailVerified).thenReturn(true);
      when(() => user.providerData).thenReturn([emailProvider, googleProvider]);

      expect(GoogleAuthService.canDisconnectGoogle(user), isTrue);
    });

    test('canDisconnectGoogle is false when email is not verified', () {
      final user = MockUser();
      final emailProvider = MockUserInfo();
      final googleProvider = MockUserInfo();
      when(() => emailProvider.providerId).thenReturn('password');
      when(() => googleProvider.providerId).thenReturn('google.com');
      when(() => user.emailVerified).thenReturn(false);
      when(() => user.providerData).thenReturn([emailProvider, googleProvider]);

      expect(GoogleAuthService.canDisconnectGoogle(user), isFalse);
    });

    test('connectedGoogleEmail returns the Google provider email', () {
      final user = MockUser();
      final emailProvider = MockUserInfo();
      final googleProvider = MockUserInfo();
      when(() => emailProvider.providerId).thenReturn('password');
      when(() => googleProvider.providerId).thenReturn('google.com');
      when(() => googleProvider.email).thenReturn('user@example.com');
      when(() => user.providerData).thenReturn([emailProvider, googleProvider]);

      expect(GoogleAuthService.connectedGoogleEmail(user), 'user@example.com');
    });
  });
}
