import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import '../../../core/services/firestore_quota_guard.dart';
import '../domain/category.dart';

/// Abstraction for fetching rental product categories from Firestore.
abstract class CategoryRepository {
  Future<List<CategoryItem>> getCategories({bool forceRefresh = false});
  Stream<List<CategoryItem>> watchCategories();
}

/// Live Firestore-backed category repository with TTL caching & offline quota fallback.
class FirestoreCategoryRepository implements CategoryRepository {
  FirestoreCategoryRepository([FirebaseFirestore? firestore])
      : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  static const String cacheKey = 'categories_active';

  static List<CategoryItem> _mapCategories(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) {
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
  Future<List<CategoryItem>> getCategories({bool forceRefresh = false}) async {
    if (Firebase.apps.isEmpty) return const [];
    return FirestoreQuotaGuard.getCollectionCached<CategoryItem>(
      cacheKey: cacheKey,
      ttl: FirestoreCacheTtl.categories,
      query: _db.collection('categories').where('status', isEqualTo: 'active'),
      mapSnapshot: _mapCategories,
      forceRefresh: forceRefresh,
    );
  }

  @override
  Stream<List<CategoryItem>> watchCategories() {
    if (Firebase.apps.isEmpty) return Stream.value(const []);
    // Use cache-first one-shot fetch instead of a perpetual realtime listener
    // to conserve Spark free-tier Firestore reads (manual pull-to-refresh invalidates cache).
    return Stream.fromFuture(getCategories());
  }
}
