import '../../friends/models/friend_models.dart';
import '../../shared_sessions/models/shared_session_invite.dart';

enum AppNotificationType { friendRequest, sharedSessionInvitation }

abstract class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.createdAt,
  });

  final String id;
  final AppNotificationType type;
  final DateTime createdAt;
}

class FriendRequestNotification extends AppNotification {
  FriendRequestNotification({required this.request})
    : super(
        id: 'friend-request-${request.id}',
        type: AppNotificationType.friendRequest,
        createdAt: request.createdAt,
      );

  final FriendRequestItem request;
}

class SharedSessionInvitationNotification extends AppNotification {
  SharedSessionInvitationNotification({required this.invite})
    : super(
        id: 'shared-session-invite-${invite.id}',
        type: AppNotificationType.sharedSessionInvitation,
        createdAt: invite.createdAt,
      );

  final SharedSessionInvite invite;
}
