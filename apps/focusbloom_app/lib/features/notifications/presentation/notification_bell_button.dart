import 'package:flutter/material.dart';

import '../../../shared/navigation/app_routes.dart';
import '../data/notifications_service.dart';

class NotificationBellButton extends StatefulWidget {
  const NotificationBellButton({super.key, this.enabled = true});

  final bool enabled;

  @override
  State<NotificationBellButton> createState() => _NotificationBellButtonState();
}

class _NotificationBellButtonState extends State<NotificationBellButton> {
  late final Stream<int> _notificationCountStream;

  @override
  void initState() {
    super.initState();
    _notificationCountStream = NotificationsService.instance
        .watchPendingNotificationCount();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: _notificationCountStream,
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        final label = count > 99 ? '99+' : count.toString();
        return SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Tooltip(
              message: widget.enabled
                  ? 'Notifications'
                  : 'Notifications are unavailable during an active timer.',
              child: Badge(
                isLabelVisible: count > 0,
                alignment: Alignment.topRight,
                offset: const Offset(-4, 5),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                smallSize: 7,
                largeSize: 15,
                textStyle: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
                label: Text(label),
                child: IconButton(
                  tooltip: 'Notifications',
                  style: IconButton.styleFrom(
                    fixedSize: const Size.square(40),
                    minimumSize: const Size.square(40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: widget.enabled
                      ? () => Navigator.of(
                          context,
                          rootNavigator: true,
                        ).pushNamed(AppRoutes.notifications)
                      : null,
                  icon: const Icon(Icons.notifications_none_rounded, size: 23),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
