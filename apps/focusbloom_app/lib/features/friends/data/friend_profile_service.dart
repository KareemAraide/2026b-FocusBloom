import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/rewards/life_momentum_calculator.dart';
import '../../../shared/state/app_gold_store.dart';
import '../../../shared/state/app_life_store.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/avatar_state_store.dart';
import '../../profile/data/profile_stats_service.dart';

class FriendVisibleProfile {
  const FriendVisibleProfile({
    required this.uid,
    required this.email,
    this.displayName,
    required this.skinPackageId,
    required this.avatarState,
    required this.levelProgress,
    required this.showLifeToFriends,
    required this.showGoldToFriends,
    required this.showOwnedSkinsToFriends,
    this.life,
    this.gold,
    this.ownedSkinPackageIds = const <String>[],
  });

  final String uid;
  final String email;
  final String? displayName;
  final String skinPackageId;
  final AvatarVisualState avatarState;
  final ProfileLevelProgress levelProgress;
  final bool showLifeToFriends;
  final bool showGoldToFriends;
  final bool showOwnedSkinsToFriends;
  final double? life;
  final double? gold;
  final List<String> ownedSkinPackageIds;

  String get displayLabel {
    final name = displayName?.trim();
    return name == null || name.isEmpty ? email : name;
  }

  FriendVisibleProfile mergePublicProfile(FriendVisibleProfile publicProfile) {
    return FriendVisibleProfile(
      uid: uid,
      email: publicProfile.email,
      displayName: publicProfile.displayName,
      skinPackageId: publicProfile.skinPackageId,
      avatarState: publicProfile.avatarState,
      levelProgress: publicProfile.levelProgress,
      showLifeToFriends: showLifeToFriends,
      showGoldToFriends: showGoldToFriends,
      showOwnedSkinsToFriends: showOwnedSkinsToFriends,
      life: life,
      gold: gold,
      ownedSkinPackageIds: ownedSkinPackageIds,
    );
  }

  factory FriendVisibleProfile.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    final rawLife = data['life'];
    final rawGold = data['gold'];
    final ownedSkinPackageIds = <String>[];
    final rawOwnedSkinPackageIds = data['ownedSkinPackageIds'];
    if (rawOwnedSkinPackageIds is List) {
      for (final rawId in rawOwnedSkinPackageIds) {
        final id = rawId is String ? rawId.trim() : '';
        if (id.isEmpty || !AvatarAssetCatalog.hasSkinPackage(id)) continue;
        ownedSkinPackageIds.add(AvatarAssetCatalog.normalizedSkinPackageId(id));
      }
    }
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
      avatarState: _readAvatarVisualState(data['avatarState']),
      levelProgress: ProfileLevelProgress(
        level: _readInt(data['level'], 1),
        totalXp: _readInt(data['totalXp'], 0),
        xpIntoLevel: _readInt(data['xpIntoLevel'], 0),
        xpForNextLevel: _readInt(
          data['xpForNextLevel'],
          ProfileLevelProgress.xpNeededForNextLevel(1),
        ),
      ),
      showLifeToFriends: data['showLifeToFriends'] == true,
      showGoldToFriends: data['showGoldToFriends'] == true,
      showOwnedSkinsToFriends: data['showOwnedSkinsToFriends'] == true,
      life: rawLife is num ? rawLife.toDouble() : null,
      gold: rawGold is num ? rawGold.toDouble() : null,
      ownedSkinPackageIds: ownedSkinPackageIds,
    );
  }

  factory FriendVisibleProfile.fromPublicDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    return FriendVisibleProfile(
      uid: (data['uid'] as String?)?.trim().isNotEmpty == true
          ? (data['uid'] as String).trim()
          : doc.id,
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
      avatarState: _readAvatarVisualState(data['avatarState']),
      levelProgress: _readLevelProgress(data),
      showLifeToFriends: false,
      showGoldToFriends: false,
      showOwnedSkinsToFriends: false,
    );
  }

  factory FriendVisibleProfile.fallback({
    required String uid,
    required String email,
    String? displayName,
    String? skinPackageId,
  }) {
    return FriendVisibleProfile(
      uid: uid,
      email: email.trim().isEmpty ? 'FocusBloom user' : email.trim(),
      displayName: displayName?.trim().isNotEmpty == true
          ? displayName!.trim()
          : null,
      skinPackageId: AvatarAssetCatalog.normalizedSkinPackageId(
        skinPackageId ?? AvatarAssetCatalog.defaultSkinPackageId,
      ),
      avatarState: AvatarVisualState.idle,
      levelProgress: ProfileLevelProgress.fromTotalXp(0),
      showLifeToFriends: false,
      showGoldToFriends: false,
      showOwnedSkinsToFriends: false,
    );
  }

  static int _readInt(dynamic value, int fallback) {
    if (value is int) return value < 0 ? fallback : value;
    if (value is num) {
      final parsed = value.toInt();
      return parsed < 0 ? fallback : parsed;
    }
    return fallback;
  }

  static ProfileLevelProgress _readLevelProgress(Map<String, dynamic> data) {
    final totalXp = _readInt(data['totalXp'], 0);
    final hasStoredProgress =
        data.containsKey('level') ||
        data.containsKey('xpIntoLevel') ||
        data.containsKey('xpForNextLevel');
    if (!hasStoredProgress) {
      return ProfileLevelProgress.fromTotalXp(totalXp);
    }
    return ProfileLevelProgress(
      level: _readInt(data['level'], 1),
      totalXp: totalXp,
      xpIntoLevel: _readInt(data['xpIntoLevel'], 0),
      xpForNextLevel: _readInt(
        data['xpForNextLevel'],
        ProfileLevelProgress.xpNeededForNextLevel(1),
      ),
    );
  }

  static AvatarVisualState _readAvatarVisualState(dynamic value) {
    final raw = value is String ? value.trim().toLowerCase() : '';
    for (final state in AvatarVisualState.values) {
      if (raw == state.name ||
          raw == AvatarAssetCatalog.stateFolder(state).toLowerCase()) {
        return state;
      }
    }
    return AvatarVisualState.idle;
  }
}

