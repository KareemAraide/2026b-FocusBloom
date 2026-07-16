import 'package:flutter/material.dart';

import '../../../features/friends/data/friends_service.dart';
import '../../../features/shared_sessions/data/shared_session_invite_service.dart';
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

  static const List<_PrimaryNavigationItem> _primaryNavigationItems = [
    _PrimaryNavigationItem(
      route: AppRoutes.home,
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      label: 'Home',
    ),
    _PrimaryNavigationItem(
      route: AppRoutes.calendar,
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month_rounded,
      label: 'Calendar',
    ),
    _PrimaryNavigationItem(
      route: AppRoutes.friends,
      icon: Icons.people_outlined,
      selectedIcon: Icons.people_rounded,
      label: 'Friends',
    ),
    _PrimaryNavigationItem(
      route: AppRoutes.shop,
      icon: Icons.shopping_bag_outlined,
      selectedIcon: Icons.shopping_bag_rounded,
      label: 'Shop',
    ),
    _PrimaryNavigationItem(
      route: AppRoutes.profile,
      icon: Icons.person_outline,
      selectedIcon: Icons.person,
      label: 'Profile',
    ),
  ];

  String _formatGold(int amount) {
    final isNegative = amount < 0;
    final digits = amount.abs().toString();
    final grouped = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return isNegative ? '-$grouped' : grouped;
  }

  int _selectedPrimaryNavigationIndex() {
    return _primaryNavigationItems.indexWhere(
      (item) => item.route == currentRoute,
    );
  }

  void _openPrimaryRoute(BuildContext context, String route) {
    if (route == currentRoute) return;
    final navigator = Navigator.of(context);
    if (route == AppRoutes.home) {
      navigator.pushNamedAndRemoveUntil(
        AppRoutes.home,
        (_) => false,
        arguments: AppRouteTransition.none,
      );
      return;
    }
    if (currentRoute == AppRoutes.home) {
      navigator.pushNamed(route, arguments: AppRouteTransition.none);
      return;
    }
    navigator.pushReplacementNamed(route, arguments: AppRouteTransition.none);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isHome = currentRoute == AppRoutes.home;
    final selectedNavigationIndex = _selectedPrimaryNavigationIndex();
    final showPrimaryNavigation =
        !lockNavigation && selectedNavigationIndex >= 0;
    final showEconomyChip =
        currentRoute == AppRoutes.home || currentRoute == AppRoutes.shop;

    Widget economyChip({required int life, required int gold}) {
      final colorScheme = theme.colorScheme;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Tooltip(
          message: 'Life and gold',
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.48,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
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
                      size: 16,
                      color: colorScheme.error,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      life.toString(),
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      child: SizedBox(
                        height: 18,
                        child: VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.monetization_on_outlined,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _formatGold(gold),
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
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
          title: Text(title),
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
            ...appBarActions,
          ],
        ),
        body: body,
        bottomNavigationBar: showPrimaryNavigation
            ? NavigationBar(
                selectedIndex: selectedNavigationIndex,
                onDestinationSelected: (index) {
                  _openPrimaryRoute(
                    context,
                    _primaryNavigationItems[index].route,
                  );
                },
                destinations: [
                  for (final item in _primaryNavigationItems)
                    NavigationDestination(
                      icon: item.route == AppRoutes.friends
                          ? _FriendsPendingIndicator(child: Icon(item.icon))
                          : Icon(item.icon),
                      selectedIcon: item.route == AppRoutes.friends
                          ? _FriendsPendingIndicator(
                              child: Icon(item.selectedIcon),
                            )
                          : Icon(item.selectedIcon),
                      label: item.label,
                    ),
                ],
              )
            : null,
      ),
    );
  }
}

class _PrimaryNavigationItem {
  const _PrimaryNavigationItem({
    required this.route,
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final String route;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class _FriendsPendingIndicator extends StatelessWidget {
  const _FriendsPendingIndicator({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: FriendsService.instance.watchIncomingFriendRequestCount(),
      builder: (context, friendSnapshot) {
        return StreamBuilder<int>(
          stream: SharedSessionInviteService.instance
              .watchIncomingPendingInviteCount(),
          builder: (context, sessionSnapshot) {
            final hasPending =
                (friendSnapshot.data ?? 0) > 0 ||
                (sessionSnapshot.data ?? 0) > 0;
            if (!hasPending) return child;
            return Badge(smallSize: 9, child: child);
          },
        );
      },
    );
  }
}
