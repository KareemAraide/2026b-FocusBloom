import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/presentation/widgets/delete_account_dialog.dart';
import 'package:mocktail/mocktail.dart';

class MockUser extends Mock implements User {}

class MockUserInfo extends Mock implements UserInfo {}

void main() {
  testWidgets('requires explicit DELETE confirmation before submit', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DeleteAccountDialog())),
    );

    await tester.enterText(
      find.byKey(const Key('delete_account_password_field')),
      'password',
    );
    await tester.enterText(
      find.byKey(const Key('delete_account_confirmation_field')),
      'delete',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pump();

    expect(
      find.text('Type DELETE to confirm account deletion.'),
      findsOneWidget,
    );
  });

  testWidgets('Google-only delete path does not ask for an email password', (
    tester,
  ) async {
    final user = MockUser();
    final googleProvider = MockUserInfo();
    when(() => googleProvider.providerId).thenReturn('google.com');
    when(() => user.providerData).thenReturn([googleProvider]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DeleteAccountDialog(user: user)),
      ),
    );

    expect(
      find.byKey(const Key('delete_account_password_field')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('delete_account_confirmation_field')),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pump();

    expect(
      find.text('Type DELETE to confirm account deletion.'),
      findsOneWidget,
    );
  });
}
