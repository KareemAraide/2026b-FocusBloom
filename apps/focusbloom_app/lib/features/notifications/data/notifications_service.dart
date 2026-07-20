import 'dart:async';
import 'dart:developer';

import '../../friends/data/friends_service.dart';
import '../../friends/models/friend_models.dart';
import '../../shared_sessions/data/shared_session_invite_service.dart';
import '../../shared_sessions/data/shared_session_timer_service.dart';
import '../../shared_sessions/models/shared_session_invite.dart';
import '../../shared_sessions/models/shared_session_timer.dart';
import '../models/app_notification.dart';

class NotificationsService {
  NotificationsService._();

  static final NotificationsService instance = NotificationsService._();

  Stream<List<AppNotification>> watchPendingNotifications() {
    return Stream<List<AppNotification>>.multi((listener) {
      var friendRequests = const <FriendRequestItem>[];
      var sharedSessionInvites = const <SharedSessionInvite>[];
      var openSharedSessions = const <SharedSessionTimerSnapshot>[];
      var hasFriendValue = false;
      var hasSharedSessionValue = false;
      var hasOpenSharedSessionValue = false;
      var isClosed = false;

      void emitIfReady() {
        if (isClosed ||
            !hasFriendValue ||
            !hasSharedSessionValue ||
            !hasOpenSharedSessionValue) {
          return;
        }
        final notifications = <AppNotification>[
          ...friendRequests
              .where(
                (request) =>
                    request.direction == FriendRequestDirection.incoming,
              )
              .map((request) => FriendRequestNotification(request: request)),
          ...sharedSessionInvites
              .where(
                (invite) =>
                    invite.direction == SharedSessionInviteDirection.incoming &&
                    invite.status == SharedSessionInviteStatus.pending,
              )
              .map(
                (invite) => SharedSessionInvitationNotification(invite: invite),
              ),
          ...openSharedSessions.map(
            (session) => OpenSharedSessionNotification(session: session),
          ),
        ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        listener.add(notifications);
      }

      final friendSubscription = FriendsService.instance
          .watchPendingRequests()
          .listen(
            (requests) {
              friendRequests = requests;
              hasFriendValue = true;
              emitIfReady();
            },
            onError: (Object error, StackTrace stackTrace) {
              log(
                'Friend request notification stream failed.',
                error: error,
                stackTrace: stackTrace,
              );
              friendRequests = const <FriendRequestItem>[];
              hasFriendValue = true;
              emitIfReady();
            },
          );
      final sharedSessionSubscription = SharedSessionInviteService.instance
          .watchInvites()
          .listen(
            (invites) {
              sharedSessionInvites = invites;
              hasSharedSessionValue = true;
              emitIfReady();
            },
            onError: (Object error, StackTrace stackTrace) {
              log(
                'Shared session notification stream failed.',
                error: error,
                stackTrace: stackTrace,
              );
              sharedSessionInvites = const <SharedSessionInvite>[];
              hasSharedSessionValue = true;
              emitIfReady();
            },
          );
      final openSharedSessionSubscription = SharedSessionTimerService.instance
          .watchOpenLobbyNotifications()
          .listen(
            (sessions) {
              openSharedSessions = sessions;
              hasOpenSharedSessionValue = true;
              emitIfReady();
            },
            onError: (Object error, StackTrace stackTrace) {
              log(
                'Open shared session notification stream failed.',
                error: error,
                stackTrace: stackTrace,
              );
              openSharedSessions = const <SharedSessionTimerSnapshot>[];
              hasOpenSharedSessionValue = true;
              emitIfReady();
            },
          );

      listener.onCancel = () async {
        isClosed = true;
        await friendSubscription.cancel();
        await sharedSessionSubscription.cancel();
        await openSharedSessionSubscription.cancel();
      };
    });
  }

  Stream<int> watchPendingNotificationCount() {
    return watchPendingNotifications().map((notifications) {
      return notifications.length;
    }).distinct();
  }
}
