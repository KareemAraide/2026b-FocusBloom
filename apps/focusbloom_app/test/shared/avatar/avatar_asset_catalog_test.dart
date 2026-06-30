import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/avatar/avatar_asset_catalog.dart';

void main() {
  group('AvatarAssetCatalog', () {
    test('has correct default avatar and variant', () {
      expect(AvatarAssetCatalog.defaultAvatarId, 'orion');
      expect(AvatarAssetCatalog.defaultVariant, 'default');
    });

    test('lists all available avatars', () {
      expect(AvatarAssetCatalog.avatarIds, ['orion', 'project_orion']);
    });

    test('hasAvatar returns true for valid avatars', () {
      expect(AvatarAssetCatalog.hasAvatar('orion'), true);
      expect(AvatarAssetCatalog.hasAvatar('project_orion'), true);
    });

    test('hasAvatar returns false for invalid avatars', () {
      expect(AvatarAssetCatalog.hasAvatar('invalid'), false);
      expect(AvatarAssetCatalog.hasAvatar(''), false);
    });

    test('hasVariant checks for valid variants', () {
      expect(
        AvatarAssetCatalog.hasVariant(
          avatarId: 'orion',
          state: AvatarVisualState.celebrating,
          variant: 'default',
        ),
        true,
      );
    });

    test('hasVariant returns false for nonexistent variants', () {
      expect(
        AvatarAssetCatalog.hasVariant(
          avatarId: 'orion',
          state: AvatarVisualState.idle,
          variant: 'nonexistent',
        ),
        false,
      );
      expect(
        AvatarAssetCatalog.hasVariant(
          avatarId: 'invalid_avatar',
          state: AvatarVisualState.idle,
          variant: 'default',
        ),
        false,
      );
    });

    test('normalizedAvatarId returns default for invalid', () {
      expect(AvatarAssetCatalog.normalizedAvatarId('invalid'), 'orion');
      expect(AvatarAssetCatalog.normalizedAvatarId(''), 'orion');
      expect(AvatarAssetCatalog.normalizedAvatarId('   '), 'orion');
    });

    test('normalizedAvatarId trims and returns valid avatar', () {
      expect(AvatarAssetCatalog.normalizedAvatarId('  orion  '), 'orion');
      expect(
        AvatarAssetCatalog.normalizedAvatarId('  project_orion  '),
        'project_orion',
      );
    });

    test('normalizedVariant defaults to "default" for empty', () {
      final variant = AvatarAssetCatalog.normalizedVariant(
        avatarId: 'orion',
        state: AvatarVisualState.idle,
        variant: '',
      );
      expect(variant, 'default');
    });

    test('normalizedVariant defaults for nonexistent variants', () {
      final variant = AvatarAssetCatalog.normalizedVariant(
        avatarId: 'orion',
        state: AvatarVisualState.idle,
        variant: 'nonexistent',
      );
      expect(variant, 'default');
    });

    test('normalizedVariant returns valid variant', () {
      final variant = AvatarAssetCatalog.normalizedVariant(
        avatarId: 'orion',
        state: AvatarVisualState.celebrating,
        variant: 'default',
      );
      expect(variant, 'default');
    });

    test('pathFor builds correct asset path for idle state', () {
      final path = AvatarAssetCatalog.pathFor(
        avatarId: 'orion',
        state: AvatarVisualState.idle,
      );
      expect(path, 'assets/avatars/orion/default/idle.png');
    });

    test('pathFor builds correct asset path for focused state', () {
      final path = AvatarAssetCatalog.pathFor(
        avatarId: 'orion',
        state: AvatarVisualState.focused,
      );
      expect(path, 'assets/avatars/orion/default/focused.png');
    });

    test('pathFor builds correct asset path for sad state', () {
      final path = AvatarAssetCatalog.pathFor(
        avatarId: 'orion',
        state: AvatarVisualState.sad,
      );
      expect(path, 'assets/avatars/orion/default/sad.png');
    });

    test('pathFor builds correct asset path for Project Orion skin', () {
      final path = AvatarAssetCatalog.pathFor(
        avatarId: 'project_orion',
        state: AvatarVisualState.focused,
      );
      expect(path, 'assets/avatars/orion/project_orion/focused.png');
    });

    test('pathFor normalizes invalid inputs', () {
      final path = AvatarAssetCatalog.pathFor(
        avatarId: 'invalid',
        state: AvatarVisualState.idle,
      );
      expect(path, 'assets/avatars/orion/default/idle.png');
    });
  });
}
