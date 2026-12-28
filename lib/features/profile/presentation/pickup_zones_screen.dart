import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/india_locations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_switch.dart';
import '../providers/profile_provider.dart';

/// Pickup & Delivery Zones settings screen synced with ProviderProfile.
class PickupZonesScreen extends ConsumerStatefulWidget {
  const PickupZonesScreen({super.key});

  @override
  ConsumerState<PickupZonesScreen> createState() => _PickupZonesScreenState();
}

class _PickupZonesScreenState extends ConsumerState<PickupZonesScreen> {
  final _formKey = GlobalKey<FormState>();
  String? _selectedCity;
  late double _radiusKm;
  late bool _sameDay;

  @override
  void initState() {
    super.initState();
    final p = ref.read(profileProvider);
    _selectedCity = p.pickupZone.trim().isEmpty ? null : p.pickupZone.trim();
    _radiusKm = p.serviceRadiusKm.toDouble().clamp(5, 30);
    _sameDay = p.sameDayHandoff;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final city = (_selectedCity ?? '').trim();
    if (city.isEmpty) return;
    try {
      await ref.read(profileProvider.notifier).updatePickupZones(
            zone: city,
            radiusKm: _radiusKm.round(),
            sameDayHandoff: _sameDay,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pickup & delivery zones updated.')),
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/provider-profile');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final citiesAsync = ref.watch(activeCitiesProvider);
    final cities = citiesAsync.value ?? kDefaultActiveCities;
    final dropdownValue = _selectedCity != null &&
            cities.any((c) => c.toLowerCase() == _selectedCity!.toLowerCase())
        ? cities.firstWhere(
            (c) => c.toLowerCase() == _selectedCity!.toLowerCase(),
          )
        : null;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Pickup & Delivery Zones',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go('/provider-profile'),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: AppSpacing.screenPadding.copyWith(top: 12, bottom: 20),
                child: Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Primary Service City',
                          style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        initialValue: dropdownValue,
                        isExpanded: true,
                        dropdownColor: AppColors.surface,
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppColors.textSecondary,
                        ),
                        decoration: InputDecoration(
                          hintText: citiesAsync.isLoading
                              ? 'Loading cities...'
                              : 'Select active city',
                          filled: true,
                          fillColor: AppColors.surfaceMuted,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                            borderSide:
                                const BorderSide(color: AppColors.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                            borderSide:
                                const BorderSide(color: AppColors.border),
                          ),
                        ),
                        items: cities
                            .map(
                              (city) => DropdownMenuItem<String>(
                                value: city,
                                child: Text(city),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          setState(() => _selectedCity = value);
                        },
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Select an active city'
                            : null,
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Delivery Radius',
                            style: AppTextStyles.fieldLabel,
                          ),
                          Text(
                            '${_radiusKm.round()} km',
                            style: AppTextStyles.cardTitle,
                          ),
                        ],
                      ),
                      Slider(
                        value: _radiusKm,
                        min: 5,
                        max: 30,
                        divisions: 25,
                        activeColor: AppColors.primaryDark,
                        inactiveColor: AppColors.border,
                        onChanged: (v) => setState(() => _radiusKm = v),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusLg),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Same-Day Courier Handoff',
                                    style: AppTextStyles.cardTitle,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Enable express delivery slots for nearby orders.',
                                    style: AppTextStyles.subtitle,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            ProviderSwitch(
                              value: _sameDay,
                              onChanged: (v) => setState(() => _sameDay = v),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: AppSpacing.screenPadding.copyWith(top: 8, bottom: 16),
              child: ProviderPrimaryButton(
                label: 'Save Zone Settings',
                onPressed: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
