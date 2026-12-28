import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/firestore_quota_guard.dart';

/// Indian States & Union Territories mapped to major cities.
/// Used as default when Firestore `app_config/india_locations` has not been configured.
const Map<String, List<String>> kIndiaStatesAndCities = {
  'Andaman and Nicobar Islands': ['Port Blair', 'Diglipur', 'Rangat'],
  'Andhra Pradesh': [
    'Visakhapatnam',
    'Vijayawada',
    'Guntur',
    'Nellore',
    'Kurnool',
    'Tirupati',
    'Rajahmundry',
    'Kakinada',
    'Anantapur',
  ],
  'Arunachal Pradesh': ['Itanagar', 'Naharlagun', 'Pasighat', 'Tawang'],
  'Assam': ['Guwahati', 'Silchar', 'Dibrugarh', 'Jorhat', 'Tezpur', 'Nagaon'],
  'Bihar': ['Patna', 'Gaya', 'Bhagalpur', 'Muzaffarpur', 'Darbhanga', 'Purnia'],
  'Chandigarh': ['Chandigarh'],
  'Chhattisgarh': ['Raipur', 'Bhilai', 'Bilaspur', 'Korba', 'Durg'],
  'Dadra and Nagar Haveli and Daman and Diu': ['Daman', 'Diu', 'Silvassa'],
  'Delhi': ['New Delhi', 'North Delhi', 'South Delhi', 'Dwarka', 'Rohini'],
  'Goa': ['Panaji', 'Margao', 'Vasco da Gama', 'Mapusa', 'Ponda'],
  'Gujarat': [
    'Ahmedabad',
    'Surat',
    'Vadodara',
    'Rajkot',
    'Bhavnagar',
    'Jamnagar',
    'Gandhinagar',
    'Junagadh',
  ],
  'Haryana': [
    'Gurugram',
    'Faridabad',
    'Panipat',
    'Ambala',
    'Karnal',
    'Hisar',
    'Rohtak',
  ],
  'Himachal Pradesh': ['Shimla', 'Dharamshala', 'Mandi', 'Solan', 'Kullu'],
  'Jammu and Kashmir': ['Srinagar', 'Jammu', 'Anantnag', 'Baramulla', 'Udhampur'],
  'Jharkhand': ['Ranchi', 'Jamshedpur', 'Dhanbad', 'Bokaro', 'Hazaribagh'],
  'Karnataka': [
    'Bengaluru',
    'Mysuru',
    'Mangaluru',
    'Hubballi',
    'Belagavi',
    'Kalaburagi',
    'Udupi',
  ],
  'Kerala': [
    'Kochi',
    'Thiruvananthapuram',
    'Kozhikode',
    'Thrissur',
    'Kollam',
    'Kannur',
  ],
  'Ladakh': ['Leh', 'Kargil'],
  'Lakshadweep': ['Kavaratti', 'Agatti'],
  'Madhya Pradesh': [
    'Indore',
    'Bhopal',
    'Jabalpur',
    'Gwalior',
    'Ujjain',
    'Sagar',
  ],
  'Maharashtra': [
    'Mumbai',
    'Pune',
    'Nagpur',
    'Nashik',
    'Thane',
    'Aurangabad',
    'Solapur',
    'Kolhapur',
    'Navi Mumbai',
  ],
  'Manipur': ['Imphal', 'Thoubal', 'Bishnupur'],
  'Meghalaya': ['Shillong', 'Tura', 'Jowai'],
  'Mizoram': ['Aizawl', 'Lunglei', 'Champhai'],
  'Nagaland': ['Kohima', 'Dimapur', 'Mokokchung'],
  'Odisha': ['Bhubaneswar', 'Cuttack', 'Rourkela', 'Puri', 'Sambalpur'],
  'Puducherry': ['Puducherry', 'Karaikal', 'Yanam', 'Mahe'],
  'Punjab': ['Ludhiana', 'Amritsar', 'Jalandhar', 'Patiala', 'Mohali', 'Bathinda'],
  'Rajasthan': [
    'Jaipur',
    'Jodhpur',
    'Udaipur',
    'Kota',
    'Ajmer',
    'Bikaner',
  ],
  'Sikkim': ['Gangtok', 'Namchi', 'Gyalshing'],
  'Tamil Nadu': [
    'Chennai',
    'Coimbatore',
    'Madurai',
    'Tiruchirappalli',
    'Salem',
    'Vellore',
    'Erode',
  ],
  'Telangana': ['Hyderabad', 'Warangal', 'Nizamabad', 'Khammam', 'Karimnagar'],
  'Tripura': ['Agartala', 'Udaipur', 'Dharmanagar'],
  'Uttar Pradesh': [
    'Lucknow',
    'Noida',
    'Ghaziabad',
    'Kanpur',
    'Agra',
    'Varanasi',
    'Prayagraj',
    'Meerut',
  ],
  'Uttarakhand': ['Dehradun', 'Haridwar', 'Rishikesh', 'Haldwani', 'Nainital'],
  'West Bengal': ['Kolkata', 'Howrah', 'Siliguri', 'Durgapur', 'Asansol'],
};

