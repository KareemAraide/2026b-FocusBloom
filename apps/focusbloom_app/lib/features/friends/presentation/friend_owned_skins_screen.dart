import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/avatar/avatar_inventory_service.dart';
import '../../../shared/avatar/avatar_shop_catalog.dart';
import '../../../shared/models/skin_package_selection_draft.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/avatar_square_tile.dart';
import '../../settings/presentation/skin_package_preview_screen.dart';

class FriendOwnedSkinsScreen extends StatelessWidget {
  const FriendOwnedSkinsScreen({
    super.key,
    required this.friendName,
    required this.selectedSkinPackageId,
    required this.ownedSkinPackageIds,
  });

  final String friendName;
  final String selectedSkinPackageId;
  final Iterable<String> ownedSkinPackageIds;

  Future<void> _openSkinPackagePreview(
    BuildContext context, {
    required String skinPackageId,
  }) async {
    final normalizedSkinPackageId = AvatarAssetCatalog.normalizedSkinPackageId(
      skinPackageId,
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SkinPackagePreviewScreen(
          skinPackageId: normalizedSkinPackageId,
          initialSelection: SkinPackageSelectionDraft(
            skinPackageId: normalizedSkinPackageId,
          ),
          inventory: AvatarInventory(
            ownedSkinPackageIds: ownedSkinPackageIds
                .map(AvatarAssetCatalog.normalizedSkinPackageId)
                .toSet(),
          ),
          readOnly: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = AvatarAssetCatalog.normalizedSkinPackageId(
      selectedSkinPackageId,
    );
    final owned =
        ownedSkinPackageIds
            .map(AvatarAssetCatalog.normalizedSkinPackageId)
            .toSet()
            .toList(growable: false)
          ..sort();

    return AppScaffold(
      title: 'Owned Skins',
      currentRoute: AppRoutes.friends,
      popToRootOnBack: false,
      showNotificationsAction: false,
      body: SafeArea(
        child: NotificationListener<OverscrollIndicatorNotification>(
          onNotification: (notification) {
            notification.disallowIndicator();
            return true;
          },
          child: ListView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            children: [
              Text(
                '$friendName owns these avatar skin packages.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              if (owned.isEmpty)
                Text('No visible skins.', style: theme.textTheme.bodyMedium)
              else
                GridView.builder(
                  itemCount: owned.length,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.92,
                  ),
                  itemBuilder: (context, index) {
                    final skinPackageId = owned[index];
                    return AvatarSquareTile(
                      title: AvatarShopCatalog.skinPackageName(skinPackageId),
                      skinPackageId: skinPackageId,
                      state: AvatarVisualState.idle,
                      onTap: () => _openSkinPackagePreview(
                        context,
                        skinPackageId: skinPackageId,
                      ),
                      selected: skinPackageId == selected,
                      footerText: skinPackageId == selected ? 'Equipped' : null,
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
