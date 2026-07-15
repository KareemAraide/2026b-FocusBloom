import 'package:flutter/material.dart';

import '../../../features/friends/data/friends_service.dart';
import '../../../features/shared_sessions/data/shared_session_invite_service.dart';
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
        route: AppRoutes.history,
        icon: Icons.history_outlined,
        label: 'History',
      ),
      const _DrawerItem(
        route: AppRoutes.settings,
        icon: Icons.settings_outlined,
        label: 'User Settings',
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
                leading: item.route == AppRoutes.friends
                    ? _FriendsPendingIndicator(child: leading)
                    : leading,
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
            return Stack(
              clipBehavior: Clip.none,
              children: [
                child,
                Positioned(
                  top: -1,
                  right: -1,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.error,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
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
