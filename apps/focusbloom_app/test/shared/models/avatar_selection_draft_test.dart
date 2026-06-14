import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/avatar_selection_draft.dart';

void main() {
  group('AvatarSelectionDraft', () {
    test('creates draft with all variants', () {
      final draft = AvatarSelectionDraft(
        avatarId: 'luffy',
        idleVariant: 'default',
        focusedVariant: 'default',
        celebratingVariant: 'gear5_celebration',
      );
      expect(draft.avatarId, 'luffy');
      expect(draft.idleVariant, 'default');
      expect(draft.focusedVariant, 'default');
      expect(draft.celebratingVariant, 'gear5_celebration');
    });

    test('copyWith preserves unchanged variants', () {
      final original = AvatarSelectionDraft(
        avatarId: 'hello_kitty',
        idleVariant: 'default',
        focusedVariant: 'default',
        celebratingVariant: 'default',
      );
      final updated = original.copyWith(avatarId: 'stitch');
      expect(updated.avatarId, 'stitch');
      expect(updated.idleVariant, 'default');
      expect(updated.focusedVariant, 'default');
      expect(updated.celebratingVariant, 'default');
    });

    test('copyWith updates single variant', () {
      final original = AvatarSelectionDraft(
        avatarId: 'luffy',
        idleVariant: 'default',
        focusedVariant: 'default',
        celebratingVariant: 'default',
      );
      final updated = original.copyWith(celebratingVariant: 'gear5_celebration');
      expect(updated.celebratingVariant, 'gear5_celebration');
      expect(updated.avatarId, 'luffy');
      expect(updated.idleVariant, 'default');
    });

    test('copyWith can update multiple fields', () {
      final original = AvatarSelectionDraft(
        avatarId: 'luffy',
        idleVariant: 'default',
        focusedVariant: 'default',
        celebratingVariant: 'default',
      );
      final updated = original.copyWith(
        avatarId: 'stitch',
        focusedVariant: 'focused_custom',
      );
      expect(updated.avatarId, 'stitch');
      expect(updated.focusedVariant, 'focused_custom');
      expect(updated.idleVariant, 'default');
    });
  });
}
