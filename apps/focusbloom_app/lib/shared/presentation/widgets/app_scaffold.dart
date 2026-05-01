import 'package:flutter/material.dart';

import '../../navigation/app_routes.dart';
import 'app_drawer.dart';

class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.currentRoute,
    required this.body,
    this.goldAmount = 0,
  });

  final String title;
  final String currentRoute;
  final Widget body;
  final int goldAmount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isHome = currentRoute == AppRoutes.home;

    return PopScope(
      canPop: isHome,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || isHome) return;
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.home,
          (route) => false,
        );
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: Text(title),
          actions: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Chip(
                avatar: const Icon(Icons.monetization_on_outlined, size: 18),
                label: Text('$goldAmount'),
                backgroundColor: theme.colorScheme.surfaceContainer,
              ),
            ),
          ],
        ),
        drawer: AppDrawer(currentRoute: currentRoute),
        body: body,
      ),
    );
  }
}
