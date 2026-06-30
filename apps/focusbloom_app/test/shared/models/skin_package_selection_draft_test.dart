import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/skin_package_selection_draft.dart';

void main() {
  group('SkinPackageSelectionDraft', () {
    test('creates draft with skin id', () {
      const draft = SkinPackageSelectionDraft(skinPackageId: 'orion');
      expect(draft.skinPackageId, 'orion');
    });

    test('copyWith updates skin id', () {
      const original = SkinPackageSelectionDraft(skinPackageId: 'orion');
      final updated = original.copyWith(skinPackageId: 'future_skin');
      expect(updated.skinPackageId, 'future_skin');
    });

    test('copyWith preserves unchanged skin id', () {
      const original = SkinPackageSelectionDraft(skinPackageId: 'orion');
      final updated = original.copyWith();
      expect(updated.skinPackageId, 'orion');
    });
  });
}
