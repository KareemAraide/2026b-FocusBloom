import 'avatar_asset_catalog.dart';

class AvatarSkinPackage {
  const AvatarSkinPackage({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
  });

  final String id;
  final String name;
  final String description;
  final double price;
}

class AvatarShopCatalog {
  AvatarShopCatalog._();

  static const List<AvatarSkinPackage> skinPackages = <AvatarSkinPackage>[
    AvatarSkinPackage(
      id: 'orion',
      name: 'Orion',
      description: 'A brave warrior with a free spirit and steady resolve.',
      price: 0,
    ),
    AvatarSkinPackage(
      id: 'project_orion',
      name: 'Project Orion',
      description:
          'A brave warrior with a free spirit and steady resolve, reimagined in dark armor and glowing light.',
      price: 500,
    ),
    AvatarSkinPackage(
      id: 'moon_bunny',
      name: 'Moon Bunny',
      description: 'A soft celestial bunny wrapped in a starry cloak.',
      price: 500,
    ),

    AvatarSkinPackage(
      id: 'kairo',
      name: 'Kairo',
      description:
          'A serene guardian whose quiet determination guides every focus session.',
      price: 500,
    ),
  ];

  static AvatarSkinPackage? skinPackageById(String skinPackageId) {
    for (final item in skinPackages) {
      if (item.id == skinPackageId) return item;
    }
    return null;
  }

  static String skinPackageName(String skinPackageId) {
    final normalized = AvatarAssetCatalog.normalizedSkinPackageId(
      skinPackageId,
    );
    return skinPackageById(normalized)?.name ?? normalized;
  }
}
