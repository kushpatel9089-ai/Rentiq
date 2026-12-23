import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../core/services/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../models/provider_listing.dart';

/// Swappable repository for provider listings backed by Firestore + Render API.
abstract class ListingsRepository {
  Stream<List<ProviderListing>> watchProviderListings(String providerId);
  Future<ProviderListing> createListing({
    required String providerId,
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
  });
  Future<void> setListingAvailable(String listingId, bool available);
  Future<void> updateBlockedDates(String listingId, List<String> blockedDates);
  Future<void> updateListingPhotos({
    required String listingId,
    required List<String> keptUrls,
    required List<String> removedUrls,
  });
}

class FirestoreApiListingsRepository implements ListingsRepository {
  FirestoreApiListingsRepository(this._apiClient, [FirebaseFirestore? firestore])
      : _firestore = firestore;

  final ApiClient _apiClient;
  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<ProviderListing>> watchProviderListings(String providerId) {
    if (providerId.isEmpty || Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    return _db
        .collection('products')
        .where('providerId', isEqualTo: providerId)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => ProviderListing.fromFirestore(d.id, d.data()))
          .toList();
      return list;
    });
  }

  @override
  Future<ProviderListing> createListing({
    required String providerId,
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
    final uploadedUrls = <String>[];
    final total = photoBytesList.length;

    for (var i = 0; i < total; i++) {
      final url = await StorageService.uploadProductPhoto(
        providerId: providerId,
        bytes: photoBytesList[i],
        index: i,
        onProgress: (itemProgress) {
          if (onUploadProgress != null && total > 0) {
            onUploadProgress(((i + itemProgress) / total).clamp(0.0, 0.95));
          }
        },
      );
      uploadedUrls.add(url);
    }

    onUploadProgress?.call(0.98);
    final res = await _apiClient.post(
      '/provider/products',
      retry: false,
      body: {
        'title': title,
        'categoryId': categoryId,
        'categoryName': categoryName,
        if (customCategory != null && customCategory.trim().isNotEmpty)
          'customCategory': customCategory.trim(),
        'description': description,
        'pricePerDay': dailyRate,
        'depositAmount': depositAmount,
        'stock': 1,
        'isDraft': false,
        'instantBooking': instantBooking,
        'images': uploadedUrls,
      },
    );
    onUploadProgress?.call(1.0);
    return ProviderListing.fromFirestore(res['id']?.toString() ?? '', res);
  }

  @override
  Future<void> setListingAvailable(String listingId, bool available) async {
    await _apiClient.patch(
      '/provider/products/$listingId',
      body: {'available': available},
    );
  }

  @override
  Future<void> updateBlockedDates(
    String listingId,
    List<String> blockedDates,
  ) async {
    await _apiClient.patch(
      '/provider/products/$listingId',
      body: {'blockedDates': blockedDates},
    );
  }

  @override
  Future<void> updateListingPhotos({
    required String listingId,
    required List<String> keptUrls,
    required List<String> removedUrls,
  }) async {
    await _apiClient.patch(
      '/provider/products/$listingId',
      body: {'images': keptUrls},
    );
    for (final removed in removedUrls) {
      await StorageService.deleteByUrl(removed);
    }
  }
}
