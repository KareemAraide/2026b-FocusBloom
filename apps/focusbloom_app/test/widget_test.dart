import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:focusbloom/app/focusbloom_app.dart';

class MockUser extends Mock implements User {}

Future<void> pumpStartupGate(WidgetTester tester) async {
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('Signed-out user sees login screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      FocusBloomApp(
        authStateChanges: Stream<User?>.value(null),
        currentUserGetter: () => null,
        signOutAction: () async {},
        loadGoldForUser: (_) async {},
        loadSettingsForUser: (_) async {},
        clearGoldLocal: () {},
        clearSettingsLocal: () {},
        stopGoldSync: () {},
        stopSettingsSync: () {},
        startProfileSync: () {},
        stopProfileSync: () {},
        syncCurrentUserProfile: () async {},
        stopTaskNotifications: () async {},
        startTaskNotificationsForUser: (_) async {},
        applyFocusDefaults: () async {},
        preloadSelectedAvatarSkinPackage: (_) async {},
        shouldResumeStrictTimerSession: () async => false,
      ),
    );
    await pumpStartupGate(tester);

    expect(find.byKey(const Key('login_email_field')), findsOneWidget);
    expect(find.byKey(const Key('login_password_field')), findsOneWidget);
    expect(find.byKey(const Key('login_button')), findsOneWidget);
    expect(find.byKey(const Key('google_sign_in_button')), findsOneWidget);
    expect(find.byKey(const Key('sign_up_button')), findsOneWidget);
  });

  testWidgets('Sign up button opens separate sign-up screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      FocusBloomApp(
        authStateChanges: Stream<User?>.value(null),
        currentUserGetter: () => null,
        signOutAction: () async {},
        loadGoldForUser: (_) async {},
        loadSettingsForUser: (_) async {},
        clearGoldLocal: () {},
        clearSettingsLocal: () {},
        stopGoldSync: () {},
        stopSettingsSync: () {},
        startProfileSync: () {},
        stopProfileSync: () {},
        syncCurrentUserProfile: () async {},
        stopTaskNotifications: () async {},
        startTaskNotificationsForUser: (_) async {},
        applyFocusDefaults: () async {},
        preloadSelectedAvatarSkinPackage: (_) async {},
        shouldResumeStrictTimerSession: () async => false,
      ),
    );
    await pumpStartupGate(tester);

    await tester.tap(find.byKey(const Key('sign_up_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('signup_first_name_field')), findsOneWidget);
    expect(find.byKey(const Key('signup_last_name_field')), findsOneWidget);
    expect(find.byKey(const Key('signup_email_field')), findsOneWidget);
    expect(find.byKey(const Key('signup_password_field')), findsOneWidget);
    expect(find.byKey(const Key('create_account_button')), findsOneWidget);
    expect(find.byKey(const Key('return_to_login_button')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('return_to_login_button')));
    await tester.tap(find.byKey(const Key('return_to_login_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_email_field')), findsOneWidget);
    expect(find.byKey(const Key('signup_email_field')), findsNothing);
  });

  testWidgets('Signed-in user skips login and sees home screen', (
    WidgetTester tester,
  ) async {
    final mockUser = MockUser();
    when(() => mockUser.uid).thenReturn('test-user-1');
    when(() => mockUser.emailVerified).thenReturn(true);

    await tester.pumpWidget(
      FocusBloomApp(
        authStateChanges: Stream<User?>.value(mockUser),
        signedInHome: const Scaffold(body: Text('Home', key: Key('home_text'))),
        currentUserGetter: () => mockUser,
        sessionValidator: () async => true,
        signOutAction: () async {},
        loadGoldForUser: (_) async {},
        loadSettingsForUser: (_) async {},
        clearGoldLocal: () {},
        clearSettingsLocal: () {},
        stopGoldSync: () {},
        stopSettingsSync: () {},
        startProfileSync: () {},
        stopProfileSync: () {},
        syncCurrentUserProfile: () async {},
        stopTaskNotifications: () async {},
        startTaskNotificationsForUser: (_) async {},
        applyFocusDefaults: () async {},
        preloadSelectedAvatarSkinPackage: (_) async {},
        shouldResumeStrictTimerSession: () async => false,
      ),
    );
    await pumpStartupGate(tester);

    expect(find.byKey(const Key('home_text')), findsOneWidget);
    expect(find.byKey(const Key('login_email_field')), findsNothing);
  });

  testWidgets('Invalid session is routed to Login after startup check', (
    WidgetTester tester,
  ) async {
    final streamController = StreamController<User?>();
    final mockUser = MockUser();
    User? currentUser = mockUser;
    when(() => mockUser.uid).thenReturn('test-user-2');
    when(() => mockUser.emailVerified).thenReturn(true);

    try {
      final app = FocusBloomApp(
        authStateChanges: streamController.stream,
        signedInHome: const Scaffold(body: Text('Home', key: Key('home_text'))),
        currentUserGetter: () => currentUser,
        sessionValidator: () async => false,
        signOutAction: () async {
          currentUser = null;
          streamController.add(null);
        },
        loadGoldForUser: (_) async {},
        loadSettingsForUser: (_) async {},
        clearGoldLocal: () {},
        clearSettingsLocal: () {},
        stopGoldSync: () {},
        stopSettingsSync: () {},
        startProfileSync: () {},
        stopProfileSync: () {},
        syncCurrentUserProfile: () async {},
        stopTaskNotifications: () async {},
        startTaskNotificationsForUser: (_) async {},
        applyFocusDefaults: () async {},
        preloadSelectedAvatarSkinPackage: (_) async {},
        shouldResumeStrictTimerSession: () async => false,
      );

      streamController.add(mockUser);

      await tester.pumpWidget(app);
      await pumpStartupGate(tester);

      expect(find.byKey(const Key('login_email_field')), findsOneWidget);
      expect(find.byKey(const Key('home_text')), findsNothing);
    } finally {
      await streamController.close();
    }
  });

  testWidgets('Unverified signed-in user sees verification screen', (
    WidgetTester tester,
  ) async {
    final mockUser = MockUser();
    when(() => mockUser.uid).thenReturn('test-user-3');
    when(() => mockUser.email).thenReturn('test@example.com');
    when(() => mockUser.emailVerified).thenReturn(false);

    await tester.pumpWidget(
      FocusBloomApp(
        authStateChanges: Stream<User?>.value(mockUser),
        signedInHome: const Scaffold(body: Text('Home', key: Key('home_text'))),
        currentUserGetter: () => mockUser,
        sessionValidator: () async => true,
        signOutAction: () async {},
        loadGoldForUser: (_) async {},
        loadSettingsForUser: (_) async {},
        clearGoldLocal: () {},
        clearSettingsLocal: () {},
        stopGoldSync: () {},
        stopSettingsSync: () {},
        startProfileSync: () {},
        stopProfileSync: () {},
        syncCurrentUserProfile: () async {},
        stopTaskNotifications: () async {},
        startTaskNotificationsForUser: (_) async {},
        applyFocusDefaults: () async {},
        preloadSelectedAvatarSkinPackage: (_) async {},
        shouldResumeStrictTimerSession: () async => false,
      ),
    );
    await pumpStartupGate(tester);

    expect(find.text('Verify Your Email'), findsOneWidget);
    expect(find.byKey(const Key('home_text')), findsNothing);
    expect(find.byKey(const Key('login_email_field')), findsNothing);
  });
}
