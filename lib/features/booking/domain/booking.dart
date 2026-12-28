import '../../../../core/utils/payment_status.dart';
import '../../../../core/utils/rental_pricing.dart';
import '../../catalog/domain/product.dart';

enum BookingStatus {
  requested,
  confirmed,
  qualityChecked,
  outForDelivery,
  delivered,
  returned,
  cancelled,
}

enum PaymentMethodType { upi, card, netBanking, wallets }

enum AddressType { home, work, other }

class DeliveryAddress {
  const DeliveryAddress({
    required this.id,
    required this.name,
    required this.phone,
    required this.houseFlat,
    required this.street,
    required this.area,
    required this.city,
    required this.stateName,
    required this.pincode,
    this.type = AddressType.home,
    this.isDefault = false,
  });

  const DeliveryAddress.empty()
      : id = '',
        name = '',
        phone = '',
        houseFlat = '',
        street = '',
        area = '',
        city = '',
        stateName = '',
        pincode = '',
        type = AddressType.home,
        isDefault = false;

  final String id;
  final String name;
  final String phone;
  final String houseFlat;
  final String street;
  final String area;
  final String city;
  final String stateName;
  final String pincode;
  final AddressType type;
  final bool isDefault;

  bool get isEmpty => id.isEmpty && houseFlat.isEmpty && city.isEmpty;

  String get label {
    switch (type) {
      case AddressType.home:
        return 'Home';
      case AddressType.work:
        return 'Work';
      case AddressType.other:
        return 'Other';
    }
  }

  String get addressLine => [houseFlat, street, area, city, stateName]
      .where((e) => e.trim().isNotEmpty)
      .join(', ') +
      (pincode.trim().isNotEmpty ? ' - $pincode' : '');

