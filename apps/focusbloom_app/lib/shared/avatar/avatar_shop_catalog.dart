import 'avatar_asset_catalog.dart';

enum AvatarShopItemType { avatar, statePack }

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

class AvatarShopStatePackItem {
  const AvatarShopStatePackItem({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.avatarId,
    required this.state,
    required this.variant,
  });

  final String id;
  final String name;
  final String description;
  final double price;
  final String avatarId;
  final AvatarVisualState state;
  final String variant;
}

class AvatarShopCatalog {
  AvatarShopCatalog._();

  static const List<AvatarShopAvatarItem> avatars = <AvatarShopAvatarItem>[
    AvatarShopAvatarItem(
      id: 'luffy',
      name: 'Luffy',
      description: 'Default FocusBloom avatar.',
      price: 0,
    ),
    AvatarShopAvatarItem(
      id: 'hello_kitty',
      name: 'Hello Kitty',
      description: 'Cute and calm avatar set for your focus sessions.',
      price: 500,
    ),
    AvatarShopAvatarItem(
      id: 'stitch',
      name: 'Stitch',
      description: 'Playful blue avatar set for focus sessions.',
      price: 500,
    ),
  ];

  static const List<AvatarShopStatePackItem>
  statePacks = <AvatarShopStatePackItem>[
    AvatarShopStatePackItem(
      id: 'luffy_gear5_celebration',
      name: 'Gear 5 Celebration',
      description:
          'Special celebration state for Luffy after finishing focus sessions.',
      price: 1000,
      avatarId: 'luffy',
      state: AvatarVisualState.celebrating,
      variant: 'gear5_celebration',
    ),
  ];

  static AvatarShopAvatarItem? avatarById(String avatarId) {
    for (final item in avatars) {
      if (item.id == avatarId) return item;
    }
    return null;
  }

  static AvatarShopStatePackItem? packById(String packId) {
    for (final item in statePacks) {
      if (item.id == packId) return item;
    }
    return null;
  }

  static List<AvatarShopStatePackItem> packsForState({
    required String avatarId,
    required AvatarVisualState state,
  }) {
    return statePacks
        .where((item) => item.avatarId == avatarId && item.state == state)
        .toList(growable: false);
  }

  static String avatarName(String avatarId) {
    return avatarById(avatarId)?.name ?? avatarId;
  }

  static String variantLabel({
    required String avatarId,
    required AvatarVisualState state,
    required String variant,
  }) {
    if (variant == AvatarAssetCatalog.defaultVariant) {
      return 'Default';
    }
    for (final pack in packsForState(avatarId: avatarId, state: state)) {
      if (pack.variant == variant) return pack.name;
    }
    return variant;
  }
}
