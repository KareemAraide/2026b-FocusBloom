import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/avatar/avatar_inventory_service.dart';
import '../../../shared/avatar/avatar_shop_catalog.dart';
import '../../../shared/models/avatar_selection_draft.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/avatar_square_tile.dart';

class AvatarStateSelectionScreen extends StatefulWidget {
  const AvatarStateSelectionScreen({
    super.key,
    required this.avatarId,
    required this.initialSelection,
    required this.inventory,
  });

  final String avatarId;
  final AvatarSelectionDraft initialSelection;
  final AvatarInventory inventory;

  @override
  State<AvatarStateSelectionScreen> createState() =>
      _AvatarStateSelectionScreenState();
}

class _AvatarStateSelectionScreenState
    extends State<AvatarStateSelectionScreen> {
  late AvatarSelectionDraft _selection;

  @override
  void initState() {
    super.initState();
    _selection = widget.initialSelection;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avatarId = AvatarAssetCatalog.normalizedAvatarId(widget.avatarId);
    final avatarItem = AvatarShopCatalog.avatarById(avatarId);
    return AppScaffold(
      title: AvatarShopCatalog.avatarName(avatarId),
      currentRoute: AppRoutes.settings,
      popToRootOnBack: false,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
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
                      avatarItem?.description ?? '',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    AvatarStatePreviewColumn(
                      avatarId: avatarId,
                      idleVariant: AvatarAssetCatalog.defaultVariant,
                      focusedVariant: AvatarAssetCatalog.defaultVariant,
                      celebratingVariant: AvatarAssetCatalog.defaultVariant,
                      sadVariant: AvatarAssetCatalog.defaultVariant,
                    ),
                  ],
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(
                    context,
                  ).pop(_selection.copyWith(avatarId: avatarId)),
                  icon: const Icon(Icons.check),
                  label: const Text('Equip Skin'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
