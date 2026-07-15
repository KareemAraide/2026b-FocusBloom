import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/features/shared_sessions/models/shared_session_invite.dart';

void main() {
  group('SharedSessionInviteStatusX', () {
    test('encodes statuses for Firestore', () {
      expect(SharedSessionInviteStatus.pending.firestoreValue, 'pending');
      expect(SharedSessionInviteStatus.accepted.firestoreValue, 'accepted');
      expect(SharedSessionInviteStatus.rejected.firestoreValue, 'rejected');
      expect(SharedSessionInviteStatus.canceled.firestoreValue, 'canceled');
    });

    test('decodes statuses from Firestore', () {
      expect(
        SharedSessionInviteStatusX.fromFirestore('accepted'),
        SharedSessionInviteStatus.accepted,
      );
      expect(
        SharedSessionInviteStatusX.fromFirestore('rejected'),
        SharedSessionInviteStatus.rejected,
      );
      expect(
        SharedSessionInviteStatusX.fromFirestore('canceled'),
        SharedSessionInviteStatus.canceled,
      );
      expect(
        SharedSessionInviteStatusX.fromFirestore(null),
        SharedSessionInviteStatus.pending,
      );
    });
  });
}