class FriendProfileService {
  FriendProfileService._();

  static final FriendProfileService instance = FriendProfileService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  CollectionReference<Map<String, dynamic>> get _publicProfiles =>
      FirebaseFirestore.instance.collection('publicUserProfiles');
  Timer? _profileSyncDebounce;
  AvatarVisualState? _lastQueuedAvatarState;
  bool _profileSyncStarted = false;

  DocumentReference<Map<String, dynamic>> _summaryDoc(String uid) {
    return _users.doc(uid).collection('friendProfile').doc('summary');
  }

  void startCurrentUserProfileSync() {
    if (_profileSyncStarted) return;
    _profileSyncStarted = true;
    AvatarStateStore.instance.addListener(_scheduleProfileSyncForStateChange);
    AppLifeStore.instance.addListener(_scheduleProfileSyncForStateChange);
    _lastQueuedAvatarState = _currentAvatarVisualState;
  }

  void stopCurrentUserProfileSync() {
    if (!_profileSyncStarted) return;
    _profileSyncStarted = false;
    AvatarStateStore.instance.removeListener(
      _scheduleProfileSyncForStateChange,
    );
    AppLifeStore.instance.removeListener(_scheduleProfileSyncForStateChange);
    _profileSyncDebounce?.cancel();
    _profileSyncDebounce = null;
    _lastQueuedAvatarState = null;
  }

  void _scheduleProfileSyncForStateChange() {
    final nextState = _currentAvatarVisualState;
    if (_lastQueuedAvatarState == nextState) return;
    _lastQueuedAvatarState = nextState;
    _profileSyncDebounce?.cancel();
    _profileSyncDebounce = Timer(const Duration(milliseconds: 350), () {
      unawaited(_syncCurrentUserProfileBestEffort());
    });
  }

