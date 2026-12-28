import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/indian_locations.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_typography.dart';

const String _kLastDetectedLocationKey = 'rentiq_last_detected_location';

/// Opens Rentiq's full-height themed Location Picker matching the layout:
/// Search bar -> "Use current location" GPS card -> Popular cities 2-row grid
/// -> Alphabetical "All cities" list.
Future<String?> showRentiqLocationPicker(
  BuildContext context, {
  required String currentCity,
  List<String>? allowedCities,
  Future<DetectedLocation> Function()? detectLocationOverride,
}) {
  final sourceCities = (allowedCities != null && allowedCities.isNotEmpty)
      ? allowedCities.toSet().toList()
      : <String>{
          'Delhi NCR',
          for (final list in IndianLocations.statesAndCities.values) ...list,
        }.toList();
  final allCities = sourceCities
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
    builder: (_) => _LocationPickerSheet(
      currentCity: currentCity,
      allCities: allCities,
      restrictPopularToAll: allowedCities != null && allowedCities.isNotEmpty,
      detectLocationOverride: detectLocationOverride,
    ),
  );
}

enum _CityLandmarkKind {
  delhiGate,
  mumbaiGateway,
  kolkataMemorial,
  bengaluruSoudha,
  hyderabadCharminar,
  chandigarhHand,
  cityGeneric,
}

class _PopularCitySpec {
  const _PopularCitySpec(this.name, this.kind);
  final String name;
  final _CityLandmarkKind kind;
}

const List<_PopularCitySpec> _popularCities = [
  _PopularCitySpec('Delhi NCR', _CityLandmarkKind.delhiGate),
  _PopularCitySpec('Mumbai', _CityLandmarkKind.mumbaiGateway),
  _PopularCitySpec('Kolkata', _CityLandmarkKind.kolkataMemorial),
  _PopularCitySpec('Bengaluru', _CityLandmarkKind.bengaluruSoudha),
  _PopularCitySpec('Hyderabad', _CityLandmarkKind.hyderabadCharminar),
  _PopularCitySpec('Chandigarh', _CityLandmarkKind.chandigarhHand),
  _PopularCitySpec('Ahmedabad', _CityLandmarkKind.cityGeneric),
  _PopularCitySpec('Pune', _CityLandmarkKind.cityGeneric),
  _PopularCitySpec('Chennai', _CityLandmarkKind.cityGeneric),
  _PopularCitySpec('Jaipur', _CityLandmarkKind.cityGeneric),
  _PopularCitySpec('Surat', _CityLandmarkKind.cityGeneric),
  _PopularCitySpec('Kochi', _CityLandmarkKind.cityGeneric),
];

class _LocationPickerSheet extends StatefulWidget {
  const _LocationPickerSheet({
    required this.currentCity,
    required this.allCities,
    this.restrictPopularToAll = false,
    this.detectLocationOverride,
  });

  final String currentCity;
  final List<String> allCities;
  final bool restrictPopularToAll;
  final Future<DetectedLocation> Function()? detectLocationOverride;

