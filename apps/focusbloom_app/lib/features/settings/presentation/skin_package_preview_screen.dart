import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/avatar/avatar_inventory_service.dart';
import '../../../shared/avatar/avatar_shop_catalog.dart';
import '../../../shared/models/skin_package_selection_draft.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/avatar_square_tile.dart';

class SkinPackagePreviewScreen extends StatefulWidget {
  const SkinPackagePreviewScreen({
    super.key,
    required this.skinPackageId,
    required this.initialSelection,
    required this.inventory,
    this.readOnly = false,
  });

  final String skinPackageId;
  final SkinPackageSelectionDraft initialSelection;
  final AvatarInventory inventory;
  final bool readOnly;

  @override
  State<SkinPackagePreviewScreen> createState() =>
      _SkinPackagePreviewScreenState();
}

class _SkinPackagePreviewScreenState extends State<SkinPackagePreviewScreen> {
  late SkinPackageSelectionDraft _selection;

  @override
  void initState() {
    super.initState();
    _selection = widget.initialSelection;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final skinPackageId = AvatarAssetCatalog.normalizedSkinPackageId(
      widget.skinPackageId,
    );
    final skinPackage = AvatarShopCatalog.skinPackageById(skinPackageId);
    return AppScaffold(
      title: AvatarShopCatalog.skinPackageName(skinPackageId),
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
                      skinPackage?.description ?? '',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    AvatarStatePreviewColumn(skinPackageId: skinPackageId),
                  ],
                ),
              ),
            ),
            if (!widget.readOnly)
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
                    ).pop(_selection.copyWith(skinPackageId: skinPackageId)),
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
