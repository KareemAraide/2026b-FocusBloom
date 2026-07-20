import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/navigation/app_routes.dart';

void main() {
  test('AppRoutes constants are defined correctly', () {
    expect(AppRoutes.home, '/home');
    expect(AppRoutes.calendar, '/calendar');
    expect(AppRoutes.timer, '/timer');
    expect(AppRoutes.shop, '/shop');
    expect(AppRoutes.history, '/history');
    expect(AppRoutes.profile, '/profile');
    expect(AppRoutes.settings, '/settings');
    expect(AppRoutes.signUp, '/sign-up');
    expect(AppRoutes.aiPlanner, '/ai-planner');
    expect(AppRoutes.friends, '/friends');
    expect(AppRoutes.friendDetail, '/friends/detail');
    expect(AppRoutes.notifications, '/notifications');
  });
}
