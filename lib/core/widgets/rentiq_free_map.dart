import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_spacing.dart';
import '../services/api_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_typography.dart';

/// Default free raster tile URL (NOT tile.openstreetmap.org, zero API key, OSM data).
/// Override anytime via Firestore `app_config/public.map.tileUrl`.
const String kDefaultFreeMapTileUrl =
    'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png';

const String kDefaultMapAttribution = '© OpenStreetMap contributors · © CARTO';

/// Computes estimated route marker progress in [0.0, 1.0] from timestamps.
/// Never represents live GPS — always labeled as estimated progress in UI.
double computeEstimatedRouteProgress({
  required DateTime? confirmedAt,
  required DateTime? etaAt,
  DateTime? now,
  bool isCancelled = false,
}) {
  if (isCancelled) return 0.0;
  if (confirmedAt == null || etaAt == null) return 0.15;
  final totalMs = etaAt.difference(confirmedAt).inMilliseconds;
  if (totalMs <= 0) return 1.0;
  final current = now ?? DateTime.now().toUtc();
  final elapsedMs = current.difference(confirmedAt).inMilliseconds;
  return (elapsedMs / totalMs).clamp(0.05, 0.98);
}

/// Interpolates a point along a polyline by normalized progress [0..1].
LatLng interpolatePolyline(List<LatLng> points, double t) {
  if (points.isEmpty) return const LatLng(19.0760, 72.8777);
  if (points.length == 1 || t <= 0) return points.first;
  if (t >= 1) return points.last;

  final totalSegments = points.length - 1;
  final scaled = t * totalSegments;
  final idx = scaled.floor().clamp(0, totalSegments - 1);
  final localT = scaled - idx;
  final a = points[idx];
  final b = points[idx + 1];
  return LatLng(
    a.latitude + (b.latitude - a.latitude) * localT,
    a.longitude + (b.longitude - a.longitude) * localT,
  );
}

/// Reusable free map widget with OpenStreetMap / CARTO attribution,
/// route polyline support, pickup/drop markers, and graceful offline styling.
class RentiqFreeMap extends StatelessWidget {
  const RentiqFreeMap({
    super.key,
    required this.center,
    this.zoom = 13,
    this.tileUrl = kDefaultFreeMapTileUrl,
    this.markers = const [],
    this.polylinePoints = const [],
    this.controller,
    this.onPositionChanged,
    this.interactive = true,
    this.attributionText = kDefaultMapAttribution,
    this.showEstimatedBadge = false,
  });

  final LatLng center;
  final double zoom;
  final String tileUrl;
  final List<Marker> markers;
  final List<LatLng> polylinePoints;
  final MapController? controller;
  final void Function(MapCamera camera, bool hasGesture)? onPositionChanged;
  final bool interactive;
  final String attributionText;
  final bool showEstimatedBadge;

  @override
  Widget build(BuildContext context) {
    final safeTileUrl = tileUrl.trim().isNotEmpty
        ? tileUrl.trim()
        : kDefaultFreeMapTileUrl;

    return Stack(
      children: [
        FlutterMap(
          mapController: controller,
          options: MapOptions(
            initialCenter: center,
            initialZoom: zoom,
            onPositionChanged: onPositionChanged,
            interactionOptions: InteractionOptions(
              flags: interactive ? InteractiveFlag.all : InteractiveFlag.none,
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: safeTileUrl,
              subdomains: const ['a', 'b', 'c', 'd'],
              userAgentPackageName: 'com.rentiq.rentiq',
              errorTileCallback: (_, _, _) {},
            ),
            if (polylinePoints.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: polylinePoints,
                    strokeWidth: 4.0,
                    color: AppColors.primaryBlue,
                  ),
                ],
              ),
            if (markers.isNotEmpty) MarkerLayer(markers: markers),
          ],
        ),
        if (showEstimatedBadge)
          Positioned(
            top: 10,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.surface.withValues(alpha: 0.94),
                borderRadius: AppRadius.brPill,
                border: Border.all(color: AppColors.policyCardBorder),
                boxShadow: AppShadows.cardSubtle,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.route_rounded,
                    size: 13,
                    color: AppColors.primaryBlue,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Estimated progress · Not live GPS',
                    style: AppTypography.caption(color: AppColors.textPrimary)
                        .copyWith(fontSize: 10.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        Positioned(
          right: 6,
          bottom: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              attributionText,
              style: AppTypography.caption(color: AppColors.textSecondary)
                  .copyWith(fontSize: 9.0),
            ),
          ),
        ),
      ],
    );
  }
}

/// Result returned from [showMapLocationPicker].
class PickedMapLocation {
  const PickedMapLocation({
    required this.lat,
    required this.lng,
    this.displayName = '',
    this.city = '',
    this.state = '',
    this.area = '',
    this.street = '',
    this.pincode = '',
  });

  final double lat;
  final double lng;
  final String displayName;
  final String city;
  final String state;
  final String area;
  final String street;
  final String pincode;
}

/// Full-screen draggable-pin map picker with submit-only Nominatim search
/// (no autocomplete per OSM policy) and 600ms debounced reverse geocoding.
Future<PickedMapLocation?> showMapLocationPicker(
  BuildContext context, {
  double initialLat = 19.0760,
  double initialLng = 72.8777,
  String title = 'Select Location on Map',
}) {
  return Navigator.of(context).push<PickedMapLocation>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _MapLocationPickerScreen(
        initialLat: initialLat,
        initialLng: initialLng,
        title: title,
      ),
    ),
  );
}

