import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'history_service.dart';

typedef GoogleCredentialProvider =
    Future<GoogleAuthCredentialDraft?> Function();

class GoogleAuthCredentialDraft {
  const GoogleAuthCredentialDraft({required this.credential, this.email});

  final AuthCredential credential;
  final String? email;
}

class GoogleAuthCancelledException implements Exception {
  const GoogleAuthCancelledException();
}

class GoogleAuthService {
  GoogleAuthService({
    FirebaseAuth? auth,
    GoogleCredentialProvider? credentialProvider,
    HistoryService? historyService,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _credentialProvider = credentialProvider,
       _historyService = historyService ?? HistoryService.instance;

  static final GoogleAuthService instance = GoogleAuthService();

  final FirebaseAuth _auth;
  final GoogleCredentialProvider? _credentialProvider;
  final HistoryService _historyService;
  bool _googleSignInInitialized = false;

  static bool isGoogleLinked(User? user) {
    if (user == null) return false;
    return user.providerData.any((info) => info.providerId == 'google.com');
  }

  Future<GoogleAuthCredentialDraft?> requestGoogleCredential() async {
    final injectedProvider = _credentialProvider;
    if (injectedProvider != null) {
      return injectedProvider();
    }

    try {
      await _ensureGoogleSignInInitialized();
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw StateError('Google sign-in is not supported on this platform.');
      }
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.trim().isEmpty) {
        throw StateError('Google did not return an ID token.');
      }

      return GoogleAuthCredentialDraft(
        credential: GoogleAuthProvider.credential(idToken: idToken),
        email: account.email,
      );
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      rethrow;
    }
  }

  Future<UserCredential> signInWithGoogle() async {
    final draft = await requestGoogleCredential();
    if (draft == null) {
      throw const GoogleAuthCancelledException();
    }
    return _auth.signInWithCredential(draft.credential);
  }

  Future<void> linkCurrentUserWithGoogle(
    GoogleAuthCredentialDraft draft,
  ) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('User is not authenticated.');
    }
    if (isGoogleLinked(user)) {
      throw StateError('Google is already connected to this account.');
    }

    await user.linkWithCredential(draft.credential);
    await user.reload();
    await _historyService.logUserSettingsUpdated(
      changedFields: const ['Google account connected'],
      data: <String, dynamic>{'googleEmail': draft.email},
    );
  }

  Future<void> _ensureGoogleSignInInitialized() async {
    if (_googleSignInInitialized) return;
    await GoogleSignIn.instance.initialize();
    _googleSignInInitialized = true;
  }
}
