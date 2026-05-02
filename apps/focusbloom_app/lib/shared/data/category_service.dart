import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/task_category.dart';

class CategoryService {
  CategoryService._();

  static final CategoryService instance = CategoryService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> _categoriesForUser(String uid) {
    return _users.doc(uid).collection('categories');
  }

  CollectionReference<Map<String, dynamic>> _tasksForUser(String uid) {
    return _users.doc(uid).collection('tasks');
  }

  Future<void> ensureDefaultCategory() async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    final categoriesRef = _categoriesForUser(uid);
    final existing = await categoriesRef.limit(1).get();
    if (existing.docs.isNotEmpty) return;
    final now = FieldValue.serverTimestamp();
    await categoriesRef.doc(kDefaultCategoryId).set({
      'name': kDefaultCategoryName,
      'nameLower': kDefaultCategoryName.toLowerCase(),
      'createdAt': now,
      'updatedAt': now,
    }, SetOptions(merge: true));
  }

  Stream<List<TaskCategory>> watchCategories() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<List<TaskCategory>>.value(const <TaskCategory>[]);
    }

    return _categoriesForUser(uid).orderBy('nameLower').snapshots().map((
      snapshot,
    ) {
      final categories = snapshot.docs
          .map(TaskCategory.fromDoc)
          .toList(growable: true);
      categories.sort((a, b) {
        if (a.isDefault && !b.isDefault) return -1;
        if (!a.isDefault && b.isDefault) return 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      return categories;
    });
  }

  Future<TaskCategory> createCategory(String rawName) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    final name = rawName.trim();
    if (name.isEmpty) {
      throw StateError('Category name cannot be empty.');
    }
    await ensureDefaultCategory();
    final now = FieldValue.serverTimestamp();
    final doc = await _categoriesForUser(uid).add({
      'name': name,
      'nameLower': name.toLowerCase(),
      'createdAt': now,
      'updatedAt': now,
    });
    return TaskCategory(id: doc.id, name: name);
  }

  Future<void> renameCategory({
    required String categoryId,
    required String rawName,
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    final name = rawName.trim();
    if (name.isEmpty) {
      throw StateError('Category name cannot be empty.');
    }
    await _categoriesForUser(uid).doc(categoryId).set({
      'name': name,
      'nameLower': name.toLowerCase(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deleteCategory(String categoryId) async {
    await deleteCategoryWithAction(
      categoryId: categoryId,
      deleteTasksInCategory: false,
      migrateToCategoryId: kDefaultCategoryId,
    );
  }

  Future<void> deleteCategoryWithAction({
    required String categoryId,
    required bool deleteTasksInCategory,
    String? migrateToCategoryId,
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }

    await ensureDefaultCategory();
    final categoriesRef = _categoriesForUser(uid);
    final categoriesSnapshot = await categoriesRef.get();
    if (categoriesSnapshot.docs.length <= 1) {
      throw StateError('At least one category is required.');
    }

    final remainingCategoryIds = categoriesSnapshot.docs
        .map((doc) => doc.id)
        .where((id) => id != categoryId)
        .toSet();
    if (remainingCategoryIds.isEmpty) {
      throw StateError('At least one category is required.');
    }

    if (!deleteTasksInCategory) {
      final target = migrateToCategoryId?.trim() ?? '';
      if (target.isEmpty) {
        throw StateError('Select a category to migrate tasks to.');
      }
      if (!remainingCategoryIds.contains(target)) {
        throw StateError('Selected target category is invalid.');
      }
    }

    final tasksSnapshot = await _tasksForUser(uid)
        .where('categoryId', isEqualTo: categoryId)
        .get();
    final batch = FirebaseFirestore.instance.batch();
    for (final doc in tasksSnapshot.docs) {
      if (deleteTasksInCategory) {
        batch.delete(doc.reference);
      } else {
        batch.set(doc.reference, {
          'categoryId': migrateToCategoryId,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    }
    batch.delete(categoriesRef.doc(categoryId));
    await batch.commit();
  }

  Future<String> ensureCategoryForTask({String? preferredId}) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }

    final categoriesRef = _categoriesForUser(uid);
    final categoriesSnapshot = await categoriesRef.get();
    if (categoriesSnapshot.docs.isEmpty) {
      await ensureDefaultCategory();
      return kDefaultCategoryId;
    }

    final availableIds = categoriesSnapshot.docs.map((doc) => doc.id).toList(
      growable: false,
    );
    final preferred = preferredId?.trim() ?? '';
    if (preferred.isNotEmpty && availableIds.contains(preferred)) {
      return preferred;
    }
    if (availableIds.contains(kDefaultCategoryId)) {
      return kDefaultCategoryId;
    }
    return availableIds.first;
  }
}
