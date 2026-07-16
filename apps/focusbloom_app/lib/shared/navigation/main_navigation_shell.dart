import 'package:flutter/material.dart';

import '../../features/calendar/presentation/calendar_screen.dart';
import '../../features/friends/data/friends_service.dart';
import '../../features/friends/presentation/friends_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/shared_sessions/data/shared_session_invite_service.dart';
import '../../features/shop/presentation/shop_screen.dart';
import 'app_routes.dart';

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _selectedIndex = 0;
  late final List<Widget?> _pages = List<Widget?>.filled(
    _destinations.length,
    null,
  )..[0] = _destinations[0].buildPage();

  static final List<_MainNavigationDestination> _destinations = [
    _MainNavigationDestination(
      route: AppRoutes.home,
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      buildPage: () => const HomeScreen(),
    ),
    _MainNavigationDestination(
      route: AppRoutes.calendar,
      label: 'Calendar',
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month_rounded,
      buildPage: () => const CalendarScreen(),
    ),
    _MainNavigationDestination(
      route: AppRoutes.friends,
      label: 'Friends',
      icon: Icons.people_outlined,
      selectedIcon: Icons.people_rounded,
      buildPage: () => const FriendsScreen(),
    ),
    _MainNavigationDestination(
      route: AppRoutes.shop,
      label: 'Shop',
      icon: Icons.shopping_bag_outlined,
      selectedIcon: Icons.shopping_bag_rounded,
      buildPage: () => const ShopScreen(),
    ),
    _MainNavigationDestination(
      route: AppRoutes.profile,
      label: 'Profile',
      icon: Icons.person_outline,
      selectedIcon: Icons.person,
      buildPage: () => const ProfileScreen(),
    ),
  ];

  void _selectDestination(int index) {
    if (index == _selectedIndex) return;
    setState(() {
      _pages[index] ??= _destinations[index].buildPage();
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _selectedIndex == 0) return;
        setState(() {
          _selectedIndex = 0;
        });
      },
      child: Scaffold(
        body: IndexedStack(
          index: _selectedIndex,
          children: [for (final page in _pages) page ?? const SizedBox()],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _selectDestination,
          destinations: [
            for (final destination in _destinations)
              NavigationDestination(
                icon: destination.route == AppRoutes.friends
                    ? _FriendsPendingIndicator(child: Icon(destination.icon))
                    : Icon(destination.icon),
                selectedIcon: destination.route == AppRoutes.friends
                    ? _FriendsPendingIndicator(
                        child: Icon(destination.selectedIcon),
                      )
                    : Icon(destination.selectedIcon),
                label: destination.label,
              ),
          ],
        ),
      ),
    );
  }
}

class _MainNavigationDestination {
  const _MainNavigationDestination({
    required this.route,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.buildPage,
  });

  final String route;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget Function() buildPage;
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
