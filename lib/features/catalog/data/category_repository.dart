import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import '../domain/category.dart';

/// Abstraction for fetching rental product categories from Firestore.
abstract class CategoryRepository {
  Future<List<CategoryItem>> getCategories();
  Stream<List<CategoryItem>> watchCategories();
}

/// Live Firestore-backed category repository with offline cache support.
class FirestoreCategoryRepository implements CategoryRepository {
  FirestoreCategoryRepository([FirebaseFirestore? firestore])
      : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Future<List<CategoryItem>> getCategories() async {
    if (Firebase.apps.isEmpty) return const [];
    final snap = await _db
        .collection('categories')
        .where('status', isEqualTo: 'active')
        .get();
    final items = [
      for (var i = 0; i < snap.docs.length; i++)
        CategoryItem.fromFirestore(
          snap.docs[i].id,
          snap.docs[i].data(),
          index: i,
        ),
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return items;
  }

  @override
  Stream<List<CategoryItem>> watchCategories() {
    if (Firebase.apps.isEmpty) return Stream.value(const []);
    return _db
        .collection('categories')
        .where('status', isEqualTo: 'active')
        .snapshots()
        .map((snap) {
      final items = [
        for (var i = 0; i < snap.docs.length; i++)
          CategoryItem.fromFirestore(
            snap.docs[i].id,
            snap.docs[i].data(),
            index: i,
          ),
      ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      return items;
    });
  }
}
