import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/history_service.dart';
import '../data/user_gold_service.dart';
import '../state/app_connectivity_store.dart';
import '../state/app_gold_store.dart';
import 'avatar_asset_catalog.dart';
import 'avatar_shop_catalog.dart';

class AvatarInventory {
  AvatarInventory({
    required this.ownedAvatarIds,
    required this.ownedVariantsByAvatar,
    required this.ownedPackIds,
  });

  static AvatarInventory get defaults => AvatarInventory(
    ownedAvatarIds: <String>{AvatarAssetCatalog.defaultAvatarId},
    ownedVariantsByAvatar: <String, Map<AvatarVisualState, Set<String>>>{
      AvatarAssetCatalog.defaultAvatarId: _defaultStateVariants(),
    },
    ownedPackIds: <String>{},
  );

  final Set<String> ownedAvatarIds;
  final Map<String, Map<AvatarVisualState, Set<String>>> ownedVariantsByAvatar;
  final Set<String> ownedPackIds;

  static Map<AvatarVisualState, Set<String>> _defaultStateVariants() {
    return <AvatarVisualState, Set<String>>{
      AvatarVisualState.idle: <String>{AvatarAssetCatalog.defaultVariant},
      AvatarVisualState.focused: <String>{AvatarAssetCatalog.defaultVariant},
      AvatarVisualState.celebrating: <String>{
        AvatarAssetCatalog.defaultVariant,
      },
    };
  }

  bool ownsAvatar(String avatarId) => ownedAvatarIds.contains(avatarId);

  Set<String> variantsForState({
    required String avatarId,
    required AvatarVisualState state,
  }) {
    final stateMap = ownedVariantsByAvatar[avatarId];
    if (stateMap == null) return <String>{AvatarAssetCatalog.defaultVariant};
    final variants = stateMap[state];
    if (variants == null || variants.isEmpty) {
      return <String>{AvatarAssetCatalog.defaultVariant};
    }
    return variants;
  }

  bool ownsVariant({
    required String avatarId,
    required AvatarVisualState state,
    required String variant,
  }) {
    return variantsForState(avatarId: avatarId, state: state).contains(variant);
  }

  bool ownsPack(String packId) {
    if (ownedPackIds.contains(packId)) return true;
    final pack = AvatarShopCatalog.packById(packId);
    if (pack == null) return false;
    return ownsVariant(
      avatarId: pack.avatarId,
      state: pack.state,
      variant: pack.variant,
    );
  }
}

enum ShopPurchaseStatus {
  success,
  offline,
  alreadyOwned,
  insufficientGold,
  requiresBaseAvatar,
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

  CollectionReference<Map<String, dynamic>> _avatarsCol(String uid) {
    return _users.doc(uid).collection('avatars');
  }

  DocumentReference<Map<String, dynamic>> _avatarDoc(
    String uid,
    String avatarId,
  ) {
    return _avatarsCol(uid).doc(avatarId);
  }

  String _stateKey(AvatarVisualState state) {
    return switch (state) {
      AvatarVisualState.idle => 'idle',
      AvatarVisualState.focused => 'focused',
      AvatarVisualState.celebrating => 'celebrating',
    };
  }

  AvatarVisualState? _stateFromKey(String key) {
    switch (key) {
      case 'idle':
        return AvatarVisualState.idle;
      case 'focused':
        return AvatarVisualState.focused;
      case 'celebrating':
        return AvatarVisualState.celebrating;
      default:
        return null;
    }
  }

  Map<String, List<String>> _serializeVariantsForFirestore(
    Map<AvatarVisualState, Set<String>> variants,
  ) {
    final idle =
        variants[AvatarVisualState.idle]?.toList(growable: false) ??
        <String>[AvatarAssetCatalog.defaultVariant];
    final focused =
        variants[AvatarVisualState.focused]?.toList(growable: false) ??
        <String>[AvatarAssetCatalog.defaultVariant];
    final celebrating =
        variants[AvatarVisualState.celebrating]?.toList(growable: false) ??
        <String>[AvatarAssetCatalog.defaultVariant];
    idle.sort();
    focused.sort();
    celebrating.sort();
    return <String, List<String>>{
      'idle': idle,
      'focused': focused,
      'celebrating': celebrating,
    };
  }

