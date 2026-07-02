import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/avatar/avatar_shop_catalog.dart';

void main() {
  group('AvatarShopCatalog', () {
    test('includes Moon Bunny as a paid skin package', () {
      final moonBunny = AvatarShopCatalog.skinPackageById('moon_bunny');

      expect(moonBunny, isNotNull);
      expect(moonBunny!.name, 'Moon Bunny');
      expect(
        moonBunny.description,
        'A soft celestial bunny wrapped in a starry cloak.',
      );
      expect(moonBunny.price, 500);
    });

    test('resolves Moon Bunny package name', () {
      expect(AvatarShopCatalog.skinPackageName('moon_bunny'), 'Moon Bunny');
    });
  });
}
