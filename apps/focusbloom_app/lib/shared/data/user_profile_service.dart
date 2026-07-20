import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../features/friends/data/friend_profile_service.dart';

class UserProfileName {
  const UserProfileName({
    required this.firstName,
    required this.lastName,
    required this.displayName,
  });

  final String firstName;
  final String lastName;
  final String displayName;
}

class UserProfileService {
  UserProfileService._();

  static final UserProfileService instance = UserProfileService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  CollectionReference<Map<String, dynamic>> get _publicProfiles =>
      FirebaseFirestore.instance.collection('publicUserProfiles');

  CollectionReference<Map<String, dynamic>> get _friendRequests =>
      FirebaseFirestore.instance.collection('friendRequests');

  CollectionReference<Map<String, dynamic>> get _sharedSessionInvites =>
      FirebaseFirestore.instance.collection('sharedSessionInvites');

  String normalizeNamePart(String value) {
    return value.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  UserProfileName buildName({
    required String firstName,
    required String lastName,
  }) {
    final normalizedFirstName = normalizeNamePart(firstName);
    final normalizedLastName = normalizeNamePart(lastName);
    final displayName = [
      normalizedFirstName,
      normalizedLastName,
    ].where((part) => part.isNotEmpty).join(' ').trim();
    return UserProfileName(
      firstName: normalizedFirstName,
      lastName: normalizedLastName,
      displayName: displayName,
    );
  }

  Future<UserProfileName> fetchCurrentUserName() async {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid.trim();
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }

    final snapshot = await _users.doc(uid).get();
    final data = snapshot.data();
    final firstName = _readText(data?['firstName']);
    final lastName = _readText(data?['lastName']);
    if (firstName != null) {
      return buildName(firstName: firstName, lastName: lastName ?? '');
    }

    return const UserProfileName(firstName: '', lastName: '', displayName: '');
  }

