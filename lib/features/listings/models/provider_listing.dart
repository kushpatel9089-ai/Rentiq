import 'dart:typed_data';

/// Inventory lifecycle status of a provider product listing.
enum ListingStatus { available, rented, draft, pendingReview, rejected }

/// Rental item model owned by the provider.
class ProviderListing {
  const ProviderListing({
    required this.id,
    required this.title,
    required this.category,
    required this.dailyRate,
    required this.depositAmount,
    required this.status,
    required this.isEnabled,
    required this.instantBooking,
    required this.description,
    required this.imageAsset,
    required this.secondaryAsset,
    required this.rentalCount,
    this.images = const [],
    this.approvalStatus = 'live',
    this.blockedDateIsos = const {},
    this.bookedDateIsos = const {},
    this.photoBytesList = const [],
  });

  final String id;
  final String title;
  final String category;
  final int dailyRate;
  final int depositAmount;
  final ListingStatus status;
  final bool isEnabled;
  final bool instantBooking;
  final String description;
  final String imageAsset;
  final String secondaryAsset;
  final int rentalCount;
  final List<String> images;
  final String approvalStatus;
  final Set<String> blockedDateIsos;
  final Set<String> bookedDateIsos;
  final List<Uint8List> photoBytesList;

  Uint8List? get coverPhotoBytes =>
      photoBytesList.isNotEmpty ? photoBytesList.first : null;

  bool get canToggleAvailability =>
      approvalStatus == 'live' || approvalStatus == 'draft';

  String get statusBadgeLabel => switch (status) {
        ListingStatus.available => 'Available',
        ListingStatus.rented => 'Rented',
        ListingStatus.draft => 'Draft',
        ListingStatus.pendingReview => 'Pending Review',
        ListingStatus.rejected => 'Rejected',
      };

  factory ProviderListing.fromFirestore(String id, Map<String, dynamic> map) {
    final imagesList = (map['images'] as List?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
    final primaryUrl = map['imageUrl']?.toString() ?? '';
    final effectiveImages = imagesList.isNotEmpty
        ? imagesList
        : (primaryUrl.isNotEmpty ? [primaryUrl] : const <String>[]);

    final rawStatus = map['status']?.toString() ?? 'live';
    final available = map['available'] as bool? ?? true;
    final booked = (map['bookedDates'] as List?)
            ?.map((e) => e.toString())
            .toSet() ??
        const <String>{};
    final blocked = (map['blockedDates'] as List?)
            ?.map((e) => e.toString())
            .toSet() ??
        const <String>{};

    final todayIso = _toIsoDate(DateTime.now());
    final ListingStatus parsedStatus;
    if (rawStatus == 'pending_review') {
      parsedStatus = ListingStatus.pendingReview;
    } else if (rawStatus == 'rejected' || rawStatus == 'taken_down') {
      parsedStatus = ListingStatus.rejected;
    } else if (rawStatus == 'draft' || !available) {
      parsedStatus = ListingStatus.draft;
    } else if (booked.contains(todayIso)) {
      parsedStatus = ListingStatus.rented;
    } else {
      parsedStatus = ListingStatus.available;
    }

    return ProviderListing(
      id: id,
      title: map['title']?.toString() ?? '',
      category: map['categoryName']?.toString() ?? '',
      dailyRate: (map['pricePerDay'] as num?)?.toInt() ?? 0,
      depositAmount: (map['depositAmount'] as num?)?.toInt() ?? 0,
      status: parsedStatus,
      isEnabled: available && rawStatus == 'live',
      instantBooking: map['instantBooking'] as bool? ?? true,
      description: map['description']?.toString() ?? '',
      imageAsset: effectiveImages.firstOrNull ?? '',
      secondaryAsset:
          effectiveImages.length > 1 ? effectiveImages[1] : '',
      images: effectiveImages,
      approvalStatus: rawStatus,
      rentalCount: (map['bookingCount'] as num?)?.toInt() ?? 0,
      blockedDateIsos: blocked,
      bookedDateIsos: booked,
    );
  }

  ProviderListing copyWith({
    ListingStatus? status,
    bool? isEnabled,
    Set<String>? blockedDateIsos,
    Set<String>? bookedDateIsos,
    List<String>? images,
  }) {
    return ProviderListing(
      id: id,
      title: title,
      category: category,
      dailyRate: dailyRate,
      depositAmount: depositAmount,
      status: status ?? this.status,
      isEnabled: isEnabled ?? this.isEnabled,
      instantBooking: instantBooking,
      description: description,
      imageAsset: images != null && images.isNotEmpty ? images.first : imageAsset,
      secondaryAsset: secondaryAsset,
      images: images ?? this.images,
      approvalStatus: approvalStatus,
      rentalCount: rentalCount,
      blockedDateIsos: blockedDateIsos ?? this.blockedDateIsos,
      bookedDateIsos: bookedDateIsos ?? this.bookedDateIsos,
      photoBytesList: photoBytesList,
    );
  }
}

/// Highlight note displayed below the availability calendar.
class CalendarBookingNote {
  const CalendarBookingNote({
    required this.productId,
    required this.dateLabel,
    required this.renterName,
    required this.payoutAmount,
    required this.startDateIso,
    required this.endDateIso,
  });

  final String productId;
  final String dateLabel;
  final String renterName;
  final int payoutAmount;
  final String startDateIso;
  final String endDateIso;
}

/// Real per-listing calendar state backed by Firestore `bookedDates` & `blockedDates`.
class ListingCalendarData {
  const ListingCalendarData({
    required this.bookedDateIsos,
    required this.blockedDateIsos,
    required this.bookingNotes,
  });

  final Set<String> bookedDateIsos;
  final Set<String> blockedDateIsos;
  final List<CalendarBookingNote> bookingNotes;

  Set<int> bookedDaysForMonth(int year, int month) =>
      _daysInMonth(bookedDateIsos, year, month);

  Set<int> blockedDaysForMonth(int year, int month) =>
      _daysInMonth(blockedDateIsos, year, month);

  static Set<int> _daysInMonth(Set<String> isos, int year, int month) {
    final prefix =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-';
    final days = <int>{};
    for (final iso in isos) {
      if (iso.startsWith(prefix) && iso.length >= 10) {
        final d = int.tryParse(iso.substring(8, 10));
        if (d != null) days.add(d);
      }
    }
    return days;
  }

  ListingCalendarData copyWith({
    Set<String>? bookedDateIsos,
    Set<String>? blockedDateIsos,
    List<CalendarBookingNote>? bookingNotes,
  }) {
    return ListingCalendarData(
      bookedDateIsos: bookedDateIsos ?? this.bookedDateIsos,
      blockedDateIsos: blockedDateIsos ?? this.blockedDateIsos,
      bookingNotes: bookingNotes ?? this.bookingNotes,
    );
  }
}

String _toIsoDate(DateTime dt) =>
    '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
