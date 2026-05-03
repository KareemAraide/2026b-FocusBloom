import 'package:firebase_auth/firebase_auth.dart';

import 'history_service.dart';

class AuthPasswordService {
  AuthPasswordService._();

  static final AuthPasswordService instance = AuthPasswordService._();

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('User is not authenticated.');
    }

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
}
