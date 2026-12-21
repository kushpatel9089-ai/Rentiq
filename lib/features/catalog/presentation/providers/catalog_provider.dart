import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/catalog_repository.dart';
import '../../data/category_repository.dart';
import '../../domain/category.dart';
import '../../domain/product.dart';

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return FirestoreCategoryRepository();
});

final providerCategoryOptionsProvider =
    StreamProvider<List<CategoryItem>>((ref) {
  return ref.read(categoryRepositoryProvider).watchCategories();
});

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return FirestoreCatalogRepository(ref.read(categoryRepositoryProvider));
});

final categoriesProvider = StreamProvider<List<CategoryItem>>((ref) {
  return ref.read(catalogRepositoryProvider).watchCategories();
});

final bannersProvider = StreamProvider<List<BannerItem>>((ref) {
  return ref.read(catalogRepositoryProvider).watchBanners();
});

final activeSalesProvider = StreamProvider<List<SaleCampaign>>((ref) {
  return ref.read(catalogRepositoryProvider).watchActiveSales();
});

final productsProvider = StreamProvider<List<Product>>((ref) {
  return ref.read(catalogRepositoryProvider).watchProducts(limit: 40);
});

final productByIdProvider =
    StreamProvider.family<Product?, String>((ref, productId) {
  return ref.read(catalogRepositoryProvider).watchProductById(productId);
});

final productReviewsProvider =
    StreamProvider.family<List<ProductReview>, String>((ref, productId) {
  return ref.read(catalogRepositoryProvider).watchProductReviews(productId);
});

/// Selected city shown in the Home location pill & city picker bottom sheet.
class SelectedCityNotifier extends Notifier<String> {
  @override
  String build() => 'Bengaluru';

  void setCity(String city) {
    final trimmed = city.trim();
    if (trimmed.isNotEmpty) {
      state = trimmed;
    }
  }
}

final selectedCityProvider = NotifierProvider<SelectedCityNotifier, String>(
  SelectedCityNotifier.new,
);

/// Selected rental date range driving live prices on Home Trending Items cards.
class SelectedHomeDateRangeNotifier extends Notifier<DateTimeRange?> {
  @override
  DateTimeRange? build() => null;

  void setRange(DateTimeRange? range) => state = range;
}

final selectedHomeDateRangeProvider =
    NotifierProvider<SelectedHomeDateRangeNotifier, DateTimeRange?>(
  SelectedHomeDateRangeNotifier.new,
);

/// Top published reviews across the catalog for the Home reviews carousel.
/// Sorted client-side to avoid requiring an extra composite index.
final topReviewsProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  if (Firebase.apps.isEmpty) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('reviews')
      .where('status', isEqualTo: 'published')
      .limit(20)
      .snapshots()
      .map((snap) {
    final list = snap.docs
        .map((d) => <String, dynamic>{...d.data(), 'id': d.id})
        .toList();
    list.sort((a, b) {
      final ra = (a['rating'] as num?)?.toDouble() ?? 0;
      final rb = (b['rating'] as num?)?.toDouble() ?? 0;
      if (rb != ra) return rb.compareTo(ra);
      return (b['createdAt']?.toString() ?? '')
          .compareTo(a['createdAt']?.toString() ?? '');
    });
    return list.take(10).toList();
  });
});

final saleProductsProvider = Provider<List<Product>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  final sales = ref.watch(activeSalesProvider).value ?? const [];
  final campaignProductIds = {
    for (final s in sales.where((s) => s.type == 'flash_sale'))
      ...s.productIds,
  };
  return products
      .where((p) => p.isFlashSale || campaignProductIds.contains(p.id))
      .toList();
});

final topValueDealsProvider = Provider<List<Product>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  final sales = ref.watch(activeSalesProvider).value ?? const [];
  final dealProductIds = {
    for (final s in sales.where((s) => s.type == 'top_value')) ...s.productIds,
  };
  return products
      .where((p) => p.isTopValueDeal || dealProductIds.contains(p.id))
      .toList();
});

final popularRentalsProvider = Provider<List<Product>>((ref) {
  final products = ref.watch(productsProvider).value ?? const [];
  final sorted = [...products]
    ..sort((a, b) {
      final countCmp = b.bookingCount.compareTo(a.bookingCount);
      return countCmp != 0 ? countCmp : b.rating.compareTo(a.rating);
    });
  return sorted;
});

/// Per-user realtime Firestore wishlist synced across all screens.
class WishlistNotifier extends Notifier<Set<String>> {
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;

  @override
  Set<String> build() {
    final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
    unawaited(_sub?.cancel());
    if (uid.isNotEmpty && Firebase.apps.isNotEmpty) {
      _sub = FirebaseFirestore.instance
          .collection('wishlists')
          .doc(uid)
          .snapshots()
          .listen((snap) {
        final ids = List<String>.from(snap.data()?['productIds'] ?? const []);
        state = ids.toSet();
      });
    }
    ref.onDispose(() {
      unawaited(_sub?.cancel());
    });
    return {};
  }

  bool toggle(String productId) {
    final next = Set<String>.from(state);
    final bool added;
    if (next.contains(productId)) {
      next.remove(productId);
      added = false;
    } else {
      next.add(productId);
      added = true;
    }
    state = next;

    final uid = ref.read(authProvider).currentUser.id;
    if (uid.isNotEmpty && Firebase.apps.isNotEmpty) {
      unawaited(
        FirebaseFirestore.instance.collection('wishlists').doc(uid).set(
          {
            'uid': uid,
            'productIds': next.toList(),
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          },
          SetOptions(merge: true),
        ),
      );
    }
    return added;
  }

