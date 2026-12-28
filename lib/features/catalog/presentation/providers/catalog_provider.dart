import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/services/firestore_quota_guard.dart';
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
  return ref.read(catalogRepositoryProvider).watchProducts(limit: 150);
});

final productByIdProvider =
    StreamProvider.family<Product?, String>((ref, productId) {
  return ref.read(catalogRepositoryProvider).watchProductById(productId);
});

final productReviewsProvider =
    StreamProvider.family<List<ProductReview>, String>((ref, productId) {
  return ref.read(catalogRepositoryProvider).watchProductReviews(productId);
});

const String kSelectedCityPrefKey = 'rentiq_selected_city';

/// Tracks whether the user has explicitly picked and saved a city.
class HasSavedCityNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void markSaved(bool saved) => state = saved;
}

final hasSavedCityProvider = NotifierProvider<HasSavedCityNotifier, bool>(
  HasSavedCityNotifier.new,
);

/// Selected city persisted locally (`shared_preferences`) and on `users/{uid}.selectedCity`.
class SelectedCityNotifier extends Notifier<String> {
  @override
  String build() => 'Bengaluru';

  /// Restores saved city before first frame so Home never flashes a default city.
  Future<void> loadSavedCity({String? uid}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final localCity = prefs.getString(kSelectedCityPrefKey)?.trim() ?? '';
      if (localCity.isNotEmpty) {
        state = localCity;
        ref.read(hasSavedCityProvider.notifier).markSaved(true);
        return;
      }
      if (uid != null && uid.isNotEmpty && Firebase.apps.isNotEmpty) {
        final doc =
            await FirebaseFirestore.instance.collection('users').doc(uid).get();
        final remoteCity = doc.data()?['selectedCity']?.toString().trim() ?? '';
        if (remoteCity.isNotEmpty) {
          state = remoteCity;
          await prefs.setString(kSelectedCityPrefKey, remoteCity);
          ref.read(hasSavedCityProvider.notifier).markSaved(true);
        }
      }
    } catch (_) {
      // Keep fallback city gracefully when storage/network is unavailable.
    }
  }

  Future<void> setCity(String city) async {
    final trimmed = city.trim();
    if (trimmed.isEmpty) return;
    state = trimmed;
    ref.read(hasSavedCityProvider.notifier).markSaved(true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kSelectedCityPrefKey, trimmed);
    } catch (_) {}

    final uid = ref.read(authProvider).currentUser.id;
    if (uid.isNotEmpty && Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .set({'selectedCity': trimmed}, SetOptions(merge: true));
      } catch (_) {}
    }
  }
}

final selectedCityProvider = NotifierProvider<SelectedCityNotifier, String>(
  SelectedCityNotifier.new,
);

/// Dynamic price bounds computed from the live Firestore products stream.
final dynamicPriceBoundsProvider = Provider<({double min, double max})>((ref) {
  final products = ref.watch(productsProvider).value ?? const <Product>[];
  final prices = products
      .map((p) => p.dailyPrice.toDouble())
      .where((p) => p > 0)
      .toList();
  if (prices.isEmpty) return (min: 0, max: 1000);
  prices.sort();
  final minP = prices.first;
  final maxP = prices.last;
  return (min: minP, max: maxP > minP ? maxP : minP + 100);
});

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

