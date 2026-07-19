import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/state/app_gold_store.dart';
import '../../../shared/state/app_life_store.dart';
import '../../../shared/state/app_settings_store.dart';

class FriendVisibleProfile {
  const FriendVisibleProfile({
    required this.uid,
    required this.email,
    this.displayName,
    required this.skinPackageId,
    required this.showLifeToFriends,
    required this.showGoldToFriends,
    this.life,
    this.gold,
  });

  final String uid;
  final String email;
  final String? displayName;
  final String skinPackageId;
  final bool showLifeToFriends;
  final bool showGoldToFriends;
  final double? life;
  final double? gold;

  String get displayLabel {
    final name = displayName?.trim();
    return name == null || name.isEmpty ? email : name;
  }

  factory FriendVisibleProfile.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    final rawLife = data['life'];
    final rawGold = data['gold'];
    return FriendVisibleProfile(
      uid: (data['uid'] as String?)?.trim().isNotEmpty == true
          ? (data['uid'] as String).trim()
          : doc.reference.parent.parent?.id ?? doc.id,
      email: (data['email'] as String?)?.trim().isNotEmpty == true
          ? (data['email'] as String).trim()
          : 'FocusBloom user',
      displayName: (data['displayName'] as String?)?.trim().isNotEmpty == true
          ? (data['displayName'] as String).trim()
          : null,
      skinPackageId: AvatarAssetCatalog.normalizedSkinPackageId(
        (data['selectedSkinPackageId'] as String?)?.trim() ??
            AvatarAssetCatalog.defaultSkinPackageId,
      ),
      showLifeToFriends: data['showLifeToFriends'] == true,
      showGoldToFriends: data['showGoldToFriends'] == true,
      life: rawLife is num ? rawLife.toDouble() : null,
      gold: rawGold is num ? rawGold.toDouble() : null,
    );
  }
}

class FriendProfileService {
  FriendProfileService._();

  static final FriendProfileService instance = FriendProfileService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  CollectionReference<Map<String, dynamic>> get _publicProfiles =>
      FirebaseFirestore.instance.collection('publicUserProfiles');

  DocumentReference<Map<String, dynamic>> _summaryDoc(String uid) {
    return _users.doc(uid).collection('friendProfile').doc('summary');
  }

  Future<void> syncCurrentUserProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid;
    final email = user?.email?.trim();
    if (uid == null || uid.isEmpty || email == null || email.isEmpty) return;

    final displayName = user?.displayName?.trim();
    final settings = AppSettingsStore.instance.settings;
    final skinPackageId = AvatarAssetCatalog.normalizedSkinPackageId(
      settings.selectedSkinPackageId,
    );
    final publicProfile = <String, dynamic>{
      'uid': uid,
      'email': email,
      'emailLower': email.toLowerCase(),
      if (displayName != null && displayName.isNotEmpty)
        'displayName': displayName,
      'selectedSkinPackageId': skinPackageId,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    final friendProfile = <String, dynamic>{
      ...publicProfile,
      'showLifeToFriends': settings.showLifeToFriends,
      'showGoldToFriends': settings.showGoldToFriends,
      if (settings.showLifeToFriends) 'life': AppLifeStore.instance.life,
      if (!settings.showLifeToFriends) 'life': FieldValue.delete(),
      if (settings.showGoldToFriends) 'gold': AppGoldStore.instance.preciseGold,
      if (!settings.showGoldToFriends) 'gold': FieldValue.delete(),
    };

    await _publicProfiles.doc(uid).set(publicProfile, SetOptions(merge: true));
    await _summaryDoc(uid).set(friendProfile, SetOptions(merge: true));
  }

  Stream<FriendVisibleProfile?> watchProfile(String uid) {
    final normalizedUid = uid.trim();
    if (normalizedUid.isEmpty) {
      return Stream<FriendVisibleProfile?>.value(null);
    }
    return _summaryDoc(normalizedUid).snapshots().map((snapshot) {
      if (!snapshot.exists) return null;
      return FriendVisibleProfile.fromDoc(snapshot);
    });
  }
}
