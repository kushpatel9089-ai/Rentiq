enum RentalPlanType { days, week, month }

class ProductReview {
  const ProductReview({
    required this.reviewerName,
    required this.rating,
    required this.comment,
    required this.dateLabel,
    this.reviewerAvatar = '',
  });

  final String reviewerName;
  final double rating;
  final String comment;
  final String dateLabel;
  final String reviewerAvatar;

  factory ProductReview.fromFirestore(Map<String, dynamic> map) {
    final createdRaw = map['createdAt']?.toString() ?? '';
    return ProductReview(
      reviewerName: map['reviewerName']?.toString() ?? 'Verified Renter',
      rating: (map['rating'] as num?)?.toDouble() ?? 5.0,
      comment: map['comment']?.toString() ?? '',
      dateLabel: _relativeLabel(createdRaw),
      reviewerAvatar: map['reviewerAvatar']?.toString() ?? '',
    );
  }

  static String _relativeLabel(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return 'Recent';
    final diff = DateTime.now().toUtc().difference(parsed.toUtc());
    if (diff.inMinutes < 60) return '${diff.inMinutes.clamp(1, 59)}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 30) return '${diff.inDays}d ago';
    return '${parsed.day}/${parsed.month}/${parsed.year}';
  }
}

enum BannerNavType { product, category, sale, external, none }

class BannerNavTarget {
  const BannerNavTarget({required this.type, this.value = ''});
  final BannerNavType type;
  final String value;
}

class BannerItem {
  const BannerItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.pricePerDayLabel,
    required this.imageUrl,
    this.productId,
    this.categoryId,
    this.targetCategoryName,
    this.targetType,
    this.targetId,
    this.targetUrl,
    this.accentColorHex,
    this.ctaLabel,
    this.hideTextOverlay = false,
    this.active = true,
    this.sortOrder = 0,
  });

  final String id;
  final String title;
  final String subtitle;
  final String pricePerDayLabel;
  final String imageUrl;
  final String? productId;
  final String? categoryId;
  final String? targetCategoryName;
  final String? targetType;
  final String? targetId;
  final String? targetUrl;
  final String? accentColorHex;
  final String? ctaLabel;
  final bool hideTextOverlay;
  final bool active;
  final int sortOrder;

  static String? _nonEmpty(dynamic v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }

  /// Resolves the navigation target safely; returns [BannerNavType.none]
  /// if the banner is inactive or its destination is missing/invalid.
  BannerNavTarget resolveNavigationTarget() {
    if (!active) return const BannerNavTarget(type: BannerNavType.none);
    final rawType = targetType?.toLowerCase().trim();
    if (rawType == 'product') {
      final pid = targetId ?? productId;
      if (pid != null && pid.isNotEmpty) {
        return BannerNavTarget(type: BannerNavType.product, value: pid);
      }
      return const BannerNavTarget(type: BannerNavType.none);
    }
    if (rawType == 'category') {
      final cat = targetCategoryName ?? targetId ?? categoryId;
      if (cat != null && cat.isNotEmpty) {
        return BannerNavTarget(type: BannerNavType.category, value: cat);
      }
      return const BannerNavTarget(type: BannerNavType.none);
    }
    if (rawType == 'sale') {
      return BannerNavTarget(type: BannerNavType.sale, value: targetId ?? '');
    }
    if (rawType == 'external') {
      final url = targetUrl ?? targetId;
      final uri = url == null ? null : Uri.tryParse(url);
      if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
        return BannerNavTarget(type: BannerNavType.external, value: url!);
      }
      return const BannerNavTarget(type: BannerNavType.none);
    }

    // Legacy field fallback when targetType is omitted.
    if (productId != null && productId!.isNotEmpty) {
      return BannerNavTarget(type: BannerNavType.product, value: productId!);
    }
    final cat = targetCategoryName ?? categoryId;
    if (cat != null && cat.isNotEmpty) {
      return BannerNavTarget(type: BannerNavType.category, value: cat);
    }
    if (targetUrl != null && targetUrl!.isNotEmpty) {
      final uri = Uri.tryParse(targetUrl!);
      if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
        return BannerNavTarget(type: BannerNavType.external, value: targetUrl!);
      }
    }
    return const BannerNavTarget(type: BannerNavType.none);
  }

  factory BannerItem.fromFirestore(String id, Map<String, dynamic> map) {
    return BannerItem(
      id: id,
      title: map['title']?.toString() ?? '',
      subtitle: map['subtitle']?.toString() ?? '',
      pricePerDayLabel: map['pricePerDayLabel']?.toString() ?? '',
      imageUrl: map['imageUrl']?.toString() ?? '',
      productId: _nonEmpty(map['productId']),
      categoryId: _nonEmpty(map['categoryId']),
      targetCategoryName: _nonEmpty(map['targetCategoryName']),
      targetType: _nonEmpty(map['targetType']),
      targetId: _nonEmpty(map['targetId']),
      targetUrl: _nonEmpty(map['targetUrl'] ?? map['externalUrl']),
      accentColorHex: _nonEmpty(map['accentColor'] ?? map['accentColorHex']),
      ctaLabel: _nonEmpty(map['ctaLabel']),
      hideTextOverlay: map['hideTextOverlay'] as bool? ?? false,
      active: map['active'] as bool? ?? true,
      sortOrder: (map['sortOrder'] as num?)?.toInt() ?? 0,
    );
  }
}