/// Fallback sample reviews shown ONLY when zero real reviews and zero Firestore
/// demo reviews exist. Marked `isDemo: true` so every UI displays "Sample review"
/// and every rating/count calculation excludes them.
const List<Map<String, dynamic>> _fallbackDemoReviews = [
  {
    'id': 'demo_rev_01',
    'reviewerName': 'Aarav',
    'city': 'Ahmedabad',
    'category': 'Cameras & Gear',
    'rating': 5,
    'comment':
        'Picked up a mirrorless camera kit for a weekend trip. Clean gear, timely handover, and smooth return.',
    'isDemo': true,
    'status': 'published',
  },
  {
    'id': 'demo_rev_02',
    'reviewerName': 'Priya',
    'city': 'Bengaluru',
    'category': 'Laptops & Work',
    'rating': 5,
    'comment':
        'Rented a MacBook for a short client sprint. Transparent pricing and deposit refund arrived quickly.',
    'isDemo': true,
    'status': 'published',
  },
  {
    'id': 'demo_rev_03',
    'reviewerName': 'Rohan',
    'city': 'Mumbai',
    'category': 'Gaming Consoles',
    'rating': 5,
    'comment':
        'Booked a console bundle with extra controllers for a weekend hangout. Everything worked right out of the box.',
    'isDemo': true,
    'status': 'published',
  },
  {
    'id': 'demo_rev_04',
    'reviewerName': 'Neha',
    'city': 'Pune',
    'category': 'Audio & Events',
    'rating': 5,
    'comment':
        'Great condition microphones and speaker for a family event. Helpful provider and zero hidden charges.',
    'isDemo': true,
    'status': 'published',
  },
];

