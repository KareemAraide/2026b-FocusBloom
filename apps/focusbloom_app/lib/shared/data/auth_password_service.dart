import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'history_service.dart';

class AuthPasswordService {
  AuthPasswordService._();

  static final AuthPasswordService instance = AuthPasswordService._();

  Future<User> _reloadCurrentUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('User is not authenticated.');
    }

    await user.reload();
    final refreshedUser = FirebaseAuth.instance.currentUser;
    if (refreshedUser == null) {
      throw StateError('User is not authenticated.');
    }
    await _syncCurrentUserEmailMetadata(refreshedUser);
    return refreshedUser;
  }

  Future<void> _syncCurrentUserEmailMetadata(User user) async {
    final uid = user.uid.trim();
    final email = user.email?.trim();
    if (uid.isEmpty || email == null || email.isEmpty) return;

    try {
      final displayName = user.displayName?.trim();
      final publicProfile = {
        'uid': uid,
        'email': email,
        'emailLower': email.toLowerCase(),
        if (displayName != null && displayName.isNotEmpty)
          'displayName': displayName,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .set(publicProfile, SetOptions(merge: true));
      await FirebaseFirestore.instance
          .collection('publicUserProfiles')
          .doc(uid)
          .set(publicProfile, SetOptions(merge: true));
    } catch (_) {
      // Authentication remains the source of truth; metadata sync is best-effort.
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    final normalized = email.trim();
    if (normalized.isEmpty) {
      throw StateError('Email is required.');
    }
    await FirebaseAuth.instance.sendPasswordResetEmail(email: normalized);
  }

  Future<void> sendVerificationEmail() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('User is not authenticated.');
    }
    await user.sendEmailVerification();
  }

  Future<bool> reloadAndCheckEmailVerified() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    await user.reload();
    final refreshedUser = FirebaseAuth.instance.currentUser;
    if (refreshedUser != null) {
      await _syncCurrentUserEmailMetadata(refreshedUser);
    }
    return refreshedUser?.emailVerified == true;
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = await _reloadCurrentUser();

    final email = user.email?.trim();
    if (email == null || email.isEmpty) {
      throw StateError('No email found for current account.');
    }

    final credential = EmailAuthProvider.credential(
      email: email,
      password: currentPassword,
    );

    await user.reauthenticateWithCredential(credential);
    await user.updatePassword(newPassword);
    await HistoryService.instance.logPasswordChanged();
  }

  Future<void> addEmailSignInToCurrentUser({
    required String email,
    required String newPassword,
  }) async {
    final user = await _reloadCurrentUser();

    final normalizedEmail = email.trim();
    if (normalizedEmail.isEmpty) {
      throw StateError('Email is required.');
    }
    final hasEmailSignIn = user.providerData.any(
      (info) => info.providerId == 'password',
    );
    if (hasEmailSignIn) {
      throw StateError('Email sign-in is already enabled for this account.');
    }

    final credential = EmailAuthProvider.credential(
      email: normalizedEmail,
      password: newPassword,
    );
    await user.linkWithCredential(credential);
    await user.reload();
    final refreshedUser = FirebaseAuth.instance.currentUser;
    if (refreshedUser != null) {
      await _syncCurrentUserEmailMetadata(refreshedUser);
      if (!refreshedUser.emailVerified) {
        await refreshedUser.sendEmailVerification();
      }
    }
    await HistoryService.instance.logUserSettingsUpdated(
      changedFields: const ['email sign-in added'],
      data: <String, dynamic>{'email': normalizedEmail},
    );
  }

  Future<void> requestEmailChange({
    required String currentPassword,
    required String newEmail,
  }) async {
    final user = await _reloadCurrentUser();

    final currentEmail = user.email?.trim();
    if (currentEmail == null || currentEmail.isEmpty) {
      throw StateError('No email found for current account.');
    }

    final normalizedNewEmail = newEmail.trim();
    if (normalizedNewEmail.isEmpty) {
      throw StateError('New email is required.');
    }

    final credential = EmailAuthProvider.credential(
      email: currentEmail,
      password: currentPassword,
    );

    await user.reauthenticateWithCredential(credential);
    await user.verifyBeforeUpdateEmail(normalizedNewEmail);
    await HistoryService.instance.logUserSettingsUpdated(
      changedFields: const ['email change requested'],
      data: <String, dynamic>{
        'previousEmail': currentEmail,
        'newEmail': normalizedNewEmail,
      },
    );
  }
}
