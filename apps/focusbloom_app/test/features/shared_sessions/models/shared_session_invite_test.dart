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

  group('SharedSessionParticipantStatusX', () {
    test('formats participant statuses for Firestore and UI', () {
      expect(
        SharedSessionParticipantStatus.focusing.firestoreValue,
        'focusing',
      );
      expect(SharedSessionParticipantStatus.pending.label, 'Pending');
      expect(SharedSessionParticipantStatus.joined.label, 'Joined');
      expect(SharedSessionParticipantStatus.focusing.label, 'Focusing');
      expect(SharedSessionParticipantStatus.finished.label, 'Finished');
      expect(SharedSessionParticipantStatus.declined.label, 'Declined');
      expect(SharedSessionParticipantStatus.left.label, 'Left');
    });

    test('decodes legacy activity values', () {
      expect(
        SharedSessionParticipantStatusX.fromFirestore('started'),
        SharedSessionParticipantStatus.focusing,
      );
      expect(
        SharedSessionParticipantStatusX.fromFirestore(null),
        SharedSessionParticipantStatus.joined,
      );
      expect(
        SharedSessionParticipantStatusX.fromFirestore('waiting'),
        SharedSessionParticipantStatus.joined,
      );
    });
  });

  group('SharedSessionFocusCount', () {
    test('knows when there are shared participants', () {
      const count = SharedSessionFocusCount(
        focusingCount: 1,
        participantCount: 2,
        participants: [
          SharedSessionParticipant(
            uid: 'a',
            name: 'Ari',
            status: SharedSessionParticipantStatus.focusing,
          ),
          SharedSessionParticipant(uid: 'b', name: 'Bo'),
        ],
      );

      expect(count.hasSharedParticipants, true);
      expect(count.participants.length, 2);
    });

    test('empty count is hidden from shared UI', () {
      expect(SharedSessionFocusCount.empty.focusingCount, 0);
      expect(SharedSessionFocusCount.empty.participantCount, 0);
      expect(SharedSessionFocusCount.empty.hasSharedParticipants, false);
    });
  });
}
