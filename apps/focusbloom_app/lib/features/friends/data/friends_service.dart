import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/data/cached_realtime_stream.dart';
import '../../../shared/state/app_settings_store.dart';
import 'friend_profile_service.dart';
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

  String? _friendsStreamUid;
  CachedRealtimeStream<List<FriendListItem>>? _friendsStreamCache;
  String? _pendingRequestsStreamUid;
  CachedRealtimeStream<List<FriendRequestItem>>? _pendingRequestsStreamCache;

  String? get _email => FirebaseAuth.instance.currentUser?.email?.trim();

  String? get _displayName {
    final name = FirebaseAuth.instance.currentUser?.displayName?.trim();
    return name == null || name.isEmpty ? null : name;
  }

  String get _selectedSkinPackageId {
    return AvatarAssetCatalog.normalizedSkinPackageId(
      AppSettingsStore.instance.settings.selectedSkinPackageId,
    );
  }

  String _requestIdFor(String firstUid, String secondUid) {
    final ids = <String>[firstUid, secondUid]..sort();
    return '${ids.first}_between_${ids.last}';
  }

  Future<void> ensureCurrentUserProfile() async {
    final uid = _uid;
    final email = _email;
    if (uid == null || uid.isEmpty || email == null || email.isEmpty) return;
    final displayName = _displayName;
    final userSnapshot = await _users.doc(uid).get();
    final userData = userSnapshot.data();
    final firstName = _readProfileText(userData?['firstName']);
    final lastName = _readProfileText(userData?['lastName']);
    final publicProfile = {
      'uid': uid,
      'email': email,
      'emailLower': normalizeFriendEmail(email),
      'firstName': ?firstName,
      'lastName': ?lastName,
      'displayName': ?displayName,
      'selectedSkinPackageId': _selectedSkinPackageId,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    await _users.doc(uid).set(publicProfile, SetOptions(merge: true));
    await _publicProfiles.doc(uid).set(publicProfile, SetOptions(merge: true));
    await FriendProfileService.instance.syncCurrentUserProfile();
  }

  Stream<List<FriendListItem>> watchFriends() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<List<FriendListItem>>.value(const <FriendListItem>[]);
    }
    if (_friendsStreamUid != uid) {
      _friendsStreamCache?.dispose();
      _friendsStreamUid = uid;
      _friendsStreamCache = CachedRealtimeStream<List<FriendListItem>>(
        () => _watchFriendsForUid(uid),
      );
    }
    return _friendsStreamCache!.stream;
  }

  Stream<List<FriendListItem>> _watchFriendsForUid(String uid) {
    late final StreamSubscription<QuerySnapshot<Map<String, dynamic>>>
    friendDocsSubscription;
    late final StreamSubscription<QuerySnapshot<Map<String, dynamic>>>
    acceptedRequestsSubscription;
    final controller = StreamController<List<FriendListItem>>();
    var friendDocs = const <FriendListItem>[];
    var acceptedRequestFriends = const <FriendListItem>[];

    void emitFriends() {
      final friendsByUid = <String, FriendListItem>{};
      for (final friend in acceptedRequestFriends) {
        friendsByUid[friend.uid] = friend;
      }
      for (final friend in friendDocs) {
        friendsByUid[friend.uid] = friend;
      }
      final friends = friendsByUid.values.toList(growable: false)
        ..sort((a, b) => a.email.compareTo(b.email));
      if (!controller.isClosed) controller.add(friends);
    }

    controller.onListen = () {
      friendDocsSubscription = _users
          .doc(uid)
          .collection('friends')
          .snapshots()
          .listen((snapshot) {
            friendDocs = snapshot.docs
                .where((doc) => doc.data()['status'] == 'confirmed')
                .map(FriendListItem.fromDoc)
                .toList(growable: false);
            emitFriends();
          }, onError: controller.addError);
      acceptedRequestsSubscription = _requests
          .where('participantIds', arrayContains: uid)
          .snapshots()
          .listen(
            (snapshot) {
              acceptedRequestFriends = snapshot.docs
                  .where((doc) => doc.data()['status'] == 'accepted')
                  .map((doc) => _friendFromAcceptedRequest(doc, uid))
                  .whereType<FriendListItem>()
                  .toList(growable: false);
              emitFriends();
            },
            onError: (_, _) {
              acceptedRequestFriends = const <FriendListItem>[];
              emitFriends();
            },
          );
    };

    controller.onCancel = () async {
      await friendDocsSubscription.cancel();
      await acceptedRequestsSubscription.cancel();
    };

    return controller.stream;
  }

  Stream<List<FriendRequestItem>> watchPendingRequests() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<List<FriendRequestItem>>.value(const <FriendRequestItem>[]);
    }
    if (_pendingRequestsStreamUid != uid) {
      _pendingRequestsStreamCache?.dispose();
      _pendingRequestsStreamUid = uid;
      _pendingRequestsStreamCache =
          CachedRealtimeStream<List<FriendRequestItem>>(
            () => _watchPendingRequestsForUid(uid),
          );
    }
    return _pendingRequestsStreamCache!.stream;
  }

  Stream<List<FriendRequestItem>> _watchPendingRequestsForUid(String uid) {
    return _users.doc(uid).collection('friends').snapshots().map((snapshot) {
      final requests = snapshot.docs
          .map((doc) => _pendingRequestFromFriendDoc(doc, currentUid: uid))
          .whereType<FriendRequestItem>()
          .toList(growable: false);
      return requests..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    });
  }

  FriendRequestItem? _pendingRequestFromFriendDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    required String currentUid,
  }) {
    final data = doc.data();
    final status = data['status'];
    final direction = switch (status) {
      'incoming' => FriendRequestDirection.incoming,
      'requested' => FriendRequestDirection.outgoing,
      _ => null,
    };
    if (direction == null) return null;
    final otherUid = ((data['uid'] as String?)?.trim().isNotEmpty == true)
        ? (data['uid'] as String).trim()
        : doc.id;
    final email = (data['email'] as String?)?.trim();
    final displayName = (data['displayName'] as String?)?.trim();
    final updatedAt = data['updatedAt'];
    return FriendRequestItem(
      id: _requestIdFor(currentUid, otherUid),
      direction: direction,
      otherUid: otherUid,
      otherEmail: email == null || email.isEmpty ? 'FocusBloom user' : email,
      otherDisplayName: displayName == null || displayName.isEmpty
          ? null
          : displayName,
      createdAt: updatedAt is Timestamp ? updatedAt.toDate() : DateTime.now(),
    );
  }

  Stream<int> watchIncomingFriendRequestCount() {
    return watchPendingRequests().map((requests) {
      return requests
          .where(
            (request) => request.direction == FriendRequestDirection.incoming,
          )
          .length;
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
    final currentDisplayName = _displayName;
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
        'senderDisplayName': ?currentDisplayName,
        'senderSkinPackageId': _selectedSkinPackageId,
        'receiverUid': target.uid,
        'receiverEmail': targetEmail,
        if (target.displayName?.trim().isNotEmpty == true)
          'receiverDisplayName': target.displayName!.trim(),
        if (target.skinPackageId?.trim().isNotEmpty == true)
          'receiverSkinPackageId': target.skinPackageId!.trim(),
        'participantIds': <String>[currentUid, target.uid],
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(currentFriendRef, {
        'uid': target.uid,
        'email': targetEmail,
        'emailLower': normalizeFriendEmail(targetEmail),
        if (target.displayName?.trim().isNotEmpty == true)
          'displayName': target.displayName!.trim(),
        if (target.skinPackageId?.trim().isNotEmpty == true)
          'selectedSkinPackageId': target.skinPackageId!.trim(),
        'status': 'requested',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      transaction.set(targetFriendRef, {
        'uid': currentUid,
        'email': currentEmail,
        'emailLower': normalizeFriendEmail(currentEmail),
        'displayName': ?currentDisplayName,
        'selectedSkinPackageId': _selectedSkinPackageId,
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
      final senderDisplayName = (data['senderDisplayName'] as String?)?.trim();
      final senderSkinPackageId = (data['senderSkinPackageId'] as String?)
          ?.trim();
      final receiverEmail =
          (data['receiverEmail'] as String?)?.trim().isNotEmpty == true
          ? (data['receiverEmail'] as String).trim()
          : currentEmail;
      final receiverDisplayName =
          (data['receiverDisplayName'] as String?)?.trim().isNotEmpty == true
          ? (data['receiverDisplayName'] as String).trim()
          : _displayName;
      final receiverSkinPackageId = (data['receiverSkinPackageId'] as String?)
          ?.trim();
      final currentSkinPackageId =
          receiverSkinPackageId == null || receiverSkinPackageId.isEmpty
          ? _selectedSkinPackageId
          : receiverSkinPackageId;
      transaction.set(
        _users.doc(currentUid).collection('friends').doc(senderUid),
        {
          'uid': senderUid,
          'email': senderEmail,
          'emailLower': normalizeFriendEmail(senderEmail),
          if (senderDisplayName != null && senderDisplayName.isNotEmpty)
            'displayName': senderDisplayName,
          if (senderSkinPackageId != null && senderSkinPackageId.isNotEmpty)
            'selectedSkinPackageId': senderSkinPackageId,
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
          if (receiverDisplayName != null && receiverDisplayName.isNotEmpty)
            'displayName': receiverDisplayName,
          if (currentSkinPackageId.isNotEmpty)
            'selectedSkinPackageId': currentSkinPackageId,
          'status': 'confirmed',
          'sinceAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      transaction.set(requestRef, {
        'status': 'accepted',
        'acceptedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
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

  String? _readProfileText(dynamic value) {
    final text = value is String ? value.trim() : '';
    return text.isEmpty ? null : text;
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
    final friendDocStatus = switch (friendDoc.data()?['status']) {
      'confirmed' => FriendRelationshipStatus.friend,
      'requested' => FriendRelationshipStatus.outgoingPending,
      'incoming' => FriendRelationshipStatus.incomingPending,
      _ => FriendRelationshipStatus.none,
    };
    if (friendDocStatus == FriendRelationshipStatus.friend) {
      return friendDocStatus;
    }
    final requestDoc = await _requests
        .doc(_requestIdFor(currentUid, otherUid))
        .get();
    if (requestDoc.data()?['status'] == 'accepted') {
      return FriendRelationshipStatus.friend;
    }
    return friendDocStatus;
  }

  FriendListItem? _friendFromAcceptedRequest(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    String currentUid,
  ) {
    final data = doc.data();
    final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
    final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
    final isSender = senderUid == currentUid;
    final otherUid = isSender ? receiverUid : senderUid;
    if (otherUid.isEmpty) return null;

    final otherEmail = isSender
        ? (data['receiverEmail'] as String?)?.trim()
        : (data['senderEmail'] as String?)?.trim();
    final otherDisplayName = isSender
        ? (data['receiverDisplayName'] as String?)?.trim()
        : (data['senderDisplayName'] as String?)?.trim();
    final otherSkinPackageId = isSender
        ? (data['receiverSkinPackageId'] as String?)?.trim()
        : (data['senderSkinPackageId'] as String?)?.trim();
    final acceptedAt = (data['acceptedAt'] as Timestamp?)?.toDate();
    final updatedAt = (data['updatedAt'] as Timestamp?)?.toDate();
    final createdAt = (data['createdAt'] as Timestamp?)?.toDate();

    return FriendListItem(
      uid: otherUid,
      email: otherEmail == null || otherEmail.isEmpty
          ? 'FocusBloom user'
          : otherEmail,
      displayName: otherDisplayName == null || otherDisplayName.isEmpty
          ? null
          : otherDisplayName,
      skinPackageId: otherSkinPackageId == null || otherSkinPackageId.isEmpty
          ? null
          : otherSkinPackageId,
      sinceAt: acceptedAt ?? updatedAt ?? createdAt ?? DateTime.now(),
    );
  }
}