  bool contains(String productId) => state.contains(productId);
}

final wishlistProvider = NotifierProvider<WishlistNotifier, Set<String>>(
  WishlistNotifier.new,
);

class SearchFilterState {
  const SearchFilterState({
    this.query = '',
    this.selectedCategory = 'All',
    this.sortByPriceAsc = false,
    this.rating45Plus = false,
    this.inStockOnly = false,
    this.showPriceSlider = true,
    this.minPrice = 100,
    this.maxPrice = 25000,
    this.rentalDuration,
  });

  final String query;
  final String selectedCategory;
  final bool sortByPriceAsc;
  final bool rating45Plus;
  final bool inStockOnly;
  final bool showPriceSlider;
  final double minPrice;
  final double maxPrice;
  final RentalPlanType? rentalDuration;

  SearchFilterState copyWith({
    String? query,
    String? selectedCategory,
    bool? sortByPriceAsc,
    bool? rating45Plus,
    bool? inStockOnly,
    bool? showPriceSlider,
    double? minPrice,
    double? maxPrice,
    RentalPlanType? rentalDuration,
    bool clearRentalDuration = false,
  }) {
    return SearchFilterState(
      query: query ?? this.query,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      sortByPriceAsc: sortByPriceAsc ?? this.sortByPriceAsc,
      rating45Plus: rating45Plus ?? this.rating45Plus,
      inStockOnly: inStockOnly ?? this.inStockOnly,
      showPriceSlider: showPriceSlider ?? this.showPriceSlider,
      minPrice: minPrice ?? this.minPrice,
      maxPrice: maxPrice ?? this.maxPrice,
      rentalDuration: clearRentalDuration
          ? null
          : (rentalDuration ?? this.rentalDuration),
    );
  }
}

class SearchFilterNotifier extends Notifier<SearchFilterState> {
  @override
  SearchFilterState build() => const SearchFilterState();

  void setQuery(String query) {
    state = state.copyWith(query: query);
  }

  void setCategory(String category) {
    state = state.copyWith(selectedCategory: category);
  }

  void selectAll() {
    state = state.copyWith(
      selectedCategory: 'All',
      sortByPriceAsc: false,
      rating45Plus: false,
      inStockOnly: false,
    );
  }

  void togglePriceSort() {
    state = state.copyWith(
      sortByPriceAsc: !state.sortByPriceAsc,
      showPriceSlider: true,
    );
  }

  void toggleRatingFilter() {
    state = state.copyWith(rating45Plus: !state.rating45Plus);
  }

  void toggleInStockFilter() {
    state = state.copyWith(inStockOnly: !state.inStockOnly);
  }

  void togglePriceSlider() {
    state = state.copyWith(showPriceSlider: !state.showPriceSlider);
  }

  void setPriceRange(double min, double max) {
    state = state.copyWith(minPrice: min, maxPrice: max);
  }

  void applyCategoryRoute(String? category) {
    if (category == null || category.isEmpty) {
      state = const SearchFilterState(query: '');
    } else {
      state = SearchFilterState(
        query: '',
        selectedCategory: category,
      );
    }
  }

  void applyFilterSheet({
    required String category,
    required double minPrice,
    required double maxPrice,
    RentalPlanType? rentalDuration,
  }) {
    state = SearchFilterState(
      query: '',
      selectedCategory: category,
      minPrice: minPrice,
      maxPrice: maxPrice,
      rentalDuration: rentalDuration,
      showPriceSlider: true,
    );
  }

  void resetFilters() {
    state = const SearchFilterState(query: '');
  }
}

final searchFilterProvider =
    NotifierProvider<SearchFilterNotifier, SearchFilterState>(
  SearchFilterNotifier.new,
);

/// Computes filtered products dynamically from live Firestore stream for Screen 07.
final filteredProductsProvider = Provider<List<Product>>((ref) {
  final productsAsync = ref.watch(productsProvider);
  final filter = ref.watch(searchFilterProvider);

  return productsAsync.maybeWhen(
    data: (products) {
      final q = filter.query.trim().toLowerCase();
      final list = products.where((p) {
        if (p.dailyPrice < filter.minPrice || p.dailyPrice > filter.maxPrice) {
          return false;
        }
        if (filter.rating45Plus && p.rating < 4.5) {
          return false;
        }
        if (filter.inStockOnly && !p.inStock) {
          return false;
        }
        if (filter.selectedCategory != 'All') {
          final cat = filter.selectedCategory.toLowerCase();
          final matchesCat = p.category.toLowerCase() == cat ||
              p.tags.any((t) => t.toLowerCase() == cat);
          if (!matchesCat) return false;
        }
        if (q.isNotEmpty) {
          final matchesText = p.name.toLowerCase().contains(q) ||
              p.shortName.toLowerCase().contains(q) ||
              p.category.toLowerCase().contains(q) ||
              p.tags.any((t) => t.toLowerCase().contains(q));
          if (!matchesText) return false;
        }
        return true;
      }).toList();

      if (filter.sortByPriceAsc) {
        list.sort((a, b) => a.dailyPrice.compareTo(b.dailyPrice));
      }
      return list;
    },
    orElse: () => const [],
  );
});
