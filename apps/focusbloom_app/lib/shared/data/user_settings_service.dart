import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../features/friends/data/friend_profile_service.dart';
import '../models/app_settings.dart';
import '../models/history_event.dart';
import '../state/app_connectivity_store.dart';
import '../state/app_settings_store.dart';
import 'history_service.dart';

class UserSettingsService {
  UserSettingsService._();

  static final UserSettingsService instance = UserSettingsService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;

  DocumentReference<Map<String, dynamic>> _settingsDoc(String uid) {
    return _users.doc(uid).collection('settings').doc('preferences');
  }

  Future<void> ensureAndLoadForUser(String? uid) async {
    if (uid == null || uid.isEmpty) {
      stopSync();
      AppSettingsStore.instance.reset();
      return;
    }

    final doc = _settingsDoc(uid);
    try {
      final snapshot = await doc.get();
      if (!snapshot.exists) {
        final defaults = AppSettings.defaults;
        await doc.set({
          ...defaults.toFirestoreMap(),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        AppSettingsStore.instance.setSettings(defaults);
      } else {
        final loaded = AppSettings.fromFirestoreMap(snapshot.data());
        AppSettingsStore.instance.setSettings(loaded);
      }
      await _syncCurrentUserProfileBestEffort();
      startSync(uid);
    } catch (_) {
      if (AppConnectivityStore.instance.isOnline) {
        AppSettingsStore.instance.reset();
      }
    }
  }

  void startSync(String? uid) {
    _sub?.cancel();
    _sub = null;
    if (uid == null || uid.isEmpty) {
      AppSettingsStore.instance.reset();
      return;
    }
    _sub = _settingsDoc(uid).snapshots().listen((snapshot) {
      final loaded = AppSettings.fromFirestoreMap(snapshot.data());
      AppSettingsStore.instance.setSettings(loaded);
    });
  }

  void stopSync() {
    _sub?.cancel();
    _sub = null;
  }

  Future<void> updateSettings(AppSettings settings) async {
    await _updateSettingsInternal(settings, isReset: false);
  }

  Future<void> _updateSettingsInternal(
    AppSettings settings, {
    required bool isReset,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }

    final previous = AppSettingsStore.instance.settings;
    final changedFields = _collectChangedFields(previous, settings);

    AppSettingsStore.instance.setSettings(settings);
    await _settingsDoc(uid).set({
      ...settings.toFirestoreMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _syncCurrentUserProfileBestEffort();

    if (changedFields.isEmpty) return;
    if (isReset) {
      await HistoryService.instance.logUserSettingsReset(
        resetFields: changedFields,
      );
      return;
    }
    await HistoryService.instance.logUserSettingsUpdated(
      changedFields: changedFields,
    );
  }

  Future<void> resetToDefaults() async {
    await _updateSettingsInternal(AppSettings.defaults, isReset: true);
  }

  Future<void> sendPasswordResetEmailForCurrentUser() async {
    final email = FirebaseAuth.instance.currentUser?.email?.trim();
    if (email == null || email.isEmpty) {
      throw StateError('No email found for current account.');
    }
    await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
  }

  Future<void> _syncCurrentUserProfileBestEffort() async {
    try {
      await FriendProfileService.instance.syncCurrentUserProfile();
    } catch (error, stackTrace) {
      debugPrint('Current user profile sync failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> logAvatarMockTap() async {
    await HistoryService.instance.logAvatarCustomization(
      action: 'mock',
      detail: 'Avatar customization button tapped',
    );
    await HistoryService.instance.logEvent(
      category: HistoryEventCategory.avatar,
      type: 'avatar_mock_opened',
      title: 'Avatar customization (mock)',
      description: 'Avatar customization is not implemented yet.',
    );
  }

  List<String> _collectChangedFields(AppSettings before, AppSettings after) {
    final changes = <String>[];
    if (before.theme != after.theme) {
      changes.add('theme mode');
    }
    if (before.palette != after.palette) {
      changes.add('palette');
    }
    if (before.customSeedColorValue != after.customSeedColorValue) {
      changes.add('custom RGB');
    }
    if (before.defaultStandaloneTimerSeconds !=
        after.defaultStandaloneTimerSeconds) {
      changes.add('default standalone timer');
    }
    if (before.defaultTaskWorkTimeSeconds != after.defaultTaskWorkTimeSeconds) {
      changes.add('default task work time');
    }
    if (before.defaultTaskFilterCompletion !=
            after.defaultTaskFilterCompletion ||
        !_sameSet(
          before.defaultTaskFilterCategoryIds,
          after.defaultTaskFilterCategoryIds,
        )) {
      changes.add('default task filter');
    }
    if (before.defaultHistoryFilterCategory !=
            after.defaultHistoryFilterCategory ||
        before.defaultHistoryFilterFrom != after.defaultHistoryFilterFrom ||
        before.defaultHistoryFilterTo != after.defaultHistoryFilterTo) {
      changes.add('default history filter');
    }
    if (before.defaultFocusModeEnabled != after.defaultFocusModeEnabled ||
        before.defaultFocusModeStrictMode != after.defaultFocusModeStrictMode ||
        before.defaultFocusModeUseDoNotDisturb !=
            after.defaultFocusModeUseDoNotDisturb ||
        before.defaultFocusModeTargetRingerMode !=
            after.defaultFocusModeTargetRingerMode ||
        !_sameSet(
          before.defaultFocusModeBlockedApps,
          after.defaultFocusModeBlockedApps,
        )) {
      changes.add('focus mode defaults');
    }
    if (before.defaultAiPlanSessionSeconds !=
            after.defaultAiPlanSessionSeconds ||
        before.defaultAiPlanBreakSeconds != after.defaultAiPlanBreakSeconds ||
        before.defaultAiPlanPersonalPreference !=
            after.defaultAiPlanPersonalPreference) {
      changes.add('AI plan defaults');
    }
    if (before.defaultHomeFeedFilter != after.defaultHomeFeedFilter ||
        before.defaultHomeFeedCustomUpcomingDays !=
            after.defaultHomeFeedCustomUpcomingDays) {
      changes.add('home feed defaults');
    }
    if (before.selectedSkinPackageId != after.selectedSkinPackageId) {
      changes.add('avatar skin');
    }
    if (before.showLifeToFriends != after.showLifeToFriends ||
        before.showGoldToFriends != after.showGoldToFriends ||
        before.showOwnedSkinsToFriends != after.showOwnedSkinsToFriends) {
      changes.add('privacy');
    }
    return changes;
  }

  bool _sameSet(Set<String> a, Set<String> b) {
    return a.length == b.length && a.containsAll(b);
  }
}
