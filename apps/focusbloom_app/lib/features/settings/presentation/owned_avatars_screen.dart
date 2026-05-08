import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/avatar/avatar_inventory_service.dart';
import '../../../shared/avatar/avatar_shop_catalog.dart';
import '../../../shared/models/avatar_selection_draft.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/avatar_square_tile.dart';
import 'avatar_state_selection_screen.dart';

class OwnedAvatarsScreen extends StatelessWidget {
  const OwnedAvatarsScreen({super.key, required this.selection});

  final AvatarSelectionDraft selection;

  AvatarSelectionDraft _selectionForAvatar({
    required AvatarInventory inventory,
    required String avatarId,
  }) {
    final idle = inventory
        .variantsForState(avatarId: avatarId, state: AvatarVisualState.idle)
        .toList(growable: false);
    final focused = inventory
        .variantsForState(avatarId: avatarId, state: AvatarVisualState.focused)
        .toList(growable: false);
    final celebrating = inventory
        .variantsForState(
          avatarId: avatarId,
          state: AvatarVisualState.celebrating,
        )
        .toList(growable: false);

    String pick(List<String> values, String preferred) {
      if (values.contains(preferred)) return preferred;
      return AvatarAssetCatalog.defaultVariant;
    }

    return AvatarSelectionDraft(
      avatarId: avatarId,
      idleVariant: pick(idle, selection.idleVariant),
      focusedVariant: pick(focused, selection.focusedVariant),
      celebratingVariant: pick(celebrating, selection.celebratingVariant),
    );
  }

  Future<void> _openAvatarStateEditor(
    BuildContext context, {
    required AvatarInventory inventory,
    required String avatarId,
  }) async {
    final initial = _selectionForAvatar(
      inventory: inventory,
      avatarId: avatarId,
    );
    final result = await Navigator.of(context).push<AvatarSelectionDraft>(
      MaterialPageRoute<AvatarSelectionDraft>(
        builder: (_) => AvatarStateSelectionScreen(
          avatarId: avatarId,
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
      title: 'Owned Avatars',
      currentRoute: AppRoutes.settings,
      popToRootOnBack: false,
      body: SafeArea(
        child: StreamBuilder<AvatarInventory>(
          stream: AvatarInventoryService.instance.watchInventory(),
          builder: (context, snapshot) {
            final inventory = snapshot.data ?? AvatarInventory.defaults;
            final owned = inventory.ownedAvatarIds.toList(growable: false)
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
                    'Choose an avatar to customize its Idle, Focused, and Celebrating states.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 14),
                  if (owned.isEmpty)
                    Text(
                      'No owned avatars yet.',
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
                        final avatarId = owned[index];
                        return AvatarSquareTile(
                          title: AvatarShopCatalog.avatarName(avatarId),
                          avatarId: avatarId,
                          state: AvatarVisualState.idle,
                          variant: AvatarAssetCatalog.defaultVariant,
                          onTap: () => _openAvatarStateEditor(
                            context,
                            inventory: inventory,
                            avatarId: avatarId,
                          ),
                          selected: avatarId == selection.avatarId,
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
