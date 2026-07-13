import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/avatar/avatar_asset_catalog.dart';

void main() {
  group('AvatarAssetCatalog', () {
    test('has correct default skin package', () {
      expect(AvatarAssetCatalog.defaultSkinPackageId, 'orion');
    });

    test('lists all available skin packages', () {
      expect(AvatarAssetCatalog.skinPackageIds, [
        'orion',
        'project_orion',
        'moon_bunny',
        'kairo',
      ]);
    });

    test('hasSkinPackage returns true for valid skin packages', () {
      expect(AvatarAssetCatalog.hasSkinPackage('orion'), true);
      expect(AvatarAssetCatalog.hasSkinPackage('project_orion'), true);
      expect(AvatarAssetCatalog.hasSkinPackage('moon_bunny'), true);
      expect(AvatarAssetCatalog.hasSkinPackage('kairo'), true);
    });

    test('hasSkinPackage returns false for invalid skin packages', () {
      expect(AvatarAssetCatalog.hasSkinPackage('invalid'), false);
      expect(AvatarAssetCatalog.hasSkinPackage(''), false);
    });

    test('normalizedSkinPackageId returns default for invalid', () {
      expect(AvatarAssetCatalog.normalizedSkinPackageId('invalid'), 'orion');
      expect(AvatarAssetCatalog.normalizedSkinPackageId(''), 'orion');
      expect(AvatarAssetCatalog.normalizedSkinPackageId('   '), 'orion');
    });

    test('normalizedSkinPackageId trims and returns valid skin package', () {
      expect(AvatarAssetCatalog.normalizedSkinPackageId('  orion  '), 'orion');
      expect(
        AvatarAssetCatalog.normalizedSkinPackageId('  project_orion  '),
        'project_orion',
      );
      expect(
        AvatarAssetCatalog.normalizedSkinPackageId('  moon_bunny  '),
        'moon_bunny',
      );
      expect(
        AvatarAssetCatalog.normalizedSkinPackageId('  kairo  '),
        'kairo',
      );
    });

    test('pathFor builds correct asset path for idle state', () {
      final path = AvatarAssetCatalog.pathFor(
        skinPackageId: 'orion',
        state: AvatarVisualState.idle,
      );
      expect(path, 'assets/avatars/orion/default/idle.png');
    });

    test('pathFor builds correct asset path for focused state', () {
      final path = AvatarAssetCatalog.pathFor(
        skinPackageId: 'orion',
        state: AvatarVisualState.focused,
      );
      expect(path, 'assets/avatars/orion/default/focused.png');
    });

    test('pathFor builds correct asset path for sad state', () {
      final path = AvatarAssetCatalog.pathFor(
        skinPackageId: 'orion',
        state: AvatarVisualState.sad,
      );
      expect(path, 'assets/avatars/orion/default/sad.png');
    });

    test('pathFor builds correct asset path for Project Orion skin', () {
      final path = AvatarAssetCatalog.pathFor(
        skinPackageId: 'project_orion',
        state: AvatarVisualState.focused,
      );
      expect(path, 'assets/avatars/orion/project_orion/focused.png');
    });

    test('pathFor builds correct asset path for Project Orion skin', () {
      final path = AvatarAssetCatalog.pathFor(
        skinPackageId: 'project_orion',
        state: AvatarVisualState.focused,
      );
      expect(path, 'assets/avatars/orion/project_orion/focused.png');
    });

    test('pathFor builds correct asset path for Moon Bunny skin', () {
      final path = AvatarAssetCatalog.pathFor(
        skinPackageId: 'moon_bunny',
        state: AvatarVisualState.celebrating,
      );
      expect(path, 'assets/avatars/orion/moon_bunny/celebrating.png');
    });

     test('pathFor builds correct asset path for kairo skin', () {
      final path = AvatarAssetCatalog.pathFor(
        skinPackageId: 'kairo',
        state: AvatarVisualState.focused,
      );
      expect(path, 'assets/avatars/orion/kairo/focused.png');
    });



    test('pathFor normalizes invalid inputs', () {
      final path = AvatarAssetCatalog.pathFor(
        skinPackageId: 'invalid',
        state: AvatarVisualState.idle,
      );
      expect(path, 'assets/avatars/orion/default/idle.png');
    });
  });
}
