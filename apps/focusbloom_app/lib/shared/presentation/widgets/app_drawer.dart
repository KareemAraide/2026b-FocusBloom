import 'package:flutter/material.dart';

import '../../navigation/app_routes.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    required this.currentRoute,
    this.onSelectedRouteTap,
  });

  final String currentRoute;
  final ValueChanged<String>? onSelectedRouteTap;

  @override
  Widget build(BuildContext context) {
    final items = <_DrawerItem>[
      const _DrawerItem(
        route: AppRoutes.home,
        icon: Icons.home_outlined,
        label: 'Home',
      ),
      const _DrawerItem(
        route: AppRoutes.calendar,
        icon: Icons.calendar_month_outlined,
        label: 'Calendar',
      ),
      const _DrawerItem(
        route: AppRoutes.friends,
        icon: Icons.people_outlined,
        label: 'Friends',
      ),
      const _DrawerItem(
        route: AppRoutes.shop,
        icon: Icons.shopping_bag_outlined,
        label: 'Shop',
      ),
      const _DrawerItem(
        route: AppRoutes.profile,
        icon: Icons.person_outline,
        label: 'Profile',
      ),
    ];

    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const ListTile(
              title: Text(
                'Navigate',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ),
            ...items.map((item) {
              final isSelected = item.route == currentRoute;
              final leading = Icon(item.icon);
              return ListTile(
                leading: leading,
                title: Text(item.label),
                selected: isSelected,
                onTap: () {
                  Navigator.of(context).pop();
                  if (isSelected) {
                    onSelectedRouteTap?.call(item.route);
                    return;
                  }
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  if (item.route != AppRoutes.home) {
                    Navigator.of(context).pushNamed(item.route);
                  }
                },
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _DrawerItem {
  const _DrawerItem({
    required this.route,
    required this.icon,
    required this.label,
  });

  final String route;
  final IconData icon;
  final String label;
}