/// Top published reviews across the catalog for the Home reviews slider (cached 15m).
/// Excludes `isDemo: true` reviews from real ratings; when no real reviews exist,
/// displays Firestore demo reviews (or safe in-app sample reviews as fallback).
final topReviewsProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  if (Firebase.apps.isEmpty) {
    return Stream.value(_fallbackDemoReviews);
  }
  return Stream.fromFuture(
    FirestoreQuotaGuard.getCollectionCached<Map<String, dynamic>>(
      cacheKey: 'top_reviews_30',
      ttl: FirestoreCacheTtl.reviews,
      query: FirebaseFirestore.instance
          .collection('reviews')
          .where('status', isEqualTo: 'published')
          .limit(30),
      mapSnapshot: (snap) => snap.docs
          .map((d) => <String, dynamic>{...d.data(), 'id': d.id})
          .toList(),
    ).then((all) {
      final real = all.where((r) => r['isDemo'] != true).toList();
      final demo = all.where((r) => r['isDemo'] == true).toList();
      final chosen = real.isNotEmpty
          ? real
          : (demo.isNotEmpty ? demo : _fallbackDemoReviews);
      final sorted = [...chosen];
      sorted.sort((a, b) {
        final ra = (a['rating'] as num?)?.toDouble() ?? 0;
        final rb = (b['rating'] as num?)?.toDouble() ?? 0;
        if (rb != ra) return rb.compareTo(ra);
        return (b['createdAt']?.toString() ?? '')
            .compareTo(a['createdAt']?.toString() ?? '');
      });
      return sorted.take(10).toList();
    }).catchError((_) => _fallbackDemoReviews),
  );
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
    this.selectedCategories = const <String>{},
    this.categoriesCleared = false,
    this.sortByPriceAsc = false,
    this.rating45Plus = false,
    this.inStockOnly = false,
    this.showPriceSlider = false,
    this.minPrice,
    this.maxPrice,
    this.rentalDuration,
  });

  final String query;
  final String selectedCategory;
  final Set<String> selectedCategories;
  final bool categoriesCleared;
  final bool sortByPriceAsc;
  final bool rating45Plus;
  final bool inStockOnly;
  final bool showPriceSlider;
  final double? minPrice;
  final double? maxPrice;
  final RentalPlanType? rentalDuration;

  bool get isAllCategoriesSelected =>
      !categoriesCleared &&
      selectedCategories.isEmpty &&
      selectedCategory == 'All';

  int get activeFilterCount {
    var count = 0;
    if (categoriesCleared) {
      count++;
    } else if (selectedCategories.isNotEmpty) {
      count++;
    } else if (selectedCategory != 'All') {
      count++;
    }
    if (sortByPriceAsc) count++;
    if (rating45Plus) count++;
    if (inStockOnly) count++;
    if (minPrice != null || maxPrice != null) count++;
    return count;
  }

  SearchFilterState copyWith({
    String? query,
    String? selectedCategory,
    Set<String>? selectedCategories,
    bool? categoriesCleared,
    bool? sortByPriceAsc,
    bool? rating45Plus,
    bool? inStockOnly,
    bool? showPriceSlider,
    double? minPrice,
    double? maxPrice,
    bool clearPriceBounds = false,
    RentalPlanType? rentalDuration,
    bool clearRentalDuration = false,
  }) {
    return SearchFilterState(
      query: query ?? this.query,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      selectedCategories: selectedCategories ?? this.selectedCategories,
      categoriesCleared: categoriesCleared ?? this.categoriesCleared,
      sortByPriceAsc: sortByPriceAsc ?? this.sortByPriceAsc,
      rating45Plus: rating45Plus ?? this.rating45Plus,
      inStockOnly: inStockOnly ?? this.inStockOnly,
      showPriceSlider: showPriceSlider ?? this.showPriceSlider,
      minPrice: clearPriceBounds ? null : (minPrice ?? this.minPrice),
      maxPrice: clearPriceBounds ? null : (maxPrice ?? this.maxPrice),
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
    state = state.copyWith(
      selectedCategory: category,
      selectedCategories: const <String>{},
      categoriesCleared: false,
    );
  }

  void toggleCategory(String category, List<String> allCategories) {
    final normalized = category.trim();
    if (normalized.isEmpty) return;
    if (state.isAllCategoriesSelected) {
      // Unselecting one from "all selected" keeps every other category selected.
      final next = allCategories.where((c) => c != normalized).toSet();
      state = state.copyWith(
        selectedCategory: 'All',
        selectedCategories: next,
        categoriesCleared: next.isEmpty,
      );
      return;
    }
    final next = Set<String>.from(state.selectedCategories);
    if (next.contains(normalized)) {
      next.remove(normalized);
    } else {
      next.add(normalized);
    }
    if (allCategories.isNotEmpty && next.length >= allCategories.length) {
      state = state.copyWith(
        selectedCategory: 'All',
        selectedCategories: const <String>{},
        categoriesCleared: false,
      );
    } else {
      state = state.copyWith(
        selectedCategory: 'All',
        selectedCategories: next,
        categoriesCleared: next.isEmpty,
      );
    }
  }

  void selectAll() {
    state = state.copyWith(
      selectedCategory: 'All',
      selectedCategories: const <String>{},
      categoriesCleared: false,
      sortByPriceAsc: false,
      rating45Plus: false,
      inStockOnly: false,
      clearPriceBounds: true,
    );
  }

  void clearAllOptions() {
    state = state.copyWith(
      selectedCategory: 'All',
      selectedCategories: const <String>{},
      categoriesCleared: true,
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

  void clearPriceRange() {
    state = state.copyWith(clearPriceBounds: true);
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
  final city = ref.watch(selectedCityProvider);

  return productsAsync.maybeWhen(
    data: (products) {
      final q = filter.query.trim().toLowerCase();
      final list = products.where((p) {
        if (!p.isAvailableInCity(city)) return false;
        if (filter.categoriesCleared) return false;
        if (filter.minPrice != null && p.dailyPrice < filter.minPrice!) {
          return false;
        }
        if (filter.maxPrice != null && p.dailyPrice > filter.maxPrice!) {
          return false;
        }
        if (filter.rating45Plus && p.rating < 4.5) {
          return false;
        }
        if (filter.inStockOnly && !p.inStock) {
          return false;
        }
        if (filter.selectedCategories.isNotEmpty) {
          final allowed =
              filter.selectedCategories.map((c) => c.toLowerCase()).toSet();
          final matchesMulti = allowed.contains(p.category.toLowerCase()) ||
              p.tags.any((t) => allowed.contains(t.toLowerCase()));
          if (!matchesMulti) return false;
        } else if (filter.selectedCategory != 'All') {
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
