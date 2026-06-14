import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/platform/focus_mode_platform_service.dart';
import 'package:focusbloom/shared/presentation/widgets/focus_mode_settings_dialog.dart';
import 'package:focusbloom/shared/state/focus_mode_store.dart';

void main() {
  const apps = <FocusModeAppInfo>[
    FocusModeAppInfo(id: 'com.alpha', label: 'Alpha'),
    FocusModeAppInfo(id: 'com.beta', label: 'Beta'),
    FocusModeAppInfo(id: 'com.gamma', label: 'Gamma'),
  ];

  Widget buildSubject({
    required FocusModeSettingsDraft draft,
    required bool hasAppBlockingPermission,
    required ValueChanged<FocusModeSettingsDraft> onChanged,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: FocusModeSettingsSection(
            draft: draft,
            availableApps: apps,
            currentDeviceMode: FocusRingerMode.normal,
            hasDoNotDisturbPermission: true,
            hasAppBlockingPermission: hasAppBlockingPermission,
            onChanged: onChanged,
            onOpenDoNotDisturbSettings: () async {},
            onOpenAppBlockingSettings: () async {},
          ),
        ),
      ),
    );
  }

  testWidgets('shows every app when search is empty', (tester) async {
    await tester.pumpWidget(
      buildSubject(
        draft: const FocusModeSettingsDraft(
          enabled: true,
          strictMode: false,
          useDoNotDisturb: false,
          targetRingerMode: FocusRingerMode.keepCurrent,
          blockedApps: <String>{},
        ),
        hasAppBlockingPermission: true,
        onChanged: (_) {},
      ),
    );

    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('Gamma'), findsOneWidget);
  });

  testWidgets('keeps selected apps checked but disabled without permission', (
    tester,
  ) async {
    var changed = false;
    await tester.pumpWidget(
      buildSubject(
        draft: const FocusModeSettingsDraft(
          enabled: true,
          strictMode: false,
          useDoNotDisturb: false,
          targetRingerMode: FocusRingerMode.keepCurrent,
          blockedApps: <String>{'com.beta'},
        ),
        hasAppBlockingPermission: false,
        onChanged: (_) {
          changed = true;
        },
      ),
    );

    final betaTile = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'Beta'),
    );
    final selectAll = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Select All'),
    );

    expect(betaTile.value, true);
    expect(betaTile.enabled, false);
    expect(selectAll.onPressed, isNull);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Select All'));

    expect(changed, false);
  });

  testWidgets('search filters apps and select all selects visible matches', (
    tester,
  ) async {
    FocusModeSettingsDraft? changedDraft;
    await tester.pumpWidget(
      buildSubject(
        draft: const FocusModeSettingsDraft(
          enabled: true,
          strictMode: false,
          useDoNotDisturb: false,
          targetRingerMode: FocusRingerMode.keepCurrent,
          blockedApps: <String>{},
        ),
        hasAppBlockingPermission: true,
        onChanged: (draft) {
          changedDraft = draft;
        },
      ),
    );

    await tester.enterText(find.byType(TextField), 'ga');
    await tester.pump();

    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Beta'), findsNothing);
    expect(find.text('Gamma'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Select All'));

    expect(changedDraft?.blockedApps, <String>{'com.gamma'});
  });
}