  Map<AvatarVisualState, Set<String>> _withDefaults(
    Map<AvatarVisualState, Set<String>> variants,
  ) {
    final result = <AvatarVisualState, Set<String>>{
      AvatarVisualState.idle: Set<String>.from(
        variants[AvatarVisualState.idle] ?? const <String>[],
      ),
      AvatarVisualState.focused: Set<String>.from(
        variants[AvatarVisualState.focused] ?? const <String>[],
      ),
      AvatarVisualState.celebrating: Set<String>.from(
        variants[AvatarVisualState.celebrating] ?? const <String>[],
      ),
    };
    result[AvatarVisualState.idle]!.add(AvatarAssetCatalog.defaultVariant);
    result[AvatarVisualState.focused]!.add(AvatarAssetCatalog.defaultVariant);
    result[AvatarVisualState.celebrating]!.add(
      AvatarAssetCatalog.defaultVariant,
    );
    return result;
  }

  Future<void> _upsertAvatarDocWithMergedVariants({
    required String uid,
    required String avatarId,
    AvatarVisualState? extraState,
    String? extraVariant,
    String? extraPackId,
  }) async {
    final docRef = _avatarDoc(uid, avatarId);
    final existing = await docRef.get();
    final current = existing.data() ?? <String, dynamic>{};
    final merged = _withDefaults(_parseVariantsMapFromDoc(current));
    if (extraState != null && extraVariant != null && extraVariant.isNotEmpty) {
      merged[extraState]!.add(extraVariant);
    }

    final payload = <String, dynamic>{
      'owned': true,
      'updatedAt': FieldValue.serverTimestamp(),
      if (!existing.exists) 'createdAt': FieldValue.serverTimestamp(),
      'variants': _serializeVariantsForFirestore(merged),
      if (extraPackId != null && extraPackId.trim().isNotEmpty)
        'ownedPackIds': FieldValue.arrayUnion(<String>[extraPackId.trim()]),
    };

    await docRef.set(payload, SetOptions(merge: true));
  }

  Future<void> _grantAvatarOwnership(String uid, String avatarId) async {
    await _upsertAvatarDocWithMergedVariants(uid: uid, avatarId: avatarId);
  }

  bool _isOwnedAvatarDoc(Map<String, dynamic>? data) {
    if (data == null) return false;
    final ownedFlag = data['owned'];
    return ownedFlag is bool ? ownedFlag : true;
  }

  double _goldFromUserDoc(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final rawGold = snapshot.data()?['gold'];
    return rawGold is num ? rawGold.toDouble() : 0.0;
  }

  Map<AvatarVisualState, Set<String>> _parseVariantsMapFromDoc(
    Map<String, dynamic> rawDoc,
  ) {
    final parsed = <AvatarVisualState, Set<String>>{
      AvatarVisualState.idle: <String>{AvatarAssetCatalog.defaultVariant},
      AvatarVisualState.focused: <String>{AvatarAssetCatalog.defaultVariant},
      AvatarVisualState.celebrating: <String>{
        AvatarAssetCatalog.defaultVariant,
      },
    };

    final rawVariants = rawDoc['variants'];

    if (rawVariants is Map) {
      for (final entry in rawVariants.entries) {
        final key = entry.key is String ? entry.key as String : '';
        final state = _stateFromKey(key);
        if (state == null) continue;
        final rawList = entry.value;
        if (rawList is! List) continue;
        final variants = <String>{AvatarAssetCatalog.defaultVariant};
        for (final raw in rawList) {
          final variant = raw is String ? raw.trim() : '';
          if (variant.isEmpty) continue;
          variants.add(variant);
        }
        parsed[state] = variants;
      }
    }

    // Backward compatibility for docs written with flat dotted keys.
    for (final state in AvatarVisualState.values) {
      final rawList = rawDoc['variants.${_stateKey(state)}'];
      if (rawList is! List) continue;
      final variants = <String>{AvatarAssetCatalog.defaultVariant};
      for (final raw in rawList) {
        final variant = raw is String ? raw.trim() : '';
        if (variant.isEmpty) continue;
        variants.add(variant);
      }
      parsed[state] = variants;
    }

    return parsed;
  }

  AvatarInventory _inventoryFromAvatarDocs(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final ownedAvatarIds = <String>{};
    final ownedPackIds = <String>{};
    final ownedVariantsByAvatar =
        <String, Map<AvatarVisualState, Set<String>>>{};

    for (final doc in docs) {
      final avatarId = doc.id.trim();
      if (avatarId.isEmpty) continue;

      final data = doc.data();
      final ownedFlag = data['owned'];
      final isOwned = ownedFlag is bool ? ownedFlag : true;
      if (!isOwned) continue;

      ownedAvatarIds.add(avatarId);
      ownedVariantsByAvatar[avatarId] = _parseVariantsMapFromDoc(data);

      final rawPackIds = data['ownedPackIds'];
      if (rawPackIds is List) {
        for (final raw in rawPackIds) {
          final packId = raw is String ? raw.trim() : '';
          if (packId.isEmpty) continue;
          ownedPackIds.add(packId);
        }
      }
    }

    if (ownedAvatarIds.isEmpty) return AvatarInventory.defaults;

    return AvatarInventory(
      ownedAvatarIds: ownedAvatarIds,
      ownedVariantsByAvatar: ownedVariantsByAvatar,
      ownedPackIds: ownedPackIds,
    );
  }