  Future<void> updateCurrentUserName({
    required String firstName,
    required String lastName,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid.trim();
    final email = user?.email?.trim();
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    if (email == null || email.isEmpty) {
      throw StateError('Current account has no email.');
    }

    final name = buildName(firstName: firstName, lastName: lastName);
    if (name.firstName.isEmpty) {
      throw StateError('First name is required.');
    }
    if (name.displayName.isEmpty) {
      throw StateError('Display name is required.');
    }

    await user?.updateDisplayName(name.displayName);
    await _syncProfileDocuments(uid: uid, email: email, name: name);
    await _runBestEffortProfileSync(
      label: 'friend records',
      action: () => _syncFriendRecords(uid: uid, email: email, name: name),
    );
    await _runBestEffortProfileSync(
      label: 'friend requests',
      action: () => _syncFriendRequests(uid: uid, email: email, name: name),
    );
    await _runBestEffortProfileSync(
      label: 'shared session invites',
      action: () =>
          _syncSharedSessionInvites(uid: uid, email: email, name: name),
    );
    await _runBestEffortProfileSync(
      label: 'friend-visible profile',
      action: FriendProfileService.instance.syncCurrentUserProfile,
    );
  }

  Future<void> _runBestEffortProfileSync({
    required String label,
    required Future<void> Function() action,
  }) async {
    try {
      await action();
    } catch (error, stackTrace) {
      debugPrint('Profile $label sync failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _syncProfileDocuments({
    required String uid,
    required String email,
    required UserProfileName name,
  }) async {
    final profile = <String, dynamic>{
      'uid': uid,
      'email': email,
      'emailLower': email.toLowerCase(),
      'firstName': name.firstName,
      if (name.lastName.isNotEmpty) 'lastName': name.lastName,
      if (name.lastName.isEmpty) 'lastName': FieldValue.delete(),
      'displayName': name.displayName,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    await _users.doc(uid).set(profile, SetOptions(merge: true));
    await _runBestEffortProfileSync(
      label: 'public profile',
      action: () =>
          _publicProfiles.doc(uid).set(profile, SetOptions(merge: true)),
    );
    await _runBestEffortProfileSync(
      label: 'friend profile summary',
      action: () => _users
          .doc(uid)
          .collection('friendProfile')
          .doc('summary')
          .set(profile, SetOptions(merge: true)),
    );
  }

  Future<void> _syncFriendRecords({
    required String uid,
    required String email,
    required UserProfileName name,
  }) async {
    final snapshot = await _users.doc(uid).collection('friends').get();
    if (snapshot.docs.isEmpty) return;

    var batch = FirebaseFirestore.instance.batch();
    var operations = 0;
    for (final doc in snapshot.docs) {
      final friendUid = doc.id.trim();
      if (friendUid.isEmpty) continue;
      final status = _mirroredFriendStatus(doc.data()['status']);
      final ref = _users.doc(friendUid).collection('friends').doc(uid);
      batch.set(ref, {
        'uid': uid,
        'email': email,
        'emailLower': email.toLowerCase(),
        'firstName': name.firstName,
        if (name.lastName.isNotEmpty) 'lastName': name.lastName,
        if (name.lastName.isEmpty) 'lastName': FieldValue.delete(),
        'displayName': name.displayName,
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      operations++;
      if (operations >= 450) {
        await batch.commit();
        batch = FirebaseFirestore.instance.batch();
        operations = 0;
      }
    }
    if (operations > 0) await batch.commit();
  }

  Future<void> _syncFriendRequests({
    required String uid,
    required String email,
    required UserProfileName name,
  }) async {
    final docs = await _getParticipantDocs(
      collection: _friendRequests,
      uid: uid,
    );
    if (docs.isEmpty) return;

    final batch = FirebaseFirestore.instance.batch();
    for (final doc in docs) {
      final data = doc.data();
      final isSender = data['senderUid'] == uid;
      final prefix = isSender ? 'sender' : 'receiver';
      batch.set(doc.reference, {
        '${prefix}Email': email,
        '${prefix}DisplayName': name.displayName,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
    await batch.commit();
  }

  Future<void> _syncSharedSessionInvites({
    required String uid,
    required String email,
    required UserProfileName name,
  }) async {
    final docs = await _getParticipantDocs(
      collection: _sharedSessionInvites,
      uid: uid,
    );
    if (docs.isEmpty) return;

    var batch = FirebaseFirestore.instance.batch();
    var operations = 0;
    for (final doc in docs) {
      final data = doc.data();
      final participantProfiles = _readParticipantProfiles(
        data['participantProfiles'],
      );
      final currentProfile = Map<String, String>.from(
        participantProfiles[uid] ?? const <String, String>{},
      );
      currentProfile['email'] = email;
      currentProfile['displayName'] = name.displayName;
      participantProfiles[uid] = currentProfile;
      final payload = <String, dynamic>{
        'participantProfiles': participantProfiles,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (data['senderUid'] == uid) {
        payload['senderDisplayName'] = name.displayName;
      }
      if (data['receiverUid'] == uid) {
        payload['receiverDisplayName'] = name.displayName;
      }
      batch.set(doc.reference, payload, SetOptions(merge: true));
      operations++;
      if (operations >= 450) {
        await batch.commit();
        batch = FirebaseFirestore.instance.batch();
        operations = 0;
      }
    }
    if (operations > 0) await batch.commit();
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _getParticipantDocs({
    required CollectionReference<Map<String, dynamic>> collection,
    required String uid,
  }) async {
    final sentSnapshot = await collection
        .where('senderUid', isEqualTo: uid)
        .get();
    final receivedSnapshot = await collection
        .where('receiverUid', isEqualTo: uid)
        .get();
    final merged = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{
      for (final doc in sentSnapshot.docs) doc.id: doc,
      for (final doc in receivedSnapshot.docs) doc.id: doc,
    };
    return merged.values.toList(growable: false);
  }

  Map<String, Map<String, String>> _readParticipantProfiles(dynamic value) {
    if (value is! Map) return <String, Map<String, String>>{};
    final result = <String, Map<String, String>>{};
    for (final entry in value.entries) {
      final uid = entry.key is String ? (entry.key as String).trim() : '';
      final profile = entry.value;
      if (uid.isEmpty || profile is! Map) continue;
      final email = _readText(profile['email']);
      final displayName = _readText(profile['displayName']);
      final skinPackageId = _readText(profile['skinPackageId']);
      result[uid] = <String, String>{
        'email': ?email,
        'displayName': ?displayName,
        'skinPackageId': ?skinPackageId,
      };
    }
    return result;
  }

  String _mirroredFriendStatus(dynamic status) {
    return switch (status) {
      'requested' => 'incoming',
      'incoming' => 'requested',
      'confirmed' => 'confirmed',
      _ => 'confirmed',
    };
  }

  String? _readText(dynamic value) {
    final text = value is String ? normalizeNamePart(value) : '';
    return text.isEmpty ? null : text;
  }
}
