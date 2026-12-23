import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import '../domain/category.dart';
import '../domain/product.dart';
import 'category_repository.dart';

class PaginatedProductsResult {
  const PaginatedProductsResult({
    required this.items,
    required this.lastDocument,
    required this.hasMore,
  });

  final List<Product> items;
  final DocumentSnapshot<Map<String, dynamic>>? lastDocument;
  final bool hasMore;
}

/// Firestore catalog repository with realtime streams, prefix search & pagination.
abstract class CatalogRepository {
  Stream<List<CategoryItem>> watchCategories();
  Stream<List<BannerItem>> watchBanners();
  Stream<List<SaleCampaign>> watchActiveSales();
  Stream<List<Product>> watchProducts({int limit = 150});
  Stream<Product?> watchProductById(String id);
  Stream<List<ProductReview>> watchProductReviews(String productId);
  Future<PaginatedProductsResult> fetchProductsPage({
    int limit = 16,
    DocumentSnapshot<Map<String, dynamic>>? startAfterDoc,
    String? searchQuery,
    String? categoryName,
    bool sortByPriceAsc = false,
  });
}

class FirestoreCatalogRepository implements CatalogRepository {
  FirestoreCatalogRepository(this._categoryRepo, [FirebaseFirestore? firestore])
      : _firestore = firestore;

  final CategoryRepository _categoryRepo;
  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<CategoryItem>> watchCategories() => _categoryRepo.watchCategories();

  @override
  Stream<List<BannerItem>> watchBanners() {
    if (Firebase.apps.isEmpty) return Stream.value(const []);
    return _db
        .collection('banners')
        .where('active', isEqualTo: true)
        .limit(20)
        .snapshots()
        .map((snap) {
          final items = snap.docs
              .map((d) => BannerItem.fromFirestore(d.id, d.data()))
              .toList();
          items.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
          return items;
        });
  }

  @override
  Stream<List<SaleCampaign>> watchActiveSales() {
    if (Firebase.apps.isEmpty) return Stream.value(const []);
    return _db
        .collection('sales')
        .where('active', isEqualTo: true)
        .orderBy('endsAt', descending: true)
        .limit(25)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => SaleCampaign.fromFirestore(d.id, d.data()))
            .toList());
  }

  @override
  Stream<List<Product>> watchProducts({int limit = 150}) {
    if (Firebase.apps.isEmpty) return Stream.value(const []);
    return _db
        .collection('products')
        .where('status', isEqualTo: 'live')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => Product.fromFirestore(d.id, d.data()))
            .toList());
  }

  @override
  Stream<Product?> watchProductById(String id) {
    if (Firebase.apps.isEmpty) return Stream.value(null);
    return _db.collection('products').doc(id).snapshots().map((snap) {
      final data = snap.data();
      if (!snap.exists || data == null) return null;
      return Product.fromFirestore(snap.id, data);
    });
  }

  @override
  Stream<List<ProductReview>> watchProductReviews(String productId) {
    if (Firebase.apps.isEmpty) return Stream.value(const []);
    return _db
        .collection('reviews')
        .where('productId', isEqualTo: productId)
        .where('status', isEqualTo: 'published')
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots()
        .map((snap) => snap.docs
            .where((d) => d.data()['isDemo'] != true)
            .map((d) => ProductReview.fromFirestore(d.data()))
            .toList());
  }

  @override
  Future<PaginatedProductsResult> fetchProductsPage({
    int limit = 16,
    DocumentSnapshot<Map<String, dynamic>>? startAfterDoc,
    String? searchQuery,
    String? categoryName,
    bool sortByPriceAsc = false,
  }) async {
    if (Firebase.apps.isEmpty) {
      return const PaginatedProductsResult(
        items: [],
        lastDocument: null,
        hasMore: false,
      );
    }
    Query<Map<String, dynamic>> q =
        _db.collection('products').where('status', isEqualTo: 'live');

    final normalizedSearch =
        (searchQuery ?? '').trim().toLowerCase().split(RegExp(r'\s+')).firstOrNull ?? '';
    if (normalizedSearch.length >= 2) {
      q = q.where('searchKeywords', arrayContains: normalizedSearch);
    }

    if (sortByPriceAsc && normalizedSearch.length < 2) {
      q = q.orderBy('pricePerDay', descending: false);
    } else {
      q = q.orderBy('createdAt', descending: true);
    }

    if (startAfterDoc != null) {
      q = q.startAfterDocument(startAfterDoc);
    }

    final snap = await q.limit(limit).get();
    final items = snap.docs
        .map((d) => Product.fromFirestore(d.id, d.data()))
        .where((p) {
      if (categoryName != null &&
          categoryName.isNotEmpty &&
          categoryName.toLowerCase() != 'all') {
        return p.category.toLowerCase() == categoryName.toLowerCase();
      }
      return true;
    }).toList();

    return PaginatedProductsResult(
      items: items,
      lastDocument: snap.docs.isEmpty ? startAfterDoc : snap.docs.last,
      hasMore: snap.docs.length == limit,
    );
  }
}
