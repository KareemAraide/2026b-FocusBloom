import 'package:flutter/material.dart';

import '../../navigation/app_routes.dart';
import '../../state/app_connectivity_store.dart';
import '../../state/app_gold_store.dart';
import 'app_drawer.dart';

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
    this.onSelectedDrawerRouteTap,
  });

  final String title;
  final String currentRoute;
  final Widget body;
  final int? goldAmount;
  final bool popToRootOnBack;
  final bool lockNavigation;
  final String lockNavigationMessage;
  final VoidCallback? onBlockedBack;
  final ValueChanged<String>? onSelectedDrawerRouteTap;

  String _formatGold(int amount) {
    final isNegative = amount < 0;
    final digits = amount.abs().toString();
    final grouped = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return isNegative ? '-$grouped' : grouped;
  }

  void _handleSelectedDrawerRouteTap(BuildContext context, String route) {
    final customHandler = onSelectedDrawerRouteTap;
    if (customHandler != null) {
      customHandler(route);
      return;
    }

    final isNestedSettingsPage =
        route == AppRoutes.settings &&
        currentRoute == AppRoutes.settings &&
        !popToRootOnBack;
    if (!isNestedSettingsPage) return;

    Navigator.of(context).popUntil((route) => route.isFirst);
    Navigator.of(context).pushNamed(AppRoutes.settings);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isHome = currentRoute == AppRoutes.home;

    Widget goldChip(int amount) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Chip(
          avatar: const Icon(Icons.monetization_on_outlined, size: 18),
          label: Text(_formatGold(amount)),
          backgroundColor: theme.colorScheme.surfaceContainer,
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
            if (goldAmount != null)
              goldChip(goldAmount!)
            else
              AnimatedBuilder(
                animation: AppGoldStore.instance,
                builder: (context, child) {
                  return goldChip(AppGoldStore.instance.displayGold);
                },
              ),
          ],
        ),
        drawer: lockNavigation
            ? null
            : AppDrawer(
                currentRoute: currentRoute,
                onSelectedRouteTap: (route) {
                  _handleSelectedDrawerRouteTap(context, route);
                },
              ),
        body: body,
      ),
    );
  }
}
