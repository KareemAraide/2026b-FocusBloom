import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';

class FriendAvatar extends StatelessWidget {
  const FriendAvatar({super.key, required this.skinPackageId, this.size = 48});

  final String? skinPackageId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final resolvedSkinPackageId = AvatarAssetCatalog.normalizedSkinPackageId(
      skinPackageId ?? AvatarAssetCatalog.defaultSkinPackageId,
    );
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Image.asset(
          AvatarAssetCatalog.pathFor(skinPackageId: resolvedSkinPackageId),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
        ),
      ),
    );
  }
}
