import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/avatar/avatar_asset_catalog.dart';

void main() {
  group('AvatarAssetCatalog', () {
    test('has correct default avatar and variant', () {
      expect(AvatarAssetCatalog.defaultAvatarId, 'luffy');
      expect(AvatarAssetCatalog.defaultVariant, 'default');
    });

    test('lists all available avatars', () {
      expect(AvatarAssetCatalog.avatarIds, ['luffy', 'hello_kitty', 'stitch']);
    });

    test('hasAvatar returns true for valid avatars', () {
      expect(AvatarAssetCatalog.hasAvatar('luffy'), true);
      expect(AvatarAssetCatalog.hasAvatar('hello_kitty'), true);
      expect(AvatarAssetCatalog.hasAvatar('stitch'), true);
    });

    test('hasAvatar returns false for invalid avatars', () {
      expect(AvatarAssetCatalog.hasAvatar('invalid'), false);
      expect(AvatarAssetCatalog.hasAvatar(''), false);
    });

    test('hasVariant checks for valid variants', () {
      expect(
        AvatarAssetCatalog.hasVariant(
          avatarId: 'luffy',
          state: AvatarVisualState.celebrating,
          variant: 'gear5_celebration',
        ),
        true,
      );
      expect(
        AvatarAssetCatalog.hasVariant(
          avatarId: 'hello_kitty',
          state: AvatarVisualState.idle,
          variant: 'default',
        ),
        true,
      );
    });

    test('hasVariant returns false for nonexistent variants', () {
      expect(
        AvatarAssetCatalog.hasVariant(
          avatarId: 'luffy',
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
      expect(AvatarAssetCatalog.normalizedAvatarId('invalid'), 'luffy');
      expect(AvatarAssetCatalog.normalizedAvatarId(''), 'luffy');
      expect(AvatarAssetCatalog.normalizedAvatarId('   '), 'luffy');
    });

    test('normalizedAvatarId trims and returns valid avatar', () {
      expect(AvatarAssetCatalog.normalizedAvatarId('  stitch  '), 'stitch');
      expect(AvatarAssetCatalog.normalizedAvatarId('hello_kitty'), 'hello_kitty');
    });

    test('normalizedVariant defaults to "default" for empty', () {
      final variant = AvatarAssetCatalog.normalizedVariant(
        avatarId: 'luffy',
        state: AvatarVisualState.idle,
        variant: '',
      );
      expect(variant, 'default');
    });

    test('normalizedVariant defaults for nonexistent variants', () {
      final variant = AvatarAssetCatalog.normalizedVariant(
        avatarId: 'luffy',
        state: AvatarVisualState.idle,
        variant: 'nonexistent',
      );
      expect(variant, 'default');
    });

    test('normalizedVariant returns valid variant', () {
      final variant = AvatarAssetCatalog.normalizedVariant(
        avatarId: 'luffy',
        state: AvatarVisualState.celebrating,
        variant: 'gear5_celebration',
      );
      expect(variant, 'gear5_celebration');
    });

    test('pathFor builds correct asset path for idle state', () {
      final path = AvatarAssetCatalog.pathFor(
        avatarId: 'luffy',
        state: AvatarVisualState.idle,
      );
      expect(path, 'assets/avatars/luffy/idle/default.png');
    });

    test('pathFor builds correct asset path for focused state', () {
      final path = AvatarAssetCatalog.pathFor(
        avatarId: 'stitch',
        state: AvatarVisualState.focused,
      );
      expect(path, 'assets/avatars/stitch/focused/default.png');
    });

    test('pathFor builds correct asset path with variant', () {
      final path = AvatarAssetCatalog.pathFor(
        avatarId: 'luffy',
        state: AvatarVisualState.celebrating,
        variant: 'gear5_celebration',
      );
      expect(path, 'assets/avatars/luffy/celebrating/gear5_celebration.png');
    });

    test('pathFor normalizes invalid inputs', () {
      final path = AvatarAssetCatalog.pathFor(
        avatarId: 'invalid',
        state: AvatarVisualState.idle,
      );
      expect(path, 'assets/avatars/luffy/idle/default.png');
    });
  });
}
