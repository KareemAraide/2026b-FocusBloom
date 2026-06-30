import 'avatar_asset_catalog.dart';

class AvatarShopAvatarItem {
  const AvatarShopAvatarItem({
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

  static const List<AvatarShopAvatarItem> avatars = <AvatarShopAvatarItem>[
    AvatarShopAvatarItem(
      id: 'orion',
      name: 'Orion',
      description: 'A brave warrior with a free spirit and steady resolve.',
      price: 0,
    ),
    AvatarShopAvatarItem(
      id: 'project_orion',
      name: 'Project Orion',
      description:
          'A brave warrior with a free spirit and steady resolve, reimagined in dark armor and glowing light.',
      price: 500,
    ),
  ];

  static AvatarShopAvatarItem? avatarById(String avatarId) {
    for (final item in avatars) {
      if (item.id == avatarId) return item;
    }
    return null;
  }

  static String avatarName(String avatarId) {
    final normalized = AvatarAssetCatalog.normalizedAvatarId(avatarId);
    return avatarById(normalized)?.name ?? normalized;
  }

  static String variantLabel({
    required String avatarId,
    required AvatarVisualState state,
    required String variant,
  }) {
    if (variant == AvatarAssetCatalog.defaultVariant) {
      return 'Default';
    }
    return variant;
  }
}