  Future<void> _syncCurrentUserProfileBestEffort() async {
    try {
      await syncCurrentUserProfile();
    } catch (error, stackTrace) {
      debugPrint('Friend-visible profile sync failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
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
    final avatarState = _currentAvatarVisualState;
    var stats = const ProfileStats(
      totalFocusSeconds: 0,
      completedFocusSessions: 0,
    );
    try {
      stats = await ProfileStatsService.instance.fetchStats();
    } catch (error, stackTrace) {
      debugPrint(
        'Profile stats load failed during friend profile sync: $error',
      );
      debugPrintStack(stackTrace: stackTrace);
    }
    final progress = stats.levelProgress;
    final userSnapshot = await _users.doc(uid).get();
    final userData = userSnapshot.data();
    final firstName = _readProfileText(userData?['firstName']);
    final lastName = _readProfileText(userData?['lastName']);
    final storedDisplayName = _readProfileText(userData?['displayName']);
    final resolvedDisplayName = (displayName != null && displayName.isNotEmpty)
        ? displayName
        : storedDisplayName;
    final ownedSkinPackageIds = _ownedSkinPackageIdsFromData(userData);
    final publicProfile = <String, dynamic>{
      'uid': uid,
      'email': email,
      'emailLower': email.toLowerCase(),
      'firstName': ?firstName,
      'lastName': ?lastName,
      'displayName': ?resolvedDisplayName,
      'selectedSkinPackageId': skinPackageId,
      'avatarState': avatarState.name,
      'totalFocusSeconds': stats.totalFocusSeconds,
      'completedFocusSessions': stats.completedFocusSessions,
      'totalXp': progress.totalXp,
      'level': progress.level,
      'xpIntoLevel': progress.xpIntoLevel,
      'xpForNextLevel': progress.xpForNextLevel,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    final friendProfile = <String, dynamic>{
      ...publicProfile,
      'totalFocusSeconds': stats.totalFocusSeconds,
      'completedFocusSessions': stats.completedFocusSessions,
      'totalXp': progress.totalXp,
      'level': progress.level,
      'xpIntoLevel': progress.xpIntoLevel,
      'xpForNextLevel': progress.xpForNextLevel,
      'showLifeToFriends': settings.showLifeToFriends,
      'showGoldToFriends': settings.showGoldToFriends,
      'showOwnedSkinsToFriends': settings.showOwnedSkinsToFriends,
      if (settings.showLifeToFriends) 'life': AppLifeStore.instance.life,
      if (!settings.showLifeToFriends) 'life': FieldValue.delete(),
      if (settings.showGoldToFriends) 'gold': AppGoldStore.instance.preciseGold,
      if (!settings.showGoldToFriends) 'gold': FieldValue.delete(),
      if (settings.showOwnedSkinsToFriends)
        'ownedSkinPackageIds': ownedSkinPackageIds,
      if (!settings.showOwnedSkinsToFriends)
        'ownedSkinPackageIds': FieldValue.delete(),
    };

    await _publicProfiles.doc(uid).set(publicProfile, SetOptions(merge: true));
    await _summaryDoc(uid).set(friendProfile, SetOptions(merge: true));
  }

  Stream<FriendVisibleProfile?> watchProfile(String uid) async* {
    final normalizedUid = uid.trim();
    if (normalizedUid.isEmpty) {
      yield null;
      return;
    }
    try {
      await for (final snapshot in _summaryDoc(normalizedUid).snapshots()) {
        if (!snapshot.exists) {
          yield await _fetchPublicProfile(normalizedUid);
          continue;
        }
        final summaryProfile = FriendVisibleProfile.fromDoc(snapshot);
        final publicProfile = await _fetchPublicProfile(normalizedUid);
        yield publicProfile == null
            ? summaryProfile
            : summaryProfile.mergePublicProfile(publicProfile);
      }
    } on FirebaseException {
      yield await _fetchPublicProfile(normalizedUid);
    }
  }

  Future<FriendVisibleProfile?> _fetchPublicProfile(String uid) async {
    final publicSnapshot = await _publicProfiles.doc(uid).get();
    if (!publicSnapshot.exists) return null;
    return FriendVisibleProfile.fromPublicDoc(publicSnapshot);
  }

  List<String> _ownedSkinPackageIdsFromData(Map<String, dynamic>? data) {
    final ownedSkinPackageIds = <String>{
      AvatarAssetCatalog.defaultSkinPackageId,
    };
    final rawIds = data?['ownedSkinPackageIds'];
    if (rawIds is List) {
      for (final raw in rawIds) {
        final id = raw is String ? raw.trim() : '';
        if (id.isEmpty || !AvatarAssetCatalog.hasSkinPackage(id)) continue;
        ownedSkinPackageIds.add(AvatarAssetCatalog.normalizedSkinPackageId(id));
      }
    }
    return ownedSkinPackageIds.toList(growable: false)..sort();
  }

  String? _readProfileText(dynamic value) {
    final text = value is String ? value.trim() : '';
    return text.isEmpty ? null : text;
  }

  AvatarVisualState get _currentAvatarVisualState {
    final mood = AvatarStateStore.instance.mood;
    if (mood == AvatarMood.idle &&
        AppLifeStore.instance.life <
            LifeMomentumCalculator.sadAvatarLifeThreshold) {
      return AvatarVisualState.sad;
    }
    return switch (mood) {
      AvatarMood.idle => AvatarVisualState.idle,
      AvatarMood.focused => AvatarVisualState.focused,
      AvatarMood.happy => AvatarVisualState.celebrating,
      AvatarMood.sad => AvatarVisualState.sad,
    };
  }
}