class _MapLocationPickerScreen extends ConsumerStatefulWidget {
  const _MapLocationPickerScreen({
    required this.initialLat,
    required this.initialLng,
    required this.title,
  });

  final double initialLat;
  final double initialLng;
  final String title;

  @override
  ConsumerState<_MapLocationPickerScreen> createState() =>
      _MapLocationPickerScreenState();
}

class _MapLocationPickerScreenState
    extends ConsumerState<_MapLocationPickerScreen> {
  final MapController _mapCtrl = MapController();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _reverseTimer;
  late LatLng _pin;
  bool _isSearching = false;
  bool _isReversing = false;
  PickedMapLocation? _resolved;
  String _statusText = 'Move the map to place the pin';

  @override
  void initState() {
    super.initState();
    _pin = LatLng(widget.initialLat, widget.initialLng);
    _scheduleReverse(_pin);
  }

  @override
  void dispose() {
    _reverseTimer?.cancel();
    _searchCtrl.dispose();
    _mapCtrl.dispose();
    super.dispose();
  }

  void _scheduleReverse(LatLng pos) {
    _reverseTimer?.cancel();
    _reverseTimer = Timer(const Duration(milliseconds: 650), () {
      _reverseGeocode(pos);
    });
  }

  Future<void> _reverseGeocode(LatLng pos) async {
    if (!mounted) return;
    setState(() => _isReversing = true);
    try {
      final res = await ref.read(apiClientProvider).post(
        '/geo/reverse',
        body: {'lat': pos.latitude, 'lng': pos.longitude},
      );
      if (!mounted) return;
      final found = res['found'] == true && res['result'] is Map;
      if (found) {
        final r = Map<String, dynamic>.from(res['result'] as Map);
        setState(() {
          _resolved = PickedMapLocation(
            lat: pos.latitude,
            lng: pos.longitude,
            displayName: r['displayName']?.toString() ?? '',
            city: r['city']?.toString() ?? '',
            state: r['state']?.toString() ?? '',
            area: r['area']?.toString() ?? '',
            street: r['street']?.toString() ?? '',
            pincode: r['pincode']?.toString() ?? '',
          );
          _statusText = _resolved!.displayName.isNotEmpty
              ? _resolved!.displayName
              : '${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}';
          _isReversing = false;
        });
      } else {
        setState(() {
          _resolved = PickedMapLocation(lat: pos.latitude, lng: pos.longitude);
          _statusText =
              'Address lookup unavailable — you can still confirm this pin and type your address.';
          _isReversing = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _resolved = PickedMapLocation(lat: pos.latitude, lng: pos.longitude);
        _statusText =
            'Pin selected (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}). Address can be entered manually.';
        _isReversing = false;
      });
    }
  }

  Future<void> _submitSearch() async {
    final query = _searchCtrl.text.trim();
    if (query.length < 3 || _isSearching) return;
    setState(() => _isSearching = true);
    try {
      final res = await ref.read(apiClientProvider).post(
        '/geo/search',
        body: {'query': query, 'limit': 1},
      );
      final list = (res['results'] as List?) ?? const [];
      if (!mounted) return;
      if (list.isNotEmpty && list.first is Map) {
        final item = Map<String, dynamic>.from(list.first as Map);
        final lat = (item['lat'] as num?)?.toDouble();
        final lng = (item['lng'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          final target = LatLng(lat, lng);
          _pin = target;
          _mapCtrl.move(target, 15);
          setState(() {
            _resolved = PickedMapLocation(
              lat: lat,
              lng: lng,
              displayName: item['displayName']?.toString() ?? query,
              city: item['city']?.toString() ?? '',
              state: item['state']?.toString() ?? '',
              area: item['area']?.toString() ?? '',
              pincode: item['pincode']?.toString() ?? '',
            );
            _statusText = _resolved!.displayName;
          });
        }
      } else {
        setState(() {
          _statusText = 'No location found for "$query". Try moving the pin.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusText = 'Search unavailable right now. Drag the map to place the pin.';
      });
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: Text(
          widget.title,
          style: AppTypography.cardTitle().copyWith(fontSize: 16.5),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenH,
              8,
              AppSpacing.screenH,
              8,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _submitSearch(),
                    decoration: InputDecoration(
                      hintText: 'Search area or pincode (press Search)',
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: AppColors.surface,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: AppRadius.brPill,
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _isSearching ? null : _submitSearch,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    shape: const StadiumBorder(),
                    minimumSize: const Size(52, 46),
                  ),
                  child: _isSearching
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.surface,
                          ),
                        )
                      : const Text('Go'),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                RentiqFreeMap(
                  center: _pin,
                  zoom: 14,
                  controller: _mapCtrl,
                  onPositionChanged: (camera, hasGesture) {
                    if (hasGesture) {
                      _pin = camera.center;
                      _scheduleReverse(_pin);
                    }
                  },
                ),
                const Center(
                  child: IgnorePointer(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 34),
                      child: Icon(
                        Icons.location_pin,
                        size: 46,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.borderLight)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.place_outlined,
                        color: AppColors.primaryBlue,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _isReversing ? 'Looking up address...' : _statusText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop(
                        _resolved ??
                            PickedMapLocation(
                              lat: _pin.latitude,
                              lng: _pin.longitude,
                            ),
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Confirm Pin Location'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