/// Loads India State -> Cities map from Firestore `app_config/india_locations` (24h TTL)
/// when available, falling back to [kIndiaStatesAndCities].
final indiaLocationsProvider = FutureProvider<Map<String, List<String>>>((ref) async {
  if (Firebase.apps.isEmpty) return kIndiaStatesAndCities;
  try {
    final parsed = await FirestoreQuotaGuard.getDocCached<Map<String, List<String>>>(
      cacheKey: 'app_config_india_locations',
      ttl: FirestoreCacheTtl.indiaLocations,
      docRef: FirebaseFirestore.instance
          .collection('app_config')
          .doc('india_locations'),
      mapSnapshot: (doc) {
        final data = doc.data();
        final rawStates = data?['states'];
        if (rawStates is Map && rawStates.isNotEmpty) {
          final result = <String, List<String>>{};
          rawStates.forEach((key, value) {
            final stateName = key.toString().trim();
            if (stateName.isEmpty || value is! List) return;
            final cities = value
                .map((e) => e.toString().trim())
                .where((c) => c.isNotEmpty)
                .toList()
              ..sort();
            if (cities.isNotEmpty) {
              result[stateName] = cities;
            }
          });
          if (result.isNotEmpty) return result;
        }
        return null;
      },
    );
    if (parsed != null && parsed.isNotEmpty) return parsed;
  } catch (_) {
    // Fall back to bundled constants when app_config/india_locations is absent or quota-blocked.
  }
  return kIndiaStatesAndCities;
});

const List<String> kDefaultActiveCities = [
  'Ahmedabad',
  'Bengaluru',
  'Chennai',
  'Delhi',
  'Hyderabad',
  'Jaipur',
  'Kolkata',
  'Mumbai',
  'Pune',
  'Surat',
];

/// Active managed cities from Firestore `app_config/cities` (sorted A–Z).
/// Falls back to [kDefaultActiveCities] when offline or unseeded.
final activeCitiesProvider = FutureProvider<List<String>>((ref) async {
  if (Firebase.apps.isEmpty) return kDefaultActiveCities;
  try {
    final parsed = await FirestoreQuotaGuard.getDocCached<List<String>>(
      cacheKey: 'app_config_cities_active',
      ttl: FirestoreCacheTtl.indiaLocations,
      docRef: FirebaseFirestore.instance.collection('app_config').doc('cities'),
      mapSnapshot: (doc) {
        final rawItems = doc.data()?['items'];
        if (rawItems is! List || rawItems.isEmpty) return null;
        final names = <String>[];
        for (final entry in rawItems) {
          if (entry is Map && entry['active'] != false) {
            final name = (entry['name'] ?? '').toString().trim();
            if (name.isNotEmpty) names.add(name);
          } else if (entry is String && entry.trim().isNotEmpty) {
            names.add(entry.trim());
          }
        }
        names.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        return names.isEmpty ? null : names;
      },
    );
    if (parsed != null && parsed.isNotEmpty) return parsed;
  } catch (_) {
    // Graceful fallback to default cities when offline or quota-limited.
  }
  return kDefaultActiveCities;
});
