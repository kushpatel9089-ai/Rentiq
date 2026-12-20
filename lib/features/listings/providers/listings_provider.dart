import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/api_client.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../orders/models/provider_order.dart';
import '../../orders/providers/orders_provider.dart';
import '../data/listings_repository.dart';
import '../models/provider_listing.dart';

final listingsRepositoryProvider = Provider<ListingsRepository>((ref) {
  return FirestoreApiListingsRepository(ref.read(apiClientProvider));
});

final _providerListingsStreamProvider =
    StreamProvider<List<ProviderListing>>((ref) {
  final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
  return ref.watch(listingsRepositoryProvider).watchProviderListings(uid);
});

class ListingsState {
  const ListingsState({
    this.items = const [],
    this.calendars = const {},
    this.selectedListingId = '',
    this.isLoading = false,
    this.errorMessage,
  });

  final List<ProviderListing> items;
  final Map<String, ListingCalendarData> calendars;
  final String selectedListingId;
  final bool isLoading;
  final String? errorMessage;

  ListingsState copyWith({
    List<ProviderListing>? items,
    Map<String, ListingCalendarData>? calendars,
    String? selectedListingId,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ListingsState(
      items: items ?? this.items,
      calendars: calendars ?? this.calendars,
      selectedListingId: selectedListingId ?? this.selectedListingId,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class ListingsNotifier extends Notifier<ListingsState> {
  String _boundUid = '';
  String _selectedListingId = '';

  @override
  ListingsState build() {
    final uid = ref.watch(authProvider.select((s) => s.currentUser.id));
    if (uid != _boundUid) {
      _boundUid = uid;
      _selectedListingId = '';
    }
    final listingsAsync = ref.watch(_providerListingsStreamProvider);
    final ordersState = ref.watch(ordersProvider);

    return listingsAsync.when(
      loading: () => const ListingsState(isLoading: true),
      error: (err, _) => ListingsState(errorMessage: err.toString()),
      data: (items) {
        final effectiveSelected =
            items.any((e) => e.id == _selectedListingId)
                ? _selectedListingId
                : (items.firstOrNull?.id ?? '');
        _selectedListingId = effectiveSelected;

        final notesByProduct = <String, List<CalendarBookingNote>>{};
        for (final ord in ordersState.orders) {
          if (ord.stage == OrderStage.completed) continue;
          notesByProduct.putIfAbsent(ord.productId, () => []).add(
                CalendarBookingNote(
                  productId: ord.productId,
                  dateLabel: ord.dateRangeShort,
                  renterName: ord.renterName,
                  payoutAmount: ord.payoutAmount,
                  startDateIso: ord.startDateIso,
                  endDateIso: ord.endDateIso,
                ),
              );
        }

        final calendars = <String, ListingCalendarData>{
          for (final item in items)
            item.id: ListingCalendarData(
              bookedDateIsos: item.bookedDateIsos,
              blockedDateIsos: item.blockedDateIsos,
              bookingNotes: notesByProduct[item.id] ?? const [],
            ),
        };

        return ListingsState(
          items: items,
          calendars: calendars,
          selectedListingId: effectiveSelected,
        );
      },
    );
  }

  Future<void> toggleEnabled(String id, bool value) async {
    await ref.read(listingsRepositoryProvider).setListingAvailable(id, value);
  }

  Future<void> addListing({
    required String title,
    required String categoryId,
    required String categoryName,
    String? customCategory,
    required int dailyRate,
    required int depositAmount,
    required String description,
    required bool instantBooking,
    required List<Uint8List> photoBytesList,
    void Function(double progress)? onUploadProgress,
  }) async {
    final uid = ref.read(authProvider).currentUser.id;
    final created = await ref.read(listingsRepositoryProvider).createListing(
          providerId: uid,
          title: title,
          categoryId: categoryId,
          categoryName: categoryName,
          customCategory: customCategory,
          dailyRate: dailyRate,
          depositAmount: depositAmount,
          description: description,
          instantBooking: instantBooking,
          photoBytesList: photoBytesList,
          onUploadProgress: onUploadProgress,
        );
    _selectedListingId = created.id;
    ref.invalidate(_providerListingsStreamProvider);
  }

  void selectCalendarListing(String id) {
    _selectedListingId = id;
    state = state.copyWith(selectedListingId: id);
  }

  Future<void> toggleBlockIsoDate(String listingId, String isoDate) async {
    final current = state.calendars[listingId];
    if (current == null || current.bookedDateIsos.contains(isoDate)) return;
    final nextBlocked = Set<String>.from(current.blockedDateIsos);
    if (nextBlocked.contains(isoDate)) {
      nextBlocked.remove(isoDate);
    } else {
      nextBlocked.add(isoDate);
    }
    final nextList = nextBlocked.toList()..sort();
    await ref
        .read(listingsRepositoryProvider)
        .updateBlockedDates(listingId, nextList);
  }

  void retry() {
    ref.invalidate(_providerListingsStreamProvider);
  }
}

final listingsProvider = NotifierProvider<ListingsNotifier, ListingsState>(
  ListingsNotifier.new,
);
