import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../data/friend_profile_service.dart';

class FriendAvatar extends StatelessWidget {
  const FriendAvatar({
    super.key,
    required this.friendUid,
    this.skinPackageId,
    this.state = AvatarVisualState.idle,
    this.size = 48,
  });

  final String friendUid;
  final String? skinPackageId;
  final AvatarVisualState state;
  final double size;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: FriendProfileService.instance.watchProfile(friendUid),
      builder: (context, snapshot) {
        final liveSkinPackageId = snapshot.data?.skinPackageId;
        final liveState = snapshot.data?.avatarState;
        return _AvatarImage(
          skinPackageId: liveSkinPackageId ?? skinPackageId,
          state: liveState ?? state,
          size: size,
        );
      },
    );
  }
}

class _AvatarImage extends StatelessWidget {
  const _AvatarImage({
    required this.skinPackageId,
    required this.state,
    required this.size,
  });

  final String? skinPackageId;
  final AvatarVisualState state;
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
          AvatarAssetCatalog.pathFor(
            skinPackageId: resolvedSkinPackageId,
            state: state,
          ),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
        ),
      ),
    );
  }
}
