import 'package:flutter/material.dart';

import '../../../shared/data/history_service.dart';
import '../../../shared/data/user_gold_service.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/state/app_gold_store.dart';

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  static const List<_ShopItem> _items = <_ShopItem>[
    _ShopItem(
      id: 'shop_flower_hat',
      name: 'Flower Hat',
      description: 'A cheerful floral hat for your avatar.',
      price: 12,
      icon: Icons.local_florist_outlined,
    ),
    _ShopItem(
      id: 'shop_star_glasses',
      name: 'Star Glasses',
      description: 'Shiny glasses to celebrate focused sessions.',
      price: 18,
      icon: Icons.star_border_rounded,
    ),
    _ShopItem(
      id: 'shop_pastel_scarf',
      name: 'Pastel Scarf',
      description: 'A soft scarf with calm colors.',
      price: 9,
      icon: Icons.waves_outlined,
    ),
  ];

  bool _isPurchasing = false;

  void _showMessage(String message, {bool isError = false}) {
    final theme = Theme.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? theme.colorScheme.error : null,
      ),
    );
  }

  Future<void> _buy(_ShopItem item) async {
    if (_isPurchasing) return;
    setState(() {
      _isPurchasing = true;
    });

    try {
      final success = await UserGoldService.instance.spendGold(item.price);
      if (!success) {
        if (!mounted) return;
        _showMessage('Not enough gold for ${item.name}.', isError: true);
        return;
      }

      await HistoryService.instance.logShopPurchase(
        itemName: item.name,
        amountSpent: item.price,
        extra: <String, dynamic>{'itemId': item.id},
      );
      await HistoryService.instance.logGoldTransaction(
        earned: false,
        amount: item.price,
        source: 'shop',
        itemName: item.name,
        extra: <String, dynamic>{'itemId': item.id},
      );

      if (!mounted) return;
      _showMessage('Purchased ${item.name} for ${item.price} gold.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not complete purchase.', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isPurchasing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppScaffold(
      title: 'Shop',
      currentRoute: AppRoutes.shop,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: AppGoldStore.instance,
          builder: (context, _) {
            final currentGold = AppGoldStore.instance.preciseGold;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Text(
                  'Avatar Store',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Buy mock items to test Gold & Shop history events.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                for (final item in _items)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Icon(item.icon),
                      ),
                      title: Text(item.name),
                      subtitle: Text(item.description),
                      trailing: FilledButton(
                        onPressed: _isPurchasing || currentGold < item.price
                            ? null
                            : () => _buy(item),
                        child: Text('${item.price.toStringAsFixed(0)} gold'),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ShopItem {
  const _ShopItem({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.icon,
  });

  final String id;
  final String name;
  final String description;
  final double price;
  final IconData icon;
}
