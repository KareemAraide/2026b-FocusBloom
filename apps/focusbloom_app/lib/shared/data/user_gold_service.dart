import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';

import '../state/app_gold_store.dart';

class UserGoldService {
  UserGoldService._();

  static final UserGoldService instance = UserGoldService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _goldSub;

  Future<void> ensureAndLoadForUser(String? uid) async {
    if (uid == null || uid.isEmpty) {
      stopGoldSync();
      AppGoldStore.instance.reset();
      return;
    }

    final currentEmail = FirebaseAuth.instance.currentUser?.email;

    try {
      final userRef = _users.doc(uid);
      final snapshot = await userRef.get();

      if (!snapshot.exists) {
        await userRef.set({
          'uid': uid,
          'email': currentEmail,
          'gold': 0,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        AppGoldStore.instance.setGold(0);
        return;
      }

      final data = snapshot.data();
      final rawGold = data?['gold'];
      final double gold = rawGold is num ? rawGold.toDouble() : 0;
      AppGoldStore.instance.setGold(gold);

      final storedUid = data?['uid'];
      final storedEmail = data?['email'];

      final shouldPatchGold = rawGold is! num;
      final shouldPatchUid = storedUid != uid;
      final shouldPatchEmail =
          currentEmail != null && storedEmail != currentEmail;

      if (shouldPatchGold || shouldPatchUid || shouldPatchEmail) {
        final patch = <String, dynamic>{
          if (shouldPatchGold) 'gold': gold,
          if (shouldPatchUid) 'uid': uid,
          if (shouldPatchEmail) 'email': currentEmail,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        await userRef.set(patch, SetOptions(merge: true));
      }
      startGoldSync(uid);
    } catch (_) {
      AppGoldStore.instance.setGold(0);
    }
  }

  void startGoldSync(String? uid) {
    _goldSub?.cancel();
    _goldSub = null;
    if (uid == null || uid.isEmpty) {
      AppGoldStore.instance.reset();
      return;
    }

    _goldSub = _users.doc(uid).snapshots().listen((snapshot) {
      final rawGold = snapshot.data()?['gold'];
      final double gold = rawGold is num ? rawGold.toDouble() : 0;
      AppGoldStore.instance.setGold(gold);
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
    await persistCurrentUserGold();
    return amount;
  }

  Future<bool> spendGold(double amount) async {
    if (amount <= 0) return true;
    final success = AppGoldStore.instance.spendGold(amount);
    if (!success) return false;
    await persistCurrentUserGold();
    return true;
  }

  Future<void> persistCurrentUserGold() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;
    final currentEmail = FirebaseAuth.instance.currentUser?.email;

    try {
      await _users.doc(uid).set({
        'uid': uid,
        'email': currentEmail,
        'gold': AppGoldStore.instance.preciseGold,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {
      // Keep local gold even when persistence fails temporarily.
    }
  }
}
