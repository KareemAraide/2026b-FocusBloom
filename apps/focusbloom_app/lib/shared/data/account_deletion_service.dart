import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../state/app_connectivity_store.dart';
import 'google_auth_service.dart';

class AccountDeletionService {
  AccountDeletionService._();

  static final AccountDeletionService instance = AccountDeletionService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');
  CollectionReference<Map<String, dynamic>> get _publicProfiles =>
      FirebaseFirestore.instance.collection('publicUserProfiles');

  Future<void> deleteCurrentAccount({required String currentPassword}) async {
    final refreshedUser = await _reloadCurrentUserForDeletion();

    final email = refreshedUser.email?.trim();
    if (email == null || email.isEmpty) {
      throw StateError('No email found for current account.');
    }

    final credential = EmailAuthProvider.credential(
      email: email,
      password: currentPassword,
    );

    await refreshedUser.reauthenticateWithCredential(credential);
    await _deleteAuthenticatedUser(refreshedUser);
  }

  Future<void> deleteCurrentGoogleAccount() async {
    final refreshedUser = await _reloadCurrentUserForDeletion();
    if (!GoogleAuthService.isGoogleOnly(refreshedUser)) {
      throw StateError('Google is not the only sign-in method.');
    }

    await GoogleAuthService.instance.reauthenticateCurrentUserWithGoogle();
    await _deleteAuthenticatedUser(refreshedUser);
  }

  Future<User> _reloadCurrentUserForDeletion() async {
    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) {
      throw StateError(
        'Deleting your account requires an internet connection.',
      );
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('User is not authenticated.');
    }

    await user.reload();
    final refreshedUser = FirebaseAuth.instance.currentUser;
    if (refreshedUser == null) {
      throw StateError('User is not authenticated.');
    }

    if (refreshedUser.uid.trim().isEmpty) {
      throw StateError('User is not authenticated.');
    }
    return refreshedUser;
  }

  Future<void> _deleteAuthenticatedUser(User refreshedUser) async {
    final uid = refreshedUser.uid.trim();
    if (uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    await _deleteUserFirestoreData(uid);
    await refreshedUser.delete();
  }

  Future<void> _deleteUserFirestoreData(String uid) async {
    final userDoc = _users.doc(uid);
    for (final collectionName in const <String>[
      'tasks',
      'categories',
      'history',
      'settings',
      'avatars',
    ]) {
      await _deleteCollection(userDoc.collection(collectionName));
    }
    await _publicProfiles.doc(uid).delete();
    await userDoc.delete();
  }

  Future<void> _deleteCollection(
    CollectionReference<Map<String, dynamic>> collection,
  ) async {
    const batchLimit = 450;
    while (true) {
      final snapshot = await collection.limit(batchLimit).get();
      if (snapshot.docs.isEmpty) return;

      final batch = FirebaseFirestore.instance.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }
}
