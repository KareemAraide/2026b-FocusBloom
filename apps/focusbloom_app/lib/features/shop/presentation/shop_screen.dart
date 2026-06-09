import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/avatar/avatar_inventory_service.dart';
import '../../../shared/avatar/avatar_shop_catalog.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/avatar_square_tile.dart';
import '../../../shared/presentation/widgets/offline_notice.dart';
import '../../../shared/state/app_connectivity_store.dart';
import '../../../shared/state/app_gold_store.dart';

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  String? _busyItemId;

  @override
  void initState() {
    super.initState();
    AvatarInventoryService.instance.ensureDefaultsForCurrentUser();
  }

  bool _isBusy(String itemId) => _busyItemId == itemId;

  void _showMessage(String message, {bool isError = false}) {
    final theme = Theme.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? theme.colorScheme.error : null,
      ),
    );
  }

  Future<void> _handlePurchaseResult(ShopPurchaseResult result) async {
    if (!mounted) return;
    switch (result.status) {
      case ShopPurchaseStatus.success:
        _showMessage(result.message ?? 'Purchase completed.');
        return;
      case ShopPurchaseStatus.offline:
      case ShopPurchaseStatus.alreadyOwned:
      case ShopPurchaseStatus.insufficientGold:
      case ShopPurchaseStatus.requiresBaseAvatar:
      case ShopPurchaseStatus.itemNotFound:
      case ShopPurchaseStatus.error:
        _showMessage(
          result.message ?? 'Could not complete purchase.',
          isError: true,
        );
    }
  }

  Future<void> _buyAvatar(AvatarShopAvatarItem item) async {
    if (_busyItemId != null) return;
    setState(() {
      _busyItemId = item.id;
    });
    try {
      final result = await AvatarInventoryService.instance.buyAvatar(item.id);
      await _handlePurchaseResult(result);
    } finally {
      if (mounted) {
        setState(() {
          _busyItemId = null;
        });
      }
    }
  }

  Future<void> _buyStatePack(AvatarShopStatePackItem item) async {
    if (_busyItemId != null) return;
    setState(() {
      _busyItemId = item.id;
    });
    try {
      final result = await AvatarInventoryService.instance.buyStatePack(
        item.id,
      );
      await _handlePurchaseResult(result);
    } finally {
      if (mounted) {
        setState(() {
          _busyItemId = null;
        });
      }
    }
  }

  Widget _buildPopupStatePreviewCard(
    BuildContext context, {
    required String avatarId,
    required AvatarVisualState state,
    required String variant,
  }) {
    final previewPath = AvatarAssetCatalog.pathFor(
      avatarId: avatarId,
      state: state,
      variant: variant,
    );
    final stateLabel = switch (state) {
      AvatarVisualState.idle => 'Idle',
      AvatarVisualState.focused => 'Focused',
      AvatarVisualState.celebrating => 'Celebrating',
    };
    final theme = Theme.of(context);

    return Container(
      width: 220,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$stateLabel Preview',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: 154,
            height: 154,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.colorScheme.surface,
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Image.asset(previewPath, fit: BoxFit.contain),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openAvatarDialog({
    required AvatarShopAvatarItem item,
    required AvatarInventory inventory,
    required double currentGold,
    required bool isOffline,
  }) async {
    final owned = inventory.ownsAvatar(item.id);
    final canAfford = currentGold + 1e-9 >= item.price;
    final canBuy = !isOffline && !owned && canAfford && !_isBusy(item.id);

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(item.name, textAlign: TextAlign.center),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildPopupStatePreviewCard(
                  context,
                  avatarId: item.id,
                  state: AvatarVisualState.idle,
                  variant: AvatarAssetCatalog.defaultVariant,
                ),
                const SizedBox(height: 10),
                _buildPopupStatePreviewCard(
                  context,
                  avatarId: item.id,
                  state: AvatarVisualState.focused,
                  variant: AvatarAssetCatalog.defaultVariant,
                ),
                const SizedBox(height: 10),
                _buildPopupStatePreviewCard(
                  context,
                  avatarId: item.id,
                  state: AvatarVisualState.celebrating,
                  variant: AvatarAssetCatalog.defaultVariant,
                ),
                if (isOffline) ...[
                  const SizedBox(height: 10),
                  const OfflineNotice(
                    title: 'Purchase unavailable',
                    message: 'Avatar purchases require an internet connection.',
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: canBuy
                  ? () async {
                      Navigator.of(context).pop();
                      await _buyAvatar(item);
                    }
                  : null,
              child: owned
                  ? const Text('Owned')
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Buy'),
                        Text(
                          '${formatGoldShort(item.price)} gold',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openPackDialog({
    required AvatarShopStatePackItem item,
    required AvatarInventory inventory,
    required double currentGold,
    required bool isOffline,
  }) async {
    final ownsPack = inventory.ownsPack(item.id);
    final ownsBaseAvatar = inventory.ownsAvatar(item.avatarId);
    final canAfford = currentGold + 1e-9 >= item.price;
    final canBuy =
        !isOffline &&
        !ownsPack &&
        ownsBaseAvatar &&
        canAfford &&
        !_isBusy(item.id);

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(item.name, textAlign: TextAlign.center),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildPopupStatePreviewCard(
                  context,
                  avatarId: item.avatarId,
                  state: item.state,
                  variant: item.variant,
                ),
                if (isOffline) ...[
                  const SizedBox(height: 10),
                  const OfflineNotice(
                    title: 'Purchase unavailable',
                    message:
                        'Avatar state pack purchases require an internet connection.',
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: canBuy
                  ? () async {
                      Navigator.of(context).pop();
                      await _buyStatePack(item);
                    }
                  : null,
              child: ownsPack
                  ? const Text('Owned')
                  : !ownsBaseAvatar
                  ? Text('Need ${AvatarShopCatalog.avatarName(item.avatarId)}')
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Buy'),
                        Text(
                          '${formatGoldShort(item.price)} gold',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSectionHeader(
    BuildContext context,
    String title,
    String subtitle,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildAvatarGrid({
    required AvatarInventory inventory,
    required double currentGold,
    required bool isOffline,
  }) {
    return GridView.builder(
      itemCount: AvatarShopCatalog.avatars.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.92,
      ),
      itemBuilder: (context, index) {
        final item = AvatarShopCatalog.avatars[index];
        final owned = inventory.ownsAvatar(item.id);
        final footer = owned
            ? 'Owned'
            : isOffline
            ? 'Online only'
            : '${formatGoldShort(item.price)} gold';
        return AvatarSquareTile(
          title: item.name,
          avatarId: item.id,
          state: AvatarVisualState.idle,
          variant: AvatarAssetCatalog.defaultVariant,
          selected: owned,
          footerText: footer,
          onTap: () => _openAvatarDialog(
            item: item,
            inventory: inventory,
            currentGold: currentGold,
            isOffline: isOffline,
          ),
          enabled: !_isBusy(item.id),
        );
      },
    );
  }

  Widget _buildPackGrid({
    required List<AvatarShopStatePackItem> items,
    required AvatarInventory inventory,
    required double currentGold,
    required bool isOffline,
  }) {
    return GridView.builder(
      itemCount: items.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.92,
      ),
      itemBuilder: (context, index) {
        final item = items[index];
        final owned = inventory.ownsPack(item.id);
        final hasBase = inventory.ownsAvatar(item.avatarId);
        final footer = owned
            ? 'Owned'
            : isOffline
            ? 'Online only'
            : !hasBase
            ? 'Need ${AvatarShopCatalog.avatarName(item.avatarId)}'
            : '${formatGoldShort(item.price)} gold';

        return AvatarSquareTile(
          title: item.name,
          avatarId: item.avatarId,
          state: item.state,
          variant: item.variant,
          selected: owned,
          footerText: footer,
          onTap: () => _openPackDialog(
            item: item,
            inventory: inventory,
            currentGold: currentGold,
            isOffline: isOffline,
          ),
          enabled: !_isBusy(item.id),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppScaffold(
      title: 'Shop',
      currentRoute: AppRoutes.shop,
      body: SafeArea(
        child: StreamBuilder<AvatarInventory>(
          stream: AvatarInventoryService.instance.watchInventory(),
          builder: (context, inventorySnapshot) {
            final inventory =
                inventorySnapshot.data ?? AvatarInventory.defaults;
            return ListenableBuilder(
              listenable: Listenable.merge([
                AppGoldStore.instance,
                AppConnectivityStore.instance,
              ]),
              builder: (context, _) {
                final currentGold = AppGoldStore.instance.preciseGold;
                final isOffline = AppConnectivityStore.instance.isOffline;
                final idlePacks = AvatarShopCatalog.statePacks
                    .where((item) => item.state == AvatarVisualState.idle)
                    .toList(growable: false);
                final focusedPacks = AvatarShopCatalog.statePacks
                    .where((item) => item.state == AvatarVisualState.focused)
                    .toList(growable: false);
                final celebratingPacks = AvatarShopCatalog.statePacks
                    .where(
                      (item) => item.state == AvatarVisualState.celebrating,
                    )
                    .toList(growable: false);

                return NotificationListener<OverscrollIndicatorNotification>(
                  onNotification: (notification) {
                    notification.disallowIndicator();
                    return true;
                  },
                  child: ListView(
                    physics: const ClampingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      if (isOffline) ...[
                        const OfflineNotice(
                          title: 'Shop is read-only',
                          message:
                              'Cached avatars and gold are visible, but purchases need an internet connection.',
                        ),
                        const SizedBox(height: 12),
                      ],
                      _buildSectionHeader(
                        context,
                        'Avatars',
                        'Base avatar collections',
                      ),
                      const SizedBox(height: 8),
                      _buildAvatarGrid(
                        inventory: inventory,
                        currentGold: currentGold,
                        isOffline: isOffline,
                      ),
                      const SizedBox(height: 14),
                      _buildSectionHeader(
                        context,
                        'Avatar State Packs',
                        'Extra states for owned avatars',
                      ),
                      const SizedBox(height: 10),
                      if (idlePacks.isNotEmpty) ...[
                        Text(
                          'Idle Packs',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildPackGrid(
                          items: idlePacks,
                          inventory: inventory,
                          currentGold: currentGold,
                          isOffline: isOffline,
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (focusedPacks.isNotEmpty) ...[
                        Text(
                          'Focused Packs',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildPackGrid(
                          items: focusedPacks,
                          inventory: inventory,
                          currentGold: currentGold,
                          isOffline: isOffline,
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (celebratingPacks.isNotEmpty) ...[
                        Text(
                          'Celebrating Packs',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildPackGrid(
                          items: celebratingPacks,
                          inventory: inventory,
                          currentGold: currentGold,
                          isOffline: isOffline,
                        ),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