class SaleCampaign {
  const SaleCampaign({
    required this.id,
    required this.title,
    required this.type,
    required this.productIds,
    required this.discountPercent,
    required this.badgeLabel,
    required this.endsAt,
  });

  final String id;
  final String title;
  final String type;
  final List<String> productIds;
  final int discountPercent;
  final String badgeLabel;
  final DateTime endsAt;

  factory SaleCampaign.fromFirestore(String id, Map<String, dynamic> map) {
    return SaleCampaign(
      id: id,
      title: map['title']?.toString() ?? 'Flash Sale',
      type: map['type']?.toString() ?? 'flash_sale',
      productIds: List<String>.from(map['productIds'] ?? const []),
      discountPercent: (map['discountPercent'] as num?)?.toInt() ?? 0,
      badgeLabel: map['badgeLabel']?.toString() ?? 'SALE',
      endsAt: DateTime.tryParse(map['endsAt']?.toString() ?? '') ??
          DateTime.now().add(const Duration(hours: 4)),
    );
  }
}

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.shortName,
    required this.category,
    required this.tags,
    required this.imageAsset,
    required this.dailyPrice,
    required this.weeklyPrice,
    required this.monthlyPrice,
    required this.securityDeposit,
    required this.rating,
    required this.reviewCountLabel,
    required this.inStock,
    required this.description,
    required this.specifications,
    required this.ownerName,
    required this.ownerLocation,
    required this.reviews,
    this.providerId = '',
    this.categoryId = '',
    this.images = const [],
    this.blockedDates = const {},
    this.bookedDates = const {},
    this.bookingCount = 0,
    this.originalDailyPrice,
    this.saleBadgeLabel,
    this.valueBadgeLabel,
    this.isFlashSale = false,
    this.isTopValueDeal = false,
    this.status = 'live',
    this.cities = const [],
    this.imageSource,
  });

  final String id;
  final String name;
  final String shortName;
  final String category;
  final List<String> tags;
  final String imageAsset;
  final int dailyPrice;
  final int weeklyPrice;
  final int monthlyPrice;
  final int securityDeposit;
  final double rating;
  final String reviewCountLabel;
  final bool inStock;
  final String description;
  final Map<String, String> specifications;
  final String ownerName;
  final String ownerLocation;
  final List<ProductReview> reviews;
  final String providerId;
  final String categoryId;
  final List<String> images;
  final Set<String> blockedDates;
  final Set<String> bookedDates;
  final int bookingCount;
  final int? originalDailyPrice;
  final String? saleBadgeLabel;
  final String? valueBadgeLabel;
  final bool isFlashSale;
  final bool isTopValueDeal;
  final String status;
  final List<String> cities;
  final String? imageSource;

  /// True when the listing is active/live and can be rented or viewed.
  bool get isLiveListing {
    final s = status.trim().toLowerCase();
    return s.isEmpty || s == 'live' || s == 'active' || s == 'approved';
  }

  /// True if the product is available in [city] (or serves all cities).
  bool isAvailableInCity(String city) {
    final target = city.trim().toLowerCase();
    if (target.isEmpty || cities.isEmpty) return true;
    return cities.any((c) => c.trim().toLowerCase() == target) ||
        ownerLocation.trim().toLowerCase().contains(target);
  }

  /// True only for seeded/illustrative AI-generated photos; clears automatically
  /// once a real provider uploads their own listing photos.
  bool get isAiGenerated => imageSource == 'ai-generated';

  bool isDateUnavailable(DateTime day) {
    final key =
        '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    return blockedDates.contains(key) || bookedDates.contains(key);
  }

  int priceForPlan(RentalPlanType plan) {
    switch (plan) {
      case RentalPlanType.days:
        return dailyPrice;
      case RentalPlanType.week:
        return weeklyPrice;
      case RentalPlanType.month:
        return monthlyPrice;
    }
  }

  String unitForPlan(RentalPlanType plan) {
    switch (plan) {
      case RentalPlanType.days:
        return 'day';
      case RentalPlanType.week:
        return 'week';
      case RentalPlanType.month:
        return 'month';
    }
  }

  factory Product.fromFirestore(String id, Map<String, dynamic> map) {
    final rawImages = (map['images'] as List?)
            ?.map((e) => e.toString())
            .where((u) => u.startsWith('http'))
            .toList() ??
        const <String>[];
    final fallbackUrl = map['imageUrl']?.toString() ?? '';
    final primaryImage = rawImages.isNotEmpty
        ? rawImages.first
        : (fallbackUrl.startsWith('http') ? fallbackUrl : '');

    final rawSpecs = map['specifications'];
    final specs = <String, String>{};
    if (rawSpecs is Map) {
      for (final entry in rawSpecs.entries) {
        specs[entry.key.toString()] = entry.value.toString();
      }
    }

    final reviewCount = (map['reviewCount'] as num?)?.toInt() ?? 0;
    final title = map['title']?.toString() ?? 'Product';
    final daily = (map['pricePerDay'] as num?)?.toInt() ?? 0;

    return Product(
      id: id,
      name: title,
      shortName: (map['shortName']?.toString().trim().isNotEmpty ?? false)
          ? map['shortName'].toString()
          : title,
      category: map['categoryName']?.toString() ?? '',
      categoryId: map['categoryId']?.toString() ?? '',
      tags: List<String>.from(map['tags'] ?? const []),
      imageAsset: primaryImage,
      images: rawImages.isNotEmpty
          ? rawImages
          : (primaryImage.isNotEmpty ? [primaryImage] : const []),
      dailyPrice: daily,
      weeklyPrice: (map['pricePerWeek'] as num?)?.toInt() ?? (daily * 6),
      monthlyPrice: (map['pricePerMonth'] as num?)?.toInt() ?? (daily * 22),
      securityDeposit: (map['depositAmount'] as num?)?.toInt() ?? 0,
      rating: (map['rating'] as num?)?.toDouble() ?? 5.0,
      reviewCountLabel: reviewCount == 0 ? 'New' : '$reviewCount reviews',
      inStock: (map['available'] as bool? ?? true) &&
          ((map['stock'] as num?)?.toInt() ?? 1) > 0,
      description: map['description']?.toString() ?? '',
      specifications: specs,
      ownerName: map['providerName']?.toString() ?? 'Verified Provider',
      ownerLocation: map['ownerLocation']?.toString() ?? 'India',
      providerId: map['providerId']?.toString() ?? '',
      blockedDates: Set<String>.from(map['blockedDates'] ?? const []),
      bookedDates: Set<String>.from(map['bookedDates'] ?? const []),
      bookingCount: (map['bookingCount'] as num?)?.toInt() ?? 0,
      originalDailyPrice: (map['originalDailyPrice'] as num?)?.toInt(),
      saleBadgeLabel: map['saleBadgeLabel']?.toString(),
      valueBadgeLabel: map['valueBadgeLabel']?.toString(),
      isFlashSale: map['isFlashSale'] as bool? ?? false,
      isTopValueDeal: map['isTopValueDeal'] as bool? ?? false,
      status: map['status']?.toString() ?? 'live',
      cities: List<String>.from(map['cities'] ?? const []),
      imageSource: map['imageSource']?.toString().trim(),
      reviews: const [],
    );
  }
}
