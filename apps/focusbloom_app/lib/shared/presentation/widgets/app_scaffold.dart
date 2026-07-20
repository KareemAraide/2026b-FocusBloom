import 'package:flutter/material.dart';

import '../../../features/notifications/presentation/notification_bell_button.dart';
import '../../navigation/app_routes.dart';
import '../../state/app_connectivity_store.dart';
import '../../state/app_gold_store.dart';
import '../../state/app_life_store.dart';

class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.currentRoute,
    required this.body,
    this.goldAmount,
    this.popToRootOnBack = true,
    this.lockNavigation = false,
    this.lockNavigationMessage =
        'Stop the active timer before leaving this page.',
    this.onBlockedBack,
    this.appBarActions = const <Widget>[],
    this.showNotificationsAction,
    this.floatingActionButton,
    this.floatingActionButtonLocation,
  });

  final String title;
  final String currentRoute;
  final Widget body;
  final int? goldAmount;
  final bool popToRootOnBack;
  final bool lockNavigation;
  final String lockNavigationMessage;
  final VoidCallback? onBlockedBack;
  final List<Widget> appBarActions;
  final bool? showNotificationsAction;
  final Widget? floatingActionButton;
  final FloatingActionButtonLocation? floatingActionButtonLocation;

  bool _showsNotificationsByDefault(String route) {
    return switch (route) {
      AppRoutes.home ||
      AppRoutes.calendar ||
      AppRoutes.timer ||
      AppRoutes.friends ||
      AppRoutes.shop ||
      AppRoutes.profile => true,
      _ => false,
    };
  }

  String _formatGroupedInt(int amount) {
    final isNegative = amount < 0;
    final digits = amount.abs().toString();
    final grouped = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return isNegative ? '-$grouped' : grouped;
  }

  String _formatCompactBalance(int amount) {
    final isNegative = amount < 0;
    final absolute = amount.abs();
    String formatted;
    if (absolute >= 1000000000) {
      formatted = '${absolute ~/ 1000000000}B';
    } else if (absolute >= 1000000) {
      formatted = '${absolute ~/ 1000000}M';
    } else if (absolute >= 10000) {
      final tenths = absolute ~/ 100;
      formatted = '${tenths ~/ 10}.${tenths % 10}K';
    } else {
      formatted = _formatGroupedInt(absolute);
    }
    return isNegative ? '-$formatted' : formatted;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isHome = currentRoute == AppRoutes.home;
    final showEconomyChip =
        currentRoute == AppRoutes.home || currentRoute == AppRoutes.shop;
    final showNotificationBell =
        showNotificationsAction ?? _showsNotificationsByDefault(currentRoute);

    Widget economyChip({required int life, required int gold}) {
      final colorScheme = theme.colorScheme;
      final maxWidth = screenWidth < 360 ? 104.0 : 128.0;
      return Tooltip(
        message:
            'Life: ${_formatGroupedInt(life)}\n'
            'Gold: ${_formatGroupedInt(gold)}',
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.favorite_rounded,
                    size: 15,
                    color: colorScheme.error,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    _formatCompactBalance(life),
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: SizedBox(
                      height: 16,
                      child: VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.monetization_on_outlined,
                    size: 15,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    _formatCompactBalance(gold),
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget offlineChip() {
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Tooltip(
          message: 'Offline. Online-only features are unavailable.',
          child: Chip(
            avatar: const Icon(Icons.cloud_off_outlined, size: 18),
            label: const Text('Offline'),
            backgroundColor: theme.colorScheme.errorContainer,
            labelStyle: TextStyle(color: theme.colorScheme.onErrorContainer),
            side: BorderSide(color: theme.colorScheme.error),
          ),
        ),
      );
    }

    return PopScope(
      canPop: isHome || !lockNavigation,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || isHome) return;
        final blockedBackHandler = onBlockedBack;
        if (blockedBackHandler != null) {
          blockedBackHandler();
          return;
        }
        if (lockNavigation) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(lockNavigationMessage)));
          return;
        }
        if (popToRootOnBack) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        } else {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            AnimatedBuilder(
              animation: AppConnectivityStore.instance,
              builder: (context, child) {
                if (AppConnectivityStore.instance.isOnline) {
                  return const SizedBox.shrink();
                }
                return offlineChip();
              },
            ),
            if (showEconomyChip)
              AnimatedBuilder(
                animation: Listenable.merge([
                  AppGoldStore.instance,
                  AppLifeStore.instance,
                ]),
                builder: (context, child) {
                  return economyChip(
                    life: AppLifeStore.instance.displayLife,
                    gold: goldAmount ?? AppGoldStore.instance.displayGold,
                  );
                },
              ),
            if (showEconomyChip && appBarActions.isNotEmpty)
              const SizedBox(width: 4),
            ...appBarActions,
            if (showNotificationBell)
              NotificationBellButton(enabled: !lockNavigation),
            const SizedBox(width: 8),
          ],
        ),
        body: body,
        floatingActionButton: floatingActionButton,
        floatingActionButtonLocation: floatingActionButtonLocation,
      ),
    );
  }
}