  @override
  State<_LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<_LocationPickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  bool _detecting = false;
  String? _detectedSubtitle;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _loadLastDetected();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLastDetected() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_kLastDetectedLocationKey)?.trim() ?? '';
      if (saved.isNotEmpty && mounted) {
        setState(() => _detectedSubtitle = saved);
      }
    } catch (_) {}
  }

  Future<void> _handleUseCurrentLocation() async {
    if (_detecting) return;

    // Show short explanation before triggering the OS permission prompt.
    if (widget.detectLocationOverride == null) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dCtx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.brLg),
          title: Text('Use your location?', style: AppTypography.sectionTitle()),
          content: Text(
            'Rentiq uses your location to show products near you. Only your city name is saved.',
            style: AppTypography.bodySmall(color: AppColors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(false),
              child: const Text('Not now'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: AppColors.surface,
              ),
              onPressed: () => Navigator.of(dCtx).pop(true),
              child: const Text('Allow'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }

    setState(() {
      _detecting = true;
      _errorText = null;
    });
    try {
      final detector =
          widget.detectLocationOverride ?? LocationService.detectCurrentLocation;
      final detected = await detector();
      final supported = widget.allCities
          .where((c) => c.toLowerCase() == detected.city.toLowerCase())
          .firstOrNull;
      final subtitle = detected.subtitleLabel.isNotEmpty
          ? detected.subtitleLabel
          : '${detected.city}, India';
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_kLastDetectedLocationKey, subtitle);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _detecting = false;
        _detectedSubtitle = subtitle;
      });
      if (supported == null && widget.detectLocationOverride == null) {
        setState(() {
          _errorText =
              'Detected "${detected.city}", which is not in our supported list yet. Please choose a nearby city below.';
        });
        return;
      }
      Navigator.of(context).pop(supported ?? detected.city);
    } on LocationServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _detecting = false;
        _errorText = e.message;
      });
      if (e.code == 'PERMISSION_DENIED_FOREVER') {
        await showDialog<void>(
          context: context,
          builder: (dCtx) => AlertDialog(
            backgroundColor: AppColors.surface,
            title: const Text('Permission Required'),
            content: const Text(
              'Location permission is permanently denied. Open app settings to allow location, or pick your city manually.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(),
                child: const Text('Choose manually'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(dCtx).pop();
                  LocationService.openAppSettings();
                },
                child: const Text('Open settings'),
              ),
            ],
          ),
        );
      } else if (e.code == 'LOCATION_DISABLED') {
        await showDialog<void>(
          context: context,
          builder: (dCtx) => AlertDialog(
            backgroundColor: AppColors.surface,
            title: const Text('Location Services Off'),
            content: const Text(
              'Turn on GPS / Location services to detect your city automatically, or pick your city manually.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(),
                child: const Text('Choose manually'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(dCtx).pop();
                  LocationService.openLocationSettings();
                },
                child: const Text('Open location settings'),
              ),
            ],
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _detecting = false;
        _errorText = 'Could not detect your current location. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final lowerAll = widget.allCities.map((e) => e.toLowerCase()).toSet();
    final basePopular = widget.restrictPopularToAll
        ? _popularCities
            .where((c) => lowerAll.contains(c.name.toLowerCase()))
            .toList()
        : _popularCities;
    final filteredPopular = q.isEmpty
        ? basePopular
        : basePopular
            .where((c) => c.name.toLowerCase().contains(q))
            .toList();
    final filteredAll = q.isEmpty
        ? widget.allCities
        : widget.allCities.where((c) => c.toLowerCase().contains(q)).toList();

    final sheetHeight = MediaQuery.sizeOf(context).height * 0.92;

    return SizedBox(
      height: sheetHeight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top header: down chevron + bold "Location"
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, AppSpacing.screenH, 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 30,
                    color: AppColors.textPrimary,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 2),
                Text(
                  'Location',
                  style: AppTypography.headlineMedium(
                    color: AppColors.textPrimary,
                  ).copyWith(fontSize: 21, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),

          // Pill search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenH,
              4,
              AppSpacing.screenH,
              14,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.pageBg,
                borderRadius: AppRadius.brPill,
                border: Border.all(color: AppColors.borderLight),
              ),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                style: AppTypography.body(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Search city, area or locality',
                  hintStyle: AppTypography.body(color: AppColors.textMuted),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 19,
                            color: AppColors.textMuted,
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
              ),
            ),
          ),

          // Scrollable content: GPS card + Popular cities 2-row grid + All cities
          Expanded(
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                // "Use current location" card
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.screenH,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Material(
                          color: AppColors.lavenderPayable.withValues(alpha: 0.55),
                          borderRadius: AppRadius.brLg,
                          child: InkWell(
                            borderRadius: AppRadius.brLg,
                            onTap: _handleUseCurrentLocation,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: AppRadius.brLg,
                                border: Border.all(
                                  color: AppColors.primaryBlue
                                      .withValues(alpha: 0.65),
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: Center(
                                      child: _detecting
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.2,
                                                color: AppColors.primaryBlue,
                                              ),
                                            )
                                          : const _GpsPulseDot(),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _detecting
                                              ? 'Detecting location...'
                                              : 'Use current location',
                                          style: AppTypography.cardTitle(
                                            color: AppColors.textPrimary,
                                          ).copyWith(fontSize: 15),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _detectedSubtitle ??
                                              'Tap to detect your city via GPS',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.bodySmall(
                                            color: AppColors.textSecondary,
                                          ).copyWith(fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppColors.primaryBlue,
                                    size: 22,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (_errorText != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.dangerSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _errorText!,
                              style: AppTypography.caption(
                                color: AppColors.dangerRed,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // Popular cities 2-row horizontal grid (peeks 3rd/4th column)
                if (filteredPopular.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenH,
                        22,
                        AppSpacing.screenH,
                        12,
                      ),
                      child: Text(
                        'Popular cities',
                        style: AppTypography.sectionTitle(
                          color: AppColors.textPrimary,
                        ).copyWith(fontSize: 17.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 228,
                      child: GridView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.screenH,
                        ),
                        itemCount: filteredPopular.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.98,
                        ),
                        itemBuilder: (_, idx) {
                          final spec = filteredPopular[idx];
                          final isSelected = spec.name.toLowerCase() ==
                              widget.currentCity.toLowerCase();
                          return _PopularCityTile(
                            spec: spec,
                            isSelected: isSelected,
                            onTap: () => Navigator.of(context).pop(spec.name),
                          );
                        },
                      ),
                    ),
                  ),
                ],

                // All cities header
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenH,
                      22,
                      AppSpacing.screenH,
                      6,
                    ),
                    child: Text(
                      'All cities',
                      style: AppTypography.sectionTitle(
                        color: AppColors.textPrimary,
                      ).copyWith(fontSize: 17.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),

                if (filteredAll.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.screenH,
                        vertical: 28,
                      ),
                      child: Center(
                        child: Text(
                          'No cities match "$_query"',
                          style: AppTypography.bodySmall(
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverList.separated(
                    itemCount: filteredAll.length,
                    separatorBuilder: (_, _) => const Divider(
                      height: 1,
                      indent: AppSpacing.screenH,
                      endIndent: AppSpacing.screenH,
                      color: AppColors.borderLight,
                    ),
                    itemBuilder: (_, idx) {
                      final city = filteredAll[idx];
                      final isSelected = city.toLowerCase() ==
                          widget.currentCity.toLowerCase();
                      return InkWell(
                        onTap: () => Navigator.of(context).pop(city),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.screenH,
                            vertical: 15,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  city,
                                  style: AppTypography.cardTitle(
                                    color: isSelected
                                        ? AppColors.primaryBlue
                                        : AppColors.textPrimary,
                                  ).copyWith(
                                    fontSize: 15.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (isSelected)
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.primaryBlue,
                                  size: 20,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GpsPulseDot extends StatelessWidget {
  const _GpsPulseDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primaryBlue.withValues(alpha: 0.16),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 10,
        height: 10,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.primaryBlue,
        ),
      ),
    );
  }
}

class _PopularCityTile extends StatelessWidget {
  const _PopularCityTile({
    required this.spec,
    required this.isSelected,
    required this.onTap,
  });

  final _PopularCitySpec spec;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? AppColors.lavenderPayable : AppColors.pageBg,
      borderRadius: AppRadius.brLg,
      child: InkWell(
        borderRadius: AppRadius.brLg,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: AppRadius.brLg,
            border: Border.all(
              color: isSelected
                  ? AppColors.primaryBlue
                  : AppColors.borderLight,
              width: isSelected ? 1.5 : 1.0,
            ),
            boxShadow: isSelected ? AppShadows.cardSubtle : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 48,
                height: 44,
                child: spec.kind == _CityLandmarkKind.cityGeneric
                    ? const Icon(
                        Icons.location_city_rounded,
                        size: 32,
                        color: AppColors.primaryBlue,
                      )
                    : CustomPaint(
                        painter: _LandmarkPainter(
                          kind: spec.kind,
                          color: AppColors.primaryBlue,
                        ),
                      ),
              ),
              const SizedBox(height: 6),
              Text(
                spec.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall(
                  color: isSelected
                      ? AppColors.primaryBlue
                      : AppColors.textPrimary,
                ).copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Minimalist line-art landmark silhouettes in Rentiq's primary royal blue.
class _LandmarkPainter extends CustomPainter {
  const _LandmarkPainter({required this.kind, required this.color});
  final _CityLandmarkKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;

    switch (kind) {
      case _CityLandmarkKind.delhiGate:
        // India Gate silhouette
        canvas.drawLine(Offset(w * 0.14, h * 0.9), Offset(w * 0.86, h * 0.9), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.22, h * 0.28, w * 0.56, h * 0.62), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.28, h * 0.16, w * 0.44, h * 0.12), p);
        final arch = Path()
          ..moveTo(w * 0.39, h * 0.9)
          ..lineTo(w * 0.39, h * 0.58)
          ..quadraticBezierTo(w * 0.5, h * 0.42, w * 0.61, h * 0.58)
          ..lineTo(w * 0.61, h * 0.9);
        canvas.drawPath(arch, p);
        canvas.drawLine(Offset(w * 0.22, h * 0.4), Offset(w * 0.78, h * 0.4), p);
      case _CityLandmarkKind.mumbaiGateway:
        // Gateway of India silhouette
        canvas.drawLine(Offset(w * 0.1, h * 0.9), Offset(w * 0.9, h * 0.9), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.16, h * 0.36, w * 0.68, h * 0.54), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.32, h * 0.2, w * 0.36, h * 0.16), p);
        final dome = Path()
          ..moveTo(w * 0.36, h * 0.2)
          ..quadraticBezierTo(w * 0.5, h * 0.05, w * 0.64, h * 0.2);
        canvas.drawPath(dome, p);
        final arch = Path()
          ..moveTo(w * 0.38, h * 0.9)
          ..lineTo(w * 0.38, h * 0.6)
          ..quadraticBezierTo(w * 0.5, h * 0.44, w * 0.62, h * 0.6)
          ..lineTo(w * 0.62, h * 0.9);
        canvas.drawPath(arch, p);
        canvas.drawLine(Offset(w * 0.27, h * 0.36), Offset(w * 0.27, h * 0.9), p);
        canvas.drawLine(Offset(w * 0.73, h * 0.36), Offset(w * 0.73, h * 0.9), p);
      case _CityLandmarkKind.kolkataMemorial:
        // Victoria Memorial silhouette
        canvas.drawLine(Offset(w * 0.08, h * 0.9), Offset(w * 0.92, h * 0.9), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.14, h * 0.52, w * 0.72, h * 0.38), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.32, h * 0.34, w * 0.36, h * 0.18), p);
        final dome = Path()
          ..moveTo(w * 0.34, h * 0.34)
          ..quadraticBezierTo(w * 0.5, h * 0.06, w * 0.66, h * 0.34);
        canvas.drawPath(dome, p);
        canvas.drawLine(Offset(w * 0.5, h * 0.08), Offset(w * 0.5, h * 0.18), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.16, h * 0.36, w * 0.1, h * 0.16), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.74, h * 0.36, w * 0.1, h * 0.16), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.42, h * 0.66, w * 0.16, h * 0.24), p);
      case _CityLandmarkKind.bengaluruSoudha:
        // Vidhana Soudha silhouette
        canvas.drawLine(Offset(w * 0.08, h * 0.9), Offset(w * 0.92, h * 0.9), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.12, h * 0.48, w * 0.76, h * 0.42), p);
        final mainDome = Path()
          ..moveTo(w * 0.34, h * 0.48)
          ..quadraticBezierTo(w * 0.5, h * 0.08, w * 0.66, h * 0.48);
        canvas.drawPath(mainDome, p);
        canvas.drawLine(Offset(w * 0.5, h * 0.12), Offset(w * 0.5, h * 0.24), p);
        for (final x in [0.22, 0.34, 0.46, 0.54, 0.66, 0.78]) {
          canvas.drawLine(Offset(w * x, h * 0.58), Offset(w * x, h * 0.9), p);
        }
      case _CityLandmarkKind.hyderabadCharminar:
        // Charminar silhouette
        canvas.drawLine(Offset(w * 0.12, h * 0.9), Offset(w * 0.88, h * 0.9), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.24, h * 0.34, w * 0.52, h * 0.56), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.22, h * 0.18, w * 0.09, h * 0.72), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.69, h * 0.18, w * 0.09, h * 0.72), p);
        canvas.drawCircle(Offset(w * 0.265, h * 0.14), w * 0.05, p);
        canvas.drawCircle(Offset(w * 0.735, h * 0.14), w * 0.05, p);
        final arch = Path()
          ..moveTo(w * 0.39, h * 0.9)
          ..lineTo(w * 0.39, h * 0.6)
          ..quadraticBezierTo(w * 0.5, h * 0.46, w * 0.61, h * 0.6)
          ..lineTo(w * 0.61, h * 0.9);
        canvas.drawPath(arch, p);
      case _CityLandmarkKind.chandigarhHand:
        // Open Hand Monument silhouette
        canvas.drawLine(Offset(w * 0.14, h * 0.9), Offset(w * 0.86, h * 0.9), p);
        canvas.drawLine(Offset(w * 0.5, h * 0.9), Offset(w * 0.5, h * 0.56), p);
        final hand = Path()
          ..moveTo(w * 0.32, h * 0.56)
          ..lineTo(w * 0.28, h * 0.36)
          ..quadraticBezierTo(w * 0.42, h * 0.28, w * 0.5, h * 0.14)
          ..lineTo(w * 0.58, h * 0.28)
          ..lineTo(w * 0.74, h * 0.3)
          ..lineTo(w * 0.62, h * 0.56)
          ..close();
        canvas.drawPath(hand, p);
      case _CityLandmarkKind.cityGeneric:
        break;
    }
  }

  @override
  bool shouldRepaint(_LandmarkPainter old) =>
      old.kind != kind || old.color != color;
}
