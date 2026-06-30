import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/avatar/avatar_inventory_service.dart';
import '../../../shared/avatar/avatar_shop_catalog.dart';
import '../../../shared/models/skin_package_selection_draft.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/avatar_square_tile.dart';
import 'skin_package_preview_screen.dart';

class OwnedSkinsScreen extends StatelessWidget {
  const OwnedSkinsScreen({super.key, required this.selection});

  final SkinPackageSelectionDraft selection;

  SkinPackageSelectionDraft _selectionForSkinPackage({
    required AvatarInventory inventory,
    required String skinPackageId,
  }) {
    return SkinPackageSelectionDraft(
      skinPackageId: AvatarAssetCatalog.normalizedSkinPackageId(skinPackageId),
    );
  }

  Future<void> _openSkinPackagePreview(
    BuildContext context, {
    required AvatarInventory inventory,
    required String skinPackageId,
  }) async {
    final initial = _selectionForSkinPackage(
      inventory: inventory,
      skinPackageId: skinPackageId,
    );
    final result = await Navigator.of(context).push<SkinPackageSelectionDraft>(
      MaterialPageRoute<SkinPackageSelectionDraft>(
        builder: (_) => SkinPackagePreviewScreen(
          skinPackageId: skinPackageId,
          initialSelection: initial,
          inventory: inventory,
        ),
      ),
    );

    if (result == null || !context.mounted) return;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppScaffold(
      title: 'Owned Skins',
      currentRoute: AppRoutes.settings,
      popToRootOnBack: false,
      body: SafeArea(
        child: StreamBuilder<AvatarInventory>(
          stream: AvatarInventoryService.instance.watchInventory(),
          builder: (context, snapshot) {
            final inventory = snapshot.data ?? AvatarInventory.defaults;
            final owned = inventory.ownedSkinPackageIds.toList(growable: false)
              ..sort();

            return NotificationListener<OverscrollIndicatorNotification>(
              onNotification: (notification) {
                notification.disallowIndicator();
                return true;
              },
              child: ListView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                children: [
                  Text(
                    'Choose a complete avatar skin package.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 14),
                  if (owned.isEmpty)
                    Text(
                      'No owned skins yet.',
                      style: theme.textTheme.bodyMedium,
                    )
                  else
                    GridView.builder(
                      itemCount: owned.length,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 0.92,
                          ),
                      itemBuilder: (context, index) {
                        final skinPackageId = owned[index];
                        return AvatarSquareTile(
                          title: AvatarShopCatalog.skinPackageName(
                            skinPackageId,
                          ),
                          skinPackageId: skinPackageId,
                          state: AvatarVisualState.idle,
                          onTap: () => _openSkinPackagePreview(
                            context,
                            inventory: inventory,
                            skinPackageId: skinPackageId,
                          ),
                          selected: skinPackageId == selection.skinPackageId,
                        );
                      },
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