  factory DeliveryAddress.fromMap(String id, Map<String, dynamic> map) {
    final typeRaw = map['type']?.toString().toLowerCase() ?? 'home';
    final resolvedType = typeRaw == 'work'
        ? AddressType.work
        : (typeRaw == 'other' ? AddressType.other : AddressType.home);
    return DeliveryAddress(
      id: id,
      name: map['name']?.toString() ?? '',
      phone: map['phone']?.toString() ?? '',
      houseFlat: map['houseFlat']?.toString() ?? '',
      street: map['street']?.toString() ?? '',
      area: map['area']?.toString() ?? '',
      city: map['city']?.toString() ?? '',
      stateName: map['stateName']?.toString() ?? '',
      pincode: map['pincode']?.toString() ?? '',
      type: resolvedType,
      isDefault: map['isDefault'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'phone': phone,
        'houseFlat': houseFlat,
        'street': street,
        'area': area,
        'city': city,
        'stateName': stateName,
        'pincode': pincode,
        'type': type.name,
        'isDefault': isDefault,
      };

  DeliveryAddress copyWith({
    String? id,
    String? name,
    String? phone,
    String? houseFlat,
    String? street,
    String? area,
    String? city,
    String? stateName,
    String? pincode,
    AddressType? type,
    bool? isDefault,
  }) {
    return DeliveryAddress(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      houseFlat: houseFlat ?? this.houseFlat,
      street: street ?? this.street,
      area: area ?? this.area,
      city: city ?? this.city,
      stateName: stateName ?? this.stateName,
      pincode: pincode ?? this.pincode,
      type: type ?? this.type,
      isDefault: isDefault ?? this.isDefault,
    );
  }
}

class TrackingStep {
  const TrackingStep({
    required this.title,
    required this.timeLabel,
    required this.isCompleted,
    required this.isCurrent,
  });

  final String title;
  final String timeLabel;
  final bool isCompleted;
  final bool isCurrent;

  factory TrackingStep.fromMap(Map<String, dynamic> map) {
    return TrackingStep(
      title: map['title']?.toString() ?? '',
      timeLabel: map['timeLabel']?.toString() ?? 'Pending',
      isCompleted: map['isCompleted'] as bool? ?? false,
      isCurrent: map['isCurrent'] as bool? ?? false,
    );
  }
}

class RentalInvoice {
  const RentalInvoice({
    required this.invoiceNumber,
    required this.bookingId,
    required this.orderCode,
    required this.issuedAt,
    required this.renterName,
    required this.renterAddress,
    required this.providerName,
    required this.providerGstin,
    required this.productTitle,
    required this.periodLabel,
    required this.baseRent,
    required this.gstRate,
    required this.gstAmount,
    required this.discountAmount,
    required this.rentalSubtotal,
    required this.securityDeposit,
    required this.totalPaid,
    required this.paymentMethod,
    required this.paymentStatus,
  });

  final String invoiceNumber;
  final String bookingId;
  final String orderCode;
  final DateTime issuedAt;
  final String renterName;
  final String renterAddress;
  final String providerName;
  final String providerGstin;
  final String productTitle;
  final String periodLabel;
  final int baseRent;
  final double gstRate;
  final int gstAmount;
  final int discountAmount;
  final int rentalSubtotal;
  final int securityDeposit;
  final int totalPaid;
  final String paymentMethod;
  final String paymentStatus;

  factory RentalInvoice.fromMap(Map<String, dynamic> map) {
    final renter =
        (map['renterSnapshot'] as Map?)?.cast<String, dynamic>() ?? {};
    final provider =
        (map['providerSnapshot'] as Map?)?.cast<String, dynamic>() ?? {};
    return RentalInvoice(
      invoiceNumber: map['invoiceNumber']?.toString() ?? '',
      bookingId: map['bookingId']?.toString() ?? '',
      orderCode: map['orderCode']?.toString() ?? '',
      issuedAt: DateTime.tryParse(map['issuedAt']?.toString() ?? '') ??
          DateTime.now(),
      renterName: renter['name']?.toString() ?? 'Customer',
      renterAddress: renter['address']?.toString() ?? '',
      providerName: provider['businessName']?.toString() ?? 'Provider',
      providerGstin: provider['gstin']?.toString() ?? '',
      productTitle: map['productTitle']?.toString() ?? '',
      periodLabel: map['periodLabel']?.toString() ?? '',
      baseRent: (map['baseRent'] as num?)?.toInt() ?? 0,
      gstRate: (map['gstRate'] as num?)?.toDouble() ?? 18.0,
      gstAmount: (map['gstAmount'] as num?)?.toInt() ?? 0,
      discountAmount: (map['discountAmount'] as num?)?.toInt() ?? 0,
      rentalSubtotal: (map['rentalSubtotal'] as num?)?.toInt() ?? 0,
      securityDeposit: (map['securityDeposit'] as num?)?.toInt() ?? 0,
      totalPaid: (map['totalPaid'] as num?)?.toInt() ?? 0,
      paymentMethod: map['paymentMethod']?.toString() ?? 'upi',
      paymentStatus: map['paymentStatus']?.toString() ?? '',
    );
  }
}

class RentalBooking {
  const RentalBooking({
    required this.id,
    required this.product,
    required this.planType,
    required this.durationUnits,
    required this.quantity,
    required this.startDate,
    required this.endDate,
    required this.subtotal,
    required this.securityDeposit,
    required this.totalPaid,
    required this.status,
    required this.address,
    required this.paymentMethod,
    required this.deliveryPartnerName,
    required this.deliveryPartnerRating,
    required this.trackingSteps,
    this.orderCode = '',
    this.providerId = '',
    this.invoiceId = '',
    this.handoverOtpCode = '',
    this.hasReviewed = false,
    this.paymentStatus = '',
    this.paymentId = '',
    this.cancellationReason = '',
    this.deliveryFee = 0,
    this.discountAmount = 0,
    this.taxAmount = 0,
    this.rawStage = '',
    this.refundStatus = '',
    this.returnMode = '',
    this.returnDate = '',
    this.returnTimeline = const {},
    this.deliveryScheduled = false,
    this.lateDays = 0,
    this.lateFeeAmount = 0,
  });

  final String id;
  final String orderCode;
  final String providerId;
  final String invoiceId;
  final String handoverOtpCode;
  final Product product;
  final RentalPlanType planType;
  final int durationUnits;
  final int quantity;
  final DateTime startDate;
  final DateTime endDate;
  final int subtotal;
  final int securityDeposit;
  final int totalPaid;
  final BookingStatus status;
  final DeliveryAddress address;
  final PaymentMethodType paymentMethod;
  final String deliveryPartnerName;
  final double deliveryPartnerRating;
  final List<TrackingStep> trackingSteps;
  final bool hasReviewed;
  final String paymentStatus;
  final String paymentId;
  final String cancellationReason;
  final int deliveryFee;
  final int discountAmount;
  final int taxAmount;
  final String rawStage;
  final String refundStatus;
  final String returnMode;
  final String returnDate;
  final Map<String, dynamic> returnTimeline;
  final bool deliveryScheduled;
  final int lateDays;
  final int lateFeeAmount;

  /// True when the booking's start/delivery date is still in the future and
  /// delivery has not yet been completed or cancelled.
  bool get isFutureScheduled {
    if (isCompleted || isCancelled) return false;
    final today = DateTime.now();
    final todayDay = DateTime(today.year, today.month, today.day);
    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    return todayDay.isBefore(startDay) &&
        (status == BookingStatus.requested || status == BookingStatus.confirmed);
  }

  AppPaymentStatus get resolvedPaymentStatus => resolvePaymentStatus(
        rawPaymentStatus: paymentStatus,
        rawPaymentMethod: paymentMethod.name,
        rawBookingStatus: status.name,
        paymentId: paymentId,
      );

  bool get isActive =>
      status == BookingStatus.requested ||
      status == BookingStatus.confirmed ||
      status == BookingStatus.qualityChecked ||
      status == BookingStatus.outForDelivery ||
      status == BookingStatus.delivered;

  bool get isCompleted => status == BookingStatus.returned;
  bool get isCancelled => status == BookingStatus.cancelled;

  /// Mirrors backend cancellation rule: allowed only before rental starts (`in_use`) or completes.
  bool get canCancel =>
      status == BookingStatus.requested ||
      status == BookingStatus.confirmed ||
      status == BookingStatus.qualityChecked ||
      status == BookingStatus.outForDelivery;

  factory RentalBooking.fromMap(String id, Map<String, dynamic> map) {
    final stageRaw = map['stage']?.toString() ?? 'confirmed';
    final status = switch (stageRaw) {
      'requested' => BookingStatus.requested,
      'confirmed' => BookingStatus.confirmed,
      'qr_verified' || 'pending_handover' => BookingStatus.qualityChecked,
      'out_for_delivery' || 'in_transit' => BookingStatus.outForDelivery,
      'in_use' || 'overdue' => BookingStatus.delivered,
      'return_inspection' || 'completed' || 'returned' => BookingStatus.returned,
      'cancelled' => BookingStatus.cancelled,
      _ => BookingStatus.confirmed,
    };

    final planRaw = map['planType']?.toString() ?? 'days';
    final plan = switch (planRaw) {
      'week' => RentalPlanType.week,
      'month' => RentalPlanType.month,
      _ => RentalPlanType.days,
    };

    final pmRaw = map['paymentMethod']?.toString() ?? 'upi';
    final pm = switch (pmRaw) {
      'card' => PaymentMethodType.card,
      'netBanking' => PaymentMethodType.netBanking,
      'wallets' => PaymentMethodType.wallets,
      _ => PaymentMethodType.upi,
    };

    final startIso = map['startDateIso']?.toString() ?? '';
    final endIso = map['endDateIso']?.toString() ?? '';
    final startDate = DateTime.tryParse(startIso) ?? DateTime.now();
    final endDate = DateTime.tryParse(endIso) ?? startDate.add(const Duration(days: 1));

    final addrMap =
        (map['addressSnapshot'] as Map?)?.cast<String, dynamic>() ?? {};
    final address = DeliveryAddress.fromMap('snapshot', addrMap);

    final rawSteps = (map['trackingSteps'] as List?) ?? const [];
    final steps = rawSteps
        .whereType<Map>()
        .map((e) => TrackingStep.fromMap(e.cast<String, dynamic>()))
        .toList();

    final rawBreakdown =
        (map['priceBreakdown'] as Map?)?.cast<String, dynamic>() ?? const {};
    final qty = (map['quantity'] as num?)?.toInt() ?? 1;
    final days = (map['days'] as num?)?.toInt() ??
        endDate.difference(startDate).inDays.clamp(1, 365);

    int parseIntField(dynamic v) {
      if (v is num) return v.round();
      if (v is String) {
        final cleaned = v.replaceAll(RegExp(r'[^0-9.-]'), '');
        return num.tryParse(cleaned)?.round() ?? 0;
      }
      return 0;
    }

    var resolvedDeposit = parseIntField(
      map['escrowAmount'] ?? map['securityDeposit'] ?? rawBreakdown['deposit'],
    );
    var resolvedSubtotal = parseIntField(
      map['subtotal'] ?? map['rentalSubtotal'] ?? rawBreakdown['rent'],
    );
    final rawTotal = parseIntField(
      map['totalAmount'] ?? map['total'] ?? map['totalPaid'] ?? rawBreakdown['total'],
    );
    final resolvedDelivery =
        parseIntField(map['deliveryFee'] ?? rawBreakdown['delivery']);
    final resolvedDiscount =
        parseIntField(map['discountAmount'] ?? rawBreakdown['discount']);
    final resolvedTax =
        parseIntField(map['taxAmount'] ?? rawBreakdown['taxes']);

    // Fallback for legacy bookings stored with 0 price snapshot.
    if (resolvedSubtotal == 0 && rawTotal == 0) {
      final fallbackDaily = parseIntField(
        map['pricePerDay'] ?? map['unitPrice'] ?? map['dailyPrice'],
      );
      if (fallbackDaily > 0) {
        resolvedSubtotal = calculateOptimalRentalPricing(
          days: days,
          pricePerDay: fallbackDaily,
          quantity: qty,
        ).totalRent;
      }
    } else if (resolvedSubtotal == 0 && rawTotal > resolvedDeposit) {
      resolvedSubtotal = (rawTotal - resolvedDeposit - resolvedDelivery).clamp(0, rawTotal);
    }
    final resolvedTotal = rawTotal > 0
        ? rawTotal
        : (resolvedSubtotal + resolvedDeposit + resolvedDelivery - resolvedDiscount)
            .clamp(0, 1 << 30);

    final durationUnits =
        (map['durationUnits'] as num?)?.toInt() ?? days;
    final safeUnits = durationUnits > 0 ? durationUnits : 1;
    final safeDays = days > 0 ? days : 1;
    final safeQty = qty > 0 ? qty : 1;

    final rawDaily = parseIntField(
      map['pricePerDay'] ?? map['dailyPrice'] ?? rawBreakdown['pricePerDay'],
    );
    final rawWeekly = parseIntField(
      map['pricePerWeek'] ?? map['weeklyPrice'] ?? rawBreakdown['pricePerWeek'],
    );
    final rawMonthly = parseIntField(
      map['pricePerMonth'] ??
          map['monthlyPrice'] ??
          rawBreakdown['pricePerMonth'],
    );

    // Derive real per-unit rate from booking subtotal when unit rates weren't
    // snapshotted on older booking documents so My Rentals never displays ₹0.
    final derivedUnitRate = resolvedSubtotal > 0
        ? (resolvedSubtotal / (safeUnits * safeQty)).round()
        : 0;
    final derivedDailyRate = resolvedSubtotal > 0
        ? (resolvedSubtotal / (safeDays * safeQty)).round()
        : 0;
    final effectiveDaily = rawDaily > 0 ? rawDaily : derivedDailyRate;
    final effectiveWeekly = rawWeekly > 0
        ? rawWeekly
        : (plan == RentalPlanType.week ? derivedUnitRate : effectiveDaily * 6);
    final effectiveMonthly = rawMonthly > 0
        ? rawMonthly
        : (plan == RentalPlanType.month
            ? derivedUnitRate
            : effectiveDaily * 22);

    final prod = Product(
      id: map['productId']?.toString() ?? '',
      name: map['productTitle']?.toString() ?? 'Product',
      shortName: map['productTitle']?.toString() ?? 'Product',
      category: '',
      tags: const [],
      imageAsset: map['productImage']?.toString() ?? '',
      dailyPrice: effectiveDaily,
      weeklyPrice: effectiveWeekly,
      monthlyPrice: effectiveMonthly,
      securityDeposit: resolvedDeposit,
      rating: 5.0,
      reviewCountLabel: '',
      inStock: true,
      description: '',
      specifications: const {},
      ownerName: map['providerName']?.toString() ?? 'Provider',
      ownerLocation: map['userLocation']?.toString() ?? '',
      providerId: map['providerId']?.toString() ?? '',
      reviews: const [],
    );

    return RentalBooking(
      id: id,
      orderCode: map['orderCode']?.toString() ?? '#$id',
      providerId: map['providerId']?.toString() ?? '',
      invoiceId: map['invoiceId']?.toString() ?? '',
      handoverOtpCode: map['handoverOtpCode']?.toString() ?? '',
      product: prod,
      planType: plan,
      durationUnits: durationUnits,
      quantity: qty,
      startDate: startDate,
      endDate: endDate,
      subtotal: resolvedSubtotal,
      securityDeposit: resolvedDeposit,
      totalPaid: resolvedTotal,
      status: status,
      address: address,
      paymentMethod: pm,
      deliveryPartnerName:
          map['courierName']?.toString() ?? 'Assigned upon dispatch',
      deliveryPartnerRating:
          (map['courierRating'] as num?)?.toDouble() ?? 4.9,
      trackingSteps: steps,
      hasReviewed: map['hasReviewed'] as bool? ?? false,
      paymentStatus: map['paymentStatus']?.toString() ?? '',
      paymentId: map['paymentGatewayPaymentId']?.toString() ??
          map['paymentId']?.toString() ??
          '',
      cancellationReason: map['cancellationReason']?.toString() ?? '',
      deliveryFee: resolvedDelivery,
      discountAmount: resolvedDiscount,
      taxAmount: resolvedTax,
      rawStage: stageRaw,
      refundStatus: map['refundStatus']?.toString() ?? '',
      returnMode: map['returnMode']?.toString() ?? '',
      returnDate: map['returnDate']?.toString() ?? '',
      returnTimeline: map['returnTimeline'] is Map
          ? (map['returnTimeline'] as Map).cast<String, dynamic>()
          : const {},
      deliveryScheduled: map['deliveryScheduled'] as bool? ?? false,
      lateDays: (map['lateDays'] as num?)?.toInt() ?? 0,
      lateFeeAmount: (map['lateFeeAmount'] as num?)?.toInt() ?? 0,
    );
  }

  RentalBooking copyWith({
    BookingStatus? status,
    bool? hasReviewed,
    DeliveryAddress? address,
  }) {
    return RentalBooking(
      id: id,
      orderCode: orderCode,
      providerId: providerId,
      invoiceId: invoiceId,
      handoverOtpCode: handoverOtpCode,
      product: product,
      planType: planType,
      durationUnits: durationUnits,
      quantity: quantity,
      startDate: startDate,
      endDate: endDate,
      subtotal: subtotal,
      securityDeposit: securityDeposit,
      totalPaid: totalPaid,
      status: status ?? this.status,
      address: address ?? this.address,
      paymentMethod: paymentMethod,
      deliveryPartnerName: deliveryPartnerName,
      deliveryPartnerRating: deliveryPartnerRating,
      trackingSteps: trackingSteps,
      hasReviewed: hasReviewed ?? this.hasReviewed,
      paymentStatus: paymentStatus,
      paymentId: paymentId,
      cancellationReason: cancellationReason,
      deliveryFee: deliveryFee,
      discountAmount: discountAmount,
      taxAmount: taxAmount,
    );
  }
}
