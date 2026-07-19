import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../features/friends/data/friend_profile_service.dart';
import '../rewards/life_momentum_calculator.dart';
import '../state/app_connectivity_store.dart';
import '../state/app_gold_store.dart';
import '../state/app_life_store.dart';

class AppliedTimerEconomyResult {
  const AppliedTimerEconomyResult({
    required this.calculated,
    required this.previousGold,
    required this.newGold,
    required this.actualGoldDelta,
    required this.previousLife,
    required this.newLife,
    required this.actualLifeDelta,
  });

  final TimerEconomyResult calculated;
  final double previousGold;
  final double newGold;
  final double actualGoldDelta;
  final double previousLife;
  final double newLife;
  final double actualLifeDelta;
}

class UserGoldService {
  UserGoldService._();

  static final UserGoldService instance = UserGoldService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');
  CollectionReference<Map<String, dynamic>> get _publicProfiles =>
      FirebaseFirestore.instance.collection('publicUserProfiles');
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _goldSub;

  Future<void> ensureAndLoadForUser(String? uid) async {
    if (uid == null || uid.isEmpty) {
      stopGoldSync();
      AppGoldStore.instance.reset();
      AppLifeStore.instance.reset();
      return;
    }

    final currentEmail = FirebaseAuth.instance.currentUser?.email;
    final currentEmailLower = currentEmail?.trim().toLowerCase();

    try {
      final userRef = _users.doc(uid);
      final snapshot = await userRef.get();

      if (!snapshot.exists) {
        final publicProfile = {
          'uid': uid,
          'email': currentEmail,
          'emailLower': ?currentEmailLower,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        await userRef.set({
          ...publicProfile,
          'gold': 0,
          'life': AppLifeStore.defaultLife,
          'createdAt': FieldValue.serverTimestamp(),
        });
        await _publicProfiles
            .doc(uid)
            .set(publicProfile, SetOptions(merge: true));
        AppGoldStore.instance.setGold(0);
        AppLifeStore.instance.reset();
        unawaited(FriendProfileService.instance.syncCurrentUserProfile());
        startGoldSync(uid);
        return;
      }

      final data = snapshot.data();
      final rawGold = data?['gold'];
      final rawLife = data?['life'];
      final double gold = rawGold is num ? rawGold.toDouble() : 0;
      final double life = rawLife is num
          ? rawLife.toDouble()
          : AppLifeStore.defaultLife;
      AppGoldStore.instance.setGold(gold);
      AppLifeStore.instance.setLife(life);
      unawaited(FriendProfileService.instance.syncCurrentUserProfile());

      final storedUid = data?['uid'];
      final storedEmail = data?['email'];
      final storedEmailLower = data?['emailLower'];

      final shouldPatchGold = rawGold is! num;
      final shouldPatchLife = rawLife is! num;
      final shouldPatchUid = storedUid != uid;
      final shouldPatchEmail =
          currentEmail != null && storedEmail != currentEmail;
      final shouldPatchEmailLower =
          currentEmailLower != null && storedEmailLower != currentEmailLower;

      if (shouldPatchGold ||
          shouldPatchLife ||
          shouldPatchUid ||
          shouldPatchEmail ||
          shouldPatchEmailLower) {
        final patch = <String, dynamic>{
          if (shouldPatchGold) 'gold': gold,
          if (shouldPatchLife) 'life': life,
          if (shouldPatchUid) 'uid': uid,
          if (shouldPatchEmail) 'email': currentEmail,
          if (shouldPatchEmailLower) 'emailLower': currentEmailLower,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        await userRef.set(patch, SetOptions(merge: true));
        if (shouldPatchUid || shouldPatchEmail || shouldPatchEmailLower) {
          await _publicProfiles.doc(uid).set({
            'uid': uid,
            'email': currentEmail,
            'emailLower': ?currentEmailLower,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      }
      startGoldSync(uid);
    } catch (_) {
      if (AppConnectivityStore.instance.isOnline) {
        AppGoldStore.instance.setGold(0);
        AppLifeStore.instance.reset();
      }
    }
  }

  void startGoldSync(String? uid) {
    _goldSub?.cancel();
    _goldSub = null;
    if (uid == null || uid.isEmpty) {
      AppGoldStore.instance.reset();
      AppLifeStore.instance.reset();
      return;
    }

    _goldSub = _users.doc(uid).snapshots().listen((snapshot) {
      final rawGold = snapshot.data()?['gold'];
      final rawLife = snapshot.data()?['life'];
      final double gold = rawGold is num ? rawGold.toDouble() : 0;
      final double life = rawLife is num
          ? rawLife.toDouble()
          : AppLifeStore.defaultLife;
      AppGoldStore.instance.setGold(gold);
      AppLifeStore.instance.setLife(life);
      unawaited(FriendProfileService.instance.syncCurrentUserProfile());
    });
  }

  void stopGoldSync() {
    _goldSub?.cancel();
    _goldSub = null;
  }

  double goldFromFocusSeconds(double seconds, {double multiplier = 1.0}) {
    if (seconds <= 0 || multiplier <= 0) return 0;
    return (seconds / 60.0) * multiplier;
  }

  Future<double> awardGoldForFocusSeconds(
    double seconds, {
    double multiplier = 1.0,
  }) async {
    final amount = goldFromFocusSeconds(seconds, multiplier: multiplier);
    return addGold(amount);
  }

  Future<double> addGold(double amount) async {
    if (amount <= 0) return 0;
    AppGoldStore.instance.addGold(amount);
    unawaited(FriendProfileService.instance.syncCurrentUserProfile());
    unawaited(incrementCurrentUserGold(amount));
    return amount;
  }

  Future<AppliedTimerEconomyResult> applyTimerEconomyResult(
    TimerEconomyResult calculated,
  ) async {
    final previousGold = AppGoldStore.instance.preciseGold;
    final previousLife = AppLifeStore.instance.life;
    final actualGoldDelta = AppGoldStore.instance.applyGoldDelta(
      calculated.goldDelta,
    );
    final actualLifeDelta = AppLifeStore.instance.applyLifeDelta(
      calculated.lifeDelta,
    );
    final result = AppliedTimerEconomyResult(
      calculated: calculated,
      previousGold: previousGold,
      newGold: AppGoldStore.instance.preciseGold,
      actualGoldDelta: actualGoldDelta,
      previousLife: previousLife,
      newLife: AppLifeStore.instance.life,
      actualLifeDelta: actualLifeDelta,
    );
    unawaited(_persistCurrentUserEconomy());
    unawaited(FriendProfileService.instance.syncCurrentUserProfile());
    return result;
  }

  Future<bool> spendGold(double amount) async {
    if (amount <= 0) return true;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return false;
    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) return false;
    final currentEmail = FirebaseAuth.instance.currentUser?.email;
    final currentEmailLower = currentEmail?.trim().toLowerCase();

    try {
      final newBalance = await FirebaseFirestore.instance
          .runTransaction<double>((transaction) async {
            final userRef = _users.doc(uid);
            final snapshot = await transaction.get(userRef);
            final rawGold = snapshot.data()?['gold'];
            final currentGold = rawGold is num ? rawGold.toDouble() : 0.0;
            if (currentGold + 1e-9 < amount) return -1;
            final nextGold = currentGold - amount;
            transaction.set(userRef, {
              'uid': uid,
              'email': currentEmail,
              'emailLower': ?currentEmailLower,
              'gold': nextGold,
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
            return nextGold;
          });
      if (newBalance < 0) return false;
      AppGoldStore.instance.setGold(newBalance);
      unawaited(FriendProfileService.instance.syncCurrentUserProfile());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> persistCurrentUserGold() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;
    final currentEmail = FirebaseAuth.instance.currentUser?.email;
    final currentEmailLower = currentEmail?.trim().toLowerCase();

    try {
      await _users.doc(uid).set({
        'uid': uid,
        'email': currentEmail,
        'emailLower': ?currentEmailLower,
        'gold': AppGoldStore.instance.preciseGold,
        'life': AppLifeStore.instance.life,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await FriendProfileService.instance.syncCurrentUserProfile();
    } catch (_) {
      // Keep local gold even when persistence fails temporarily.
    }
  }

  Future<void> incrementCurrentUserGold(double amount) async {
    if (amount <= 0) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;
    final currentEmail = FirebaseAuth.instance.currentUser?.email;
    final currentEmailLower = currentEmail?.trim().toLowerCase();

    try {
      await _users.doc(uid).set({
        'uid': uid,
        'email': currentEmail,
        'emailLower': ?currentEmailLower,
        'gold': FieldValue.increment(amount),
        'life': AppLifeStore.instance.life,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await FriendProfileService.instance.syncCurrentUserProfile();
    } catch (_) {
      // Keep local gold even when persistence fails temporarily.
    }
  }

  Future<void> refreshCurrentUserGold() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;
    try {
      final snapshot = await _users.doc(uid).get();
      final rawGold = snapshot.data()?['gold'];
      final rawLife = snapshot.data()?['life'];
      final gold = rawGold is num ? rawGold.toDouble() : 0.0;
      final life = rawLife is num
          ? rawLife.toDouble()
          : AppLifeStore.defaultLife;
      AppGoldStore.instance.setGold(gold);
      AppLifeStore.instance.setLife(life);
      await FriendProfileService.instance.syncCurrentUserProfile();
    } catch (_) {
      // Keep the current local value when refresh is unavailable.
    }
  }

  Future<void> _persistCurrentUserEconomy() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;
    final currentEmail = FirebaseAuth.instance.currentUser?.email;
    final currentEmailLower = currentEmail?.trim().toLowerCase();

    try {
      await _users.doc(uid).set({
        'uid': uid,
        'email': currentEmail,
        'emailLower': ?currentEmailLower,
        'gold': AppGoldStore.instance.preciseGold,
        'life': AppLifeStore.instance.life,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await FriendProfileService.instance.syncCurrentUserProfile();
    } catch (_) {
      // Keep local economy state even when persistence fails temporarily.
    }
  }
}
