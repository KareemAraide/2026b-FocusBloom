import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/history_service.dart';
import '../data/user_gold_service.dart';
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

  Future<void> _grantVariantOwnership({
    required String uid,
    required String avatarId,
    required AvatarVisualState state,
    required String variant,
    String? packId,
  }) async {
    await _upsertAvatarDocWithMergedVariants(
      uid: uid,
      avatarId: avatarId,
      extraState: state,
      extraVariant: variant,
      extraPackId: packId,
    );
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

    final inventory = await getCurrentInventory();
    if (inventory.ownsAvatar(avatarId)) {
      return const ShopPurchaseResult(
        ShopPurchaseStatus.alreadyOwned,
        message: 'You already own this avatar.',
      );
    }

    var paid = false;
    if (avatarItem.price > 0) {
      paid = await UserGoldService.instance.spendGold(avatarItem.price);
      if (!paid) {
        return const ShopPurchaseResult(
          ShopPurchaseStatus.insufficientGold,
          message: 'Not enough gold.',
        );
      }
    }

    try {
      await _grantAvatarOwnership(uid, avatarId);
    } on FirebaseException catch (e) {
      if (paid && avatarItem.price > 0) {
        await UserGoldService.instance.addGold(avatarItem.price);
      }
      return ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: _friendlyPurchaseError(
          e,
          fallback: 'Could not complete avatar purchase.',
        ),
      );
    } catch (_) {
      if (paid && avatarItem.price > 0) {
        await UserGoldService.instance.addGold(avatarItem.price);
      }
      return const ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: 'Could not complete avatar purchase.',
      );
    }

    final refreshed = await getCurrentInventory();
    if (!refreshed.ownsAvatar(avatarItem.id)) {
      if (paid && avatarItem.price > 0) {
        await UserGoldService.instance.addGold(avatarItem.price);
      }
      return const ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: 'Purchase did not persist. Please try again.',
      );
    }

    if (avatarItem.price > 0) {
      final newBalance = AppGoldStore.instance.preciseGold;
      final previousBalance = (newBalance + avatarItem.price).toDouble();
      await HistoryService.instance.logShopPurchase(
        itemName: avatarItem.name,
        amountSpent: avatarItem.price,
        previousBalance: previousBalance,
        newBalance: newBalance,
        extra: <String, dynamic>{
          'itemType': 'avatar',
          'avatarId': avatarItem.id,
        },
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

    var paid = false;
    if (packItem.price > 0) {
      paid = await UserGoldService.instance.spendGold(packItem.price);
      if (!paid) {
        return const ShopPurchaseResult(
          ShopPurchaseStatus.insufficientGold,
          message: 'Not enough gold.',
        );
      }
    }

    try {
      await _grantVariantOwnership(
        uid: uid,
        avatarId: packItem.avatarId,
        state: packItem.state,
        variant: packItem.variant,
        packId: packItem.id,
      );
    } on FirebaseException catch (e) {
      if (paid && packItem.price > 0) {
        await UserGoldService.instance.addGold(packItem.price);
      }
      return ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: _friendlyPurchaseError(
          e,
          fallback: 'Could not complete state pack purchase.',
        ),
      );
    } catch (_) {
      if (paid && packItem.price > 0) {
        await UserGoldService.instance.addGold(packItem.price);
      }
      return const ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: 'Could not complete state pack purchase.',
      );
    }

    final refreshed = await getCurrentInventory();
    if (!refreshed.ownsPack(packItem.id)) {
      if (paid && packItem.price > 0) {
        await UserGoldService.instance.addGold(packItem.price);
      }
      return const ShopPurchaseResult(
        ShopPurchaseStatus.error,
        message: 'Purchase did not persist. Please try again.',
      );
    }

    if (packItem.price > 0) {
      final newBalance = AppGoldStore.instance.preciseGold;
      final previousBalance = (newBalance + packItem.price).toDouble();
      await HistoryService.instance.logShopPurchase(
        itemName: packItem.name,
        amountSpent: packItem.price,
        previousBalance: previousBalance,
        newBalance: newBalance,
        extra: <String, dynamic>{
          'itemType': 'state_pack',
          'avatarId': packItem.avatarId,
          'state': packItem.state.name,
          'variant': packItem.variant,
        },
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
