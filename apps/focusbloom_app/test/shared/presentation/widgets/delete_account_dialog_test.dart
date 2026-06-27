import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/presentation/widgets/delete_account_dialog.dart';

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
}