  Future<void> ensureDefaultsForCurrentUser() async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return;

    await _grantAvatarOwnership(uid, AvatarAssetCatalog.defaultAvatarId);
  }

  Stream<AvatarInventory> watchInventory() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<AvatarInventory>.value(AvatarInventory.defaults);
    }

    return _avatarsCol(uid).snapshots().map((snapshot) {
      return _inventoryFromAvatarDocs(snapshot.docs);
    });
  }

  Future<AvatarInventory> getCurrentInventory() async {
    await ensureDefaultsForCurrentUser();
    final uid = _uid;
    if (uid == null || uid.isEmpty) return AvatarInventory.defaults;

    final query = await _avatarsCol(uid).get();
    return _inventoryFromAvatarDocs(query.docs);
  }

  Future<ShopPurchaseResult> buyAvatar(String avatarId) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: 'You are not signed in.',
      );
    }

    final avatarItem = AvatarShopCatalog.avatarById(avatarId);
    if (avatarItem == null) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.itemNotFound,
        message: 'Avatar was not found.',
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
            final avatarRef = _avatarDoc(uid, avatarId);
            final userSnapshot = await transaction.get(userRef);
            final avatarSnapshot = await transaction.get(avatarRef);
            final avatarData = avatarSnapshot.data();
            final previousBalance = _goldFromUserDoc(userSnapshot);

            if (_isOwnedAvatarDoc(avatarData)) {
              return _PurchaseTransactionResult(
                status: ShopPurchaseStatus.alreadyOwned,
                previousBalance: previousBalance,
                newBalance: previousBalance,
              );
            }
            if (previousBalance + 1e-9 < avatarItem.price) {
              return _PurchaseTransactionResult(
                status: ShopPurchaseStatus.insufficientGold,
                previousBalance: previousBalance,
                newBalance: previousBalance,
              );
            }

            final nextBalance = previousBalance - avatarItem.price;
            transaction.set(userRef, {
              'uid': uid,
              'email': currentEmail,
              'gold': nextBalance,
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
            transaction.set(avatarRef, {
              'owned': true,
              'updatedAt': FieldValue.serverTimestamp(),
              if (!avatarSnapshot.exists)
                'createdAt': FieldValue.serverTimestamp(),
              'variants': _serializeVariantsForFirestore(
                AvatarInventory._defaultStateVariants(),
              ),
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
              ? 'You already own this avatar.'
              : 'Not enough gold.',
        );
      }

      AppGoldStore.instance.setGold(transactionResult.newBalance);
      await UserGoldService.instance.refreshCurrentUserGold();
      if (avatarItem.price > 0) {
        await HistoryService.instance.logShopPurchase(
          itemName: avatarItem.name,
          amountSpent: avatarItem.price,
          previousBalance: transactionResult.previousBalance,
          newBalance: transactionResult.newBalance,
          extra: <String, dynamic>{
            'itemType': 'avatar',
            'avatarId': avatarItem.id,
          },
        );
      }
    } on FirebaseException catch (e) {
      return ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: _friendlyPurchaseError(
          e,
          fallback: 'Could not complete avatar purchase.',
        ),
      );
    } catch (_) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: 'Could not complete avatar purchase.',
      );
    }

    return ShopPurchaseResult(
      ShopPurchaseStatus.success,
      message: avatarItem.price <= 0
          ? 'Avatar unlocked.'
          : 'Purchased ${avatarItem.name} for ${avatarItem.price.toStringAsFixed(0)} gold.',
    );
  }

  Future<ShopPurchaseResult> buyStatePack(String packId) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: 'You are not signed in.',
      );
    }

    final packItem = AvatarShopCatalog.packById(packId);
    if (packItem == null) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.itemNotFound,
        message: 'State pack was not found.',
      );
    }

    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.offline,
        message: 'Shop purchases require an internet connection.',
      );
    }

    final inventory = await getCurrentInventory();
    if (inventory.ownsPack(packId)) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.alreadyOwned,
        message: 'You already own this state pack.',
      );
    }

    if (!inventory.ownsAvatar(packItem.avatarId)) {
      return ShopPurchaseResult(
        ShopPurchaseStatus.requiresBaseAvatar,
        message:
            'You need ${AvatarShopCatalog.avatarName(packItem.avatarId)} first.',
      );
    }

    try {
      final currentEmail = FirebaseAuth.instance.currentUser?.email;
      final transactionResult = await FirebaseFirestore.instance
          .runTransaction<_PurchaseTransactionResult>((transaction) async {
            final userRef = _users.doc(uid);
            final avatarRef = _avatarDoc(uid, packItem.avatarId);
            final userSnapshot = await transaction.get(userRef);
            final avatarSnapshot = await transaction.get(avatarRef);
            final avatarData = avatarSnapshot.data();
            final previousBalance = _goldFromUserDoc(userSnapshot);

            if (!_isOwnedAvatarDoc(avatarData)) {
              return _PurchaseTransactionResult(
                status: ShopPurchaseStatus.requiresBaseAvatar,
                previousBalance: previousBalance,
                newBalance: previousBalance,
              );
            }

            final merged = _withDefaults(
              _parseVariantsMapFromDoc(avatarData ?? <String, dynamic>{}),
            );
            final currentPackIds = <String>{};
            final rawPackIds = avatarData?['ownedPackIds'];
            if (rawPackIds is List) {
              for (final raw in rawPackIds) {
                final packId = raw is String ? raw.trim() : '';
                if (packId.isNotEmpty) currentPackIds.add(packId);
              }
            }

            final alreadyOwns =
                currentPackIds.contains(packItem.id) ||
                (merged[packItem.state]?.contains(packItem.variant) == true);
            if (alreadyOwns) {
              return _PurchaseTransactionResult(
                status: ShopPurchaseStatus.alreadyOwned,
                previousBalance: previousBalance,
                newBalance: previousBalance,
              );
            }

            if (previousBalance + 1e-9 < packItem.price) {
              return _PurchaseTransactionResult(
                status: ShopPurchaseStatus.insufficientGold,
                previousBalance: previousBalance,
                newBalance: previousBalance,
              );
            }

            merged[packItem.state]!.add(packItem.variant);
            final nextBalance = previousBalance - packItem.price;
            transaction.set(userRef, {
              'uid': uid,
              'email': currentEmail,
              'gold': nextBalance,
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
            transaction.set(avatarRef, {
              'owned': true,
              'updatedAt': FieldValue.serverTimestamp(),
              if (!avatarSnapshot.exists)
                'createdAt': FieldValue.serverTimestamp(),
              'variants': _serializeVariantsForFirestore(merged),
              'ownedPackIds': FieldValue.arrayUnion(<String>[packItem.id]),
            }, SetOptions(merge: true));

            return _PurchaseTransactionResult(
              status: ShopPurchaseStatus.success,
              previousBalance: previousBalance,
              newBalance: nextBalance,
            );
          });

      if (transactionResult.status != ShopPurchaseStatus.success) {
        final message = switch (transactionResult.status) {
          ShopPurchaseStatus.alreadyOwned => 'You already own this state pack.',
          ShopPurchaseStatus.requiresBaseAvatar =>
            'You need ${AvatarShopCatalog.avatarName(packItem.avatarId)} first.',
          ShopPurchaseStatus.insufficientGold => 'Not enough gold.',
          _ => 'Could not complete state pack purchase.',
        };
        return ShopPurchaseResult(transactionResult.status, message: message);
      }

      AppGoldStore.instance.setGold(transactionResult.newBalance);
      await UserGoldService.instance.refreshCurrentUserGold();
      if (packItem.price > 0) {
        await HistoryService.instance.logShopPurchase(
          itemName: packItem.name,
          amountSpent: packItem.price,
          previousBalance: transactionResult.previousBalance,
          newBalance: transactionResult.newBalance,
          extra: <String, dynamic>{
            'itemType': 'state_pack',
            'avatarId': packItem.avatarId,
            'state': packItem.state.name,
            'variant': packItem.variant,
          },
        );
      }
    } on FirebaseException catch (e) {
      return ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: _friendlyPurchaseError(
          e,
          fallback: 'Could not complete state pack purchase.',
        ),
      );
    } catch (_) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: 'Could not complete state pack purchase.',
      );
    }

    return ShopPurchaseResult(
      ShopPurchaseStatus.success,
      message:
          'Purchased ${packItem.name} for ${packItem.price.toStringAsFixed(0)} gold.',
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
