import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/features/friends/models/friend_models.dart';

void main() {
  group('normalizeFriendEmail', () {
    test('trims and lowercases email addresses', () {
      expect(normalizeFriendEmail('  Ada@Example.COM '), 'ada@example.com');
    });
  });

  group('FriendRelationshipStatusX', () {
    test('labels friend request states for UI', () {
      expect(FriendRelationshipStatus.self.label, 'This is you');
      expect(FriendRelationshipStatus.none.label, 'Not friends yet');
      expect(FriendRelationshipStatus.friend.label, 'Friends');
      expect(FriendRelationshipStatus.outgoingPending.label, 'Request sent');
      expect(
        FriendRelationshipStatus.incomingPending.label,
        'Request received',
      );
    });
  });
}
