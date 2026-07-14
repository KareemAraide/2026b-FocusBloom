import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/friend_models.dart';

class FriendActionException implements Exception {
  const FriendActionException(this.message);

  final String message;

  @override
  String toString() => message;
}

class FriendsService {
  FriendsService._();

  static final FriendsService instance = FriendsService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  CollectionReference<Map<String, dynamic>> get _publicProfiles =>
      FirebaseFirestore.instance.collection('publicUserProfiles');

  CollectionReference<Map<String, dynamic>> get _requests =>
      FirebaseFirestore.instance.collection('friendRequests');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  String? get _email => FirebaseAuth.instance.currentUser?.email?.trim();

  String _requestIdFor(String firstUid, String secondUid) {
    final ids = <String>[firstUid, secondUid]..sort();
    return '${ids.first}_between_${ids.last}';
  }

  Future<void> ensureCurrentUserProfile() async {
    final uid = _uid;
    final email = _email;
    if (uid == null || uid.isEmpty || email == null || email.isEmpty) return;
    final publicProfile = {
      'uid': uid,
      'email': email,
      'emailLower': normalizeFriendEmail(email),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    await _users.doc(uid).set(publicProfile, SetOptions(merge: true));
    await _publicProfiles.doc(uid).set(publicProfile, SetOptions(merge: true));
  }

  Stream<List<FriendListItem>> watchFriends() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<List<FriendListItem>>.value(const <FriendListItem>[]);
    }
    return _users.doc(uid).collection('friends').snapshots().map((snapshot) {
      final friends = snapshot.docs
          .where((doc) => doc.data()['status'] == 'confirmed')
          .map(FriendListItem.fromDoc)
          .toList(growable: false);
      return friends..sort((a, b) => a.email.compareTo(b.email));
    });
  }

  Stream<List<FriendRequestItem>> watchPendingRequests() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<List<FriendRequestItem>>.value(const <FriendRequestItem>[]);
    }
    return _requests
        .where('participantIds', arrayContains: uid)
        .snapshots()
        .map((snapshot) {
          final requests = snapshot.docs
              .where((doc) => doc.data()['status'] == 'pending')
              .map(
                (doc) => FriendRequestItem.fromDoc(doc: doc, currentUid: uid),
              )
              .toList(growable: false);
          return requests..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        });
  }

  Future<FriendSearchResult?> searchUserByEmail(String email) async {
    final currentUid = _requireUid();
    await ensureCurrentUserProfile();
    final normalized = normalizeFriendEmail(email);
    if (normalized.isEmpty) {
      throw const FriendActionException('Enter an email to search.');
    }

    final publicSnapshot = await _publicProfiles
        .where('emailLower', isEqualTo: normalized)
        .limit(1)
        .get();
    FriendUserSummary? user;
    if (publicSnapshot.docs.isNotEmpty) {
      user = FriendUserSummary.fromUserDoc(publicSnapshot.docs.first);
    } else {
      var legacySnapshot = await _users
          .where('emailLower', isEqualTo: normalized)
          .limit(1)
          .get();
      if (legacySnapshot.docs.isEmpty) {
        legacySnapshot = await _users
            .where('email', isEqualTo: email.trim())
            .limit(1)
            .get();
      }
      if (legacySnapshot.docs.isEmpty) return null;
      user = FriendUserSummary.fromUserDoc(legacySnapshot.docs.first);
    }

    final status = await _relationshipStatus(
      currentUid: currentUid,
      otherUid: user.uid,
    );
    return FriendSearchResult(user: user, status: status);
  }

  Future<void> sendFriendRequest(FriendUserSummary target) async {
    final currentUid = _requireUid();
    final currentEmail = _requireEmail();
    if (target.uid == currentUid) {
      throw const FriendActionException(
        'You cannot send a request to yourself.',
      );
    }

    await ensureCurrentUserProfile();
    final requestId = _requestIdFor(currentUid, target.uid);
    final requestRef = _requests.doc(requestId);
    final currentFriendRef = _users
        .doc(currentUid)
        .collection('friends')
        .doc(target.uid);
    final targetFriendRef = _users
        .doc(target.uid)
        .collection('friends')
        .doc(currentUid);

    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final existingFriend = await transaction.get(currentFriendRef);
      final currentStatus = existingFriend.data()?['status'] as String?;
      if (currentStatus == 'confirmed') {
        throw const FriendActionException('You are already friends.');
      }
      if (currentStatus == 'requested') {
        throw const FriendActionException('Friend request already sent.');
      }
      if (currentStatus == 'incoming') {
        throw const FriendActionException(
          'This user already sent you a request.',
        );
      }

      final targetEmail = target.email.trim().isEmpty
          ? 'FocusBloom user'
          : target.email.trim();
      transaction.set(requestRef, {
        'senderUid': currentUid,
        'senderEmail': currentEmail,
        'receiverUid': target.uid,
        'receiverEmail': targetEmail,
        'participantIds': <String>[currentUid, target.uid],
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(currentFriendRef, {
        'uid': target.uid,
        'email': targetEmail,
        'emailLower': normalizeFriendEmail(targetEmail),
        'status': 'requested',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      transaction.set(targetFriendRef, {
        'uid': currentUid,
        'email': currentEmail,
        'emailLower': normalizeFriendEmail(currentEmail),
        'status': 'incoming',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  Future<void> acceptRequest(String requestId) async {
    final currentUid = _requireUid();
    final currentEmail = _requireEmail();
    final requestRef = _requests.doc(requestId);

    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(requestRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null || data['status'] != 'pending') {
        throw const FriendActionException('This request is no longer pending.');
      }
      final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
      if (receiverUid != currentUid) {
        throw const FriendActionException('Only the receiver can accept this.');
      }
      final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
      final senderEmail =
          (data['senderEmail'] as String?)?.trim() ?? 'FocusBloom user';
      final receiverEmail =
          (data['receiverEmail'] as String?)?.trim().isNotEmpty == true
          ? (data['receiverEmail'] as String).trim()
          : currentEmail;

      transaction.set(
        _users.doc(currentUid).collection('friends').doc(senderUid),
        {
          'uid': senderUid,
          'email': senderEmail,
          'emailLower': normalizeFriendEmail(senderEmail),
          'status': 'confirmed',
          'sinceAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      transaction.set(
        _users.doc(senderUid).collection('friends').doc(currentUid),
        {
          'uid': currentUid,
          'email': receiverEmail,
          'emailLower': normalizeFriendEmail(receiverEmail),
          'status': 'confirmed',
          'sinceAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      transaction.delete(requestRef);
    });
  }

  Future<void> rejectRequest(String requestId) async {
    final currentUid = _requireUid();
    final requestRef = _requests.doc(requestId);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(requestRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null || data['status'] != 'pending') {
        return;
      }
      if (data['receiverUid'] != currentUid) {
        throw const FriendActionException('Only the receiver can reject this.');
      }
      transaction.delete(requestRef);
      final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
      if (senderUid.isNotEmpty) {
        transaction.delete(
          _users.doc(currentUid).collection('friends').doc(senderUid),
        );
        transaction.delete(
          _users.doc(senderUid).collection('friends').doc(currentUid),
        );
      }
    });
  }

  Future<void> cancelRequest(String requestId) async {
    final currentUid = _requireUid();
    final requestRef = _requests.doc(requestId);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(requestRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null || data['status'] != 'pending') {
        return;
      }
      if (data['senderUid'] != currentUid) {
        throw const FriendActionException('Only the sender can cancel this.');
      }
      transaction.delete(requestRef);
      final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
      if (receiverUid.isNotEmpty) {
        transaction.delete(
          _users.doc(currentUid).collection('friends').doc(receiverUid),
        );
        transaction.delete(
          _users.doc(receiverUid).collection('friends').doc(currentUid),
        );
      }
    });
  }

  Future<void> removeFriend(String friendUid) async {
    final currentUid = _requireUid();
    if (friendUid.trim().isEmpty) return;
    final batch = FirebaseFirestore.instance.batch();
    batch.delete(_users.doc(currentUid).collection('friends').doc(friendUid));
    batch.delete(_users.doc(friendUid).collection('friends').doc(currentUid));
    await batch.commit();
  }

  String _requireUid() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw const FriendActionException('User is not authenticated.');
    }
    return uid;
  }

  String _requireEmail() {
    final email = _email;
    if (email == null || email.isEmpty) {
      throw const FriendActionException('Current account has no email.');
    }
    return email;
  }

  Future<FriendRelationshipStatus> _relationshipStatus({
    required String currentUid,
    required String otherUid,
  }) async {
    if (currentUid == otherUid) return FriendRelationshipStatus.self;
    final friendDoc = await _users
        .doc(currentUid)
        .collection('friends')
        .doc(otherUid)
        .get();
    return switch (friendDoc.data()?['status']) {
      'confirmed' => FriendRelationshipStatus.friend,
      'requested' => FriendRelationshipStatus.outgoingPending,
      'incoming' => FriendRelationshipStatus.incomingPending,
      _ => FriendRelationshipStatus.none,
    };
  }
}
