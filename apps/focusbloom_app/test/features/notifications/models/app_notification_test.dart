import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/features/friends/models/friend_models.dart';
import 'package:focusbloom/features/notifications/models/app_notification.dart';
import 'package:focusbloom/features/shared_sessions/models/shared_session_invite.dart';

void main() {
  group('AppNotification wrappers', () {
    test('wraps incoming friend requests with a stable typed id', () {
      final request = FriendRequestItem(
        id: 'request-1',
        direction: FriendRequestDirection.incoming,
        otherUid: 'friend-uid',
        otherEmail: 'friend@example.com',
        createdAt: DateTime(2026),
      );

      final notification = FriendRequestNotification(request: request);

      expect(notification.id, 'friend-request-request-1');
      expect(notification.type, AppNotificationType.friendRequest);
      expect(notification.createdAt, request.createdAt);
    });

    test('wraps shared session invites with a stable typed id', () {
      final invite = SharedSessionInvite(
        id: 'invite-1',
        direction: SharedSessionInviteDirection.incoming,
        status: SharedSessionInviteStatus.pending,
        senderUid: 'sender-uid',
        senderEmail: 'sender@example.com',
        receiverUid: 'receiver-uid',
        receiverEmail: 'receiver@example.com',
        taskId: 'task-1',
        taskTitle: 'Deep work',
        taskDescription: '',
        workTimeSeconds: 25 * 60,
        categoryId: 'focus',
        canInviteeEdit: false,
        scheduledStartAt: DateTime(2026),
        scheduledEndAt: DateTime(2026).add(const Duration(minutes: 25)),
        createdAt: DateTime(2026),
      );

      final notification = SharedSessionInvitationNotification(invite: invite);

      expect(notification.id, 'shared-session-invite-invite-1');
      expect(notification.type, AppNotificationType.sharedSessionInvitation);
      expect(notification.createdAt, invite.createdAt);
    });
  });
}
