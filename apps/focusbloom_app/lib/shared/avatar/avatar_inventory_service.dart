import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/history_service.dart';
import '../data/user_gold_service.dart';
import '../state/app_connectivity_store.dart';
import '../state/app_gold_store.dart';
import 'avatar_asset_catalog.dart';
import 'avatar_shop_catalog.dart';

class AvatarInventory {
  AvatarInventory({required this.ownedSkinPackageIds});

  static AvatarInventory get defaults => AvatarInventory(
    ownedSkinPackageIds: <String>{AvatarAssetCatalog.defaultSkinPackageId},
  );

  final Set<String> ownedSkinPackageIds;

  bool ownsSkinPackage(String skinPackageId) {
    final normalized = AvatarAssetCatalog.normalizedSkinPackageId(
      skinPackageId,
    );
    return ownedSkinPackageIds.contains(normalized);
  }
}

enum ShopPurchaseStatus {
  success,
  offline,
  alreadyOwned,
  insufficientGold,
  itemNotFound,
  error,
}

class ShopPurchaseResult {
  const ShopPurchaseResult(this.status, {this.message});

  final ShopPurchaseStatus status;
  final String? message;
}

class _PurchaseTransactionResult {
  const _PurchaseTransactionResult({
    required this.status,
    required this.previousBalance,
    required this.newBalance,
  });

  final ShopPurchaseStatus status;
  final double previousBalance;
  final double newBalance;
}

class AvatarInventoryService {
  AvatarInventoryService._();

  static final AvatarInventoryService instance = AvatarInventoryService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  Set<String> _ownedSkinPackageIdsFromData(Map<String, dynamic>? data) {
    final ownedSkinPackageIds = <String>{};
    final rawIds = data?['ownedSkinPackageIds'];
    if (rawIds is List) {
      for (final raw in rawIds) {
        final id = raw is String ? raw.trim() : '';
        if (id.isEmpty || !AvatarAssetCatalog.hasSkinPackage(id)) continue;
        ownedSkinPackageIds.add(AvatarAssetCatalog.normalizedSkinPackageId(id));
      }
    }
    ownedSkinPackageIds.add(AvatarAssetCatalog.defaultSkinPackageId);
    return ownedSkinPackageIds;
  }

  AvatarInventory _inventoryFromUserData(Map<String, dynamic>? data) {
    return AvatarInventory(
      ownedSkinPackageIds: _ownedSkinPackageIdsFromData(data),
    );
  }

  double _goldFromUserDoc(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final rawGold = snapshot.data()?['gold'];
    return rawGold is num ? rawGold.toDouble() : 0.0;
  }

  Future<void> ensureDefaultsForCurrentUser() async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return;

    final currentEmail = FirebaseAuth.instance.currentUser?.email;
    await _users.doc(uid).set({
      'uid': uid,
      'email': ?currentEmail,
      'ownedSkinPackageIds': FieldValue.arrayUnion([
        AvatarAssetCatalog.defaultSkinPackageId,
      ]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Stream<AvatarInventory> watchInventory() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<AvatarInventory>.value(AvatarInventory.defaults);
    }

    return _users.doc(uid).snapshots().map((snapshot) {
      return _inventoryFromUserData(snapshot.data());
    });
  }

  Future<AvatarInventory> getCurrentInventory() async {
    await ensureDefaultsForCurrentUser();
    final uid = _uid;
    if (uid == null || uid.isEmpty) return AvatarInventory.defaults;

    final snapshot = await _users.doc(uid).get();
    return _inventoryFromUserData(snapshot.data());
  }

  Future<ShopPurchaseResult> buySkinPackage(String skinPackageId) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: 'You are not signed in.',
      );
    }

    final packageId = AvatarAssetCatalog.normalizedSkinPackageId(skinPackageId);
    final skinPackage = AvatarShopCatalog.skinPackageById(packageId);
    if (skinPackage == null) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.itemNotFound,
        message: 'Skin package was not found.',
      );
    }

    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.offline,
        message: 'Shop purchases require an internet connection.',
      );
    }

    try {
      final currentEmail = FirebaseAuth.instance.currentUser?.email;
      final transactionResult = await FirebaseFirestore.instance
          .runTransaction<_PurchaseTransactionResult>((transaction) async {
            final userRef = _users.doc(uid);
            final userSnapshot = await transaction.get(userRef);
            final userData = userSnapshot.data();
            final ownedSkinPackageIds = _ownedSkinPackageIdsFromData(userData);
            final previousBalance = _goldFromUserDoc(userSnapshot);

            if (ownedSkinPackageIds.contains(packageId)) {
              return _PurchaseTransactionResult(
                status: ShopPurchaseStatus.alreadyOwned,
                previousBalance: previousBalance,
                newBalance: previousBalance,
              );
            }
            if (previousBalance + 1e-9 < skinPackage.price) {
              return _PurchaseTransactionResult(
                status: ShopPurchaseStatus.insufficientGold,
                previousBalance: previousBalance,
                newBalance: previousBalance,
              );
            }

            final nextBalance = previousBalance - skinPackage.price;
            final nextOwnedSkinPackageIds = ownedSkinPackageIds.toList()
              ..add(packageId)
              ..sort();

            transaction.set(userRef, {
              'uid': uid,
              'email': currentEmail,
              'gold': nextBalance,
              'ownedSkinPackageIds': nextOwnedSkinPackageIds,
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));

            return _PurchaseTransactionResult(
              status: ShopPurchaseStatus.success,
              previousBalance: previousBalance,
              newBalance: nextBalance,
            );
          });

      if (transactionResult.status != ShopPurchaseStatus.success) {
        return ShopPurchaseResult(
          transactionResult.status,
          message: transactionResult.status == ShopPurchaseStatus.alreadyOwned
              ? 'You already own this skin package.'
              : 'Not enough gold.',
        );
      }

      AppGoldStore.instance.setGold(transactionResult.newBalance);
      await UserGoldService.instance.refreshCurrentUserGold();
      if (skinPackage.price > 0) {
        await HistoryService.instance.logShopPurchase(
          itemName: skinPackage.name,
          amountSpent: skinPackage.price,
          previousBalance: transactionResult.previousBalance,
          newBalance: transactionResult.newBalance,
          extra: <String, dynamic>{
            'itemType': 'skin_package',
            'skinPackageId': skinPackage.id,
          },
        );
      }
    } on FirebaseException catch (e) {
      return ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: _friendlyPurchaseError(
          e,
          fallback: 'Could not complete skin package purchase.',
        ),
      );
    } catch (_) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: 'Could not complete skin package purchase.',
      );
    }

    return ShopPurchaseResult(
      ShopPurchaseStatus.success,
      message: skinPackage.price <= 0
          ? 'Skin package unlocked.'
          : 'Purchased ${skinPackage.name} for ${skinPackage.price.toStringAsFixed(0)} gold.',
    );
  }

  String _friendlyPurchaseError(
    FirebaseException e, {
    required String fallback,
  }) {
    if (e.code == 'permission-denied') {
      return 'Shop permissions are blocked in Firestore rules.';
    }
    return fallback;
  }
}
