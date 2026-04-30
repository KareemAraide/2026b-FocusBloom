import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

import 'package:focusbloom/app/focusbloom_app.dart';

void main() {
  testWidgets('Login screen renders required fields and buttons', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const FocusBloomApp());

    expect(find.byKey(const Key('login_email_field')), findsOneWidget);
    expect(find.byKey(const Key('login_password_field')), findsOneWidget);
    expect(find.byKey(const Key('login_button')), findsOneWidget);
    expect(find.byKey(const Key('sign_up_button')), findsOneWidget);
  });
}
