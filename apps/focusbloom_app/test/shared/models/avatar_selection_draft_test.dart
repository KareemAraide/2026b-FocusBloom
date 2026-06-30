import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/avatar_selection_draft.dart';

void main() {
  group('AvatarSelectionDraft', () {
    test('creates draft with skin id', () {
      const draft = AvatarSelectionDraft(avatarId: 'orion');
      expect(draft.avatarId, 'orion');
    });

    test('copyWith updates skin id', () {
      const original = AvatarSelectionDraft(avatarId: 'orion');
      final updated = original.copyWith(avatarId: 'future_skin');
      expect(updated.avatarId, 'future_skin');
    });

    test('copyWith preserves unchanged skin id', () {
      const original = AvatarSelectionDraft(avatarId: 'orion');
      final updated = original.copyWith();
      expect(updated.avatarId, 'orion');
    });
  });
}
