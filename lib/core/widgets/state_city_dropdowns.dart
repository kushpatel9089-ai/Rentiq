import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../constants/indian_locations.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Dependent Indian State + City searchable dropdown pair matching CustomTextField styling.
class StateCityDropdownPair extends StatelessWidget {
  const StateCityDropdownPair({
    super.key,
    required this.selectedState,
    required this.selectedCity,
    required this.onStateChanged,
    required this.onCityChanged,
    this.stateValidator,
    this.cityValidator,
    this.verticalPadding = 12,
  });

  final String? selectedState;
  final String? selectedCity;
  final ValueChanged<String?> onStateChanged;
  final ValueChanged<String?> onCityChanged;
  final FormFieldValidator<String>? stateValidator;
  final FormFieldValidator<String>? cityValidator;
  final double verticalPadding;

  Future<String?> _openSearchPicker(
    BuildContext context, {
    required String title,
    required List<String> options,
    required String? current,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        var query = '';
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filtered = query.trim().isEmpty
                ? options
                : options
                    .where((o) =>
                        o.toLowerCase().contains(query.trim().toLowerCase()))
                    .toList();
            return SafeArea(
              top: false,
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * 0.65,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: AppTypography.sectionTitle()),
                          const SizedBox(height: 10),
                          TextField(
                            autofocus: false,
                            onChanged: (v) => setModalState(() => query = v),
                            decoration: InputDecoration(
                              hintText: 'Search $title...',
                              prefixIcon: const Icon(Icons.search_rounded, size: 18),
                              filled: true,
                              fillColor: AppColors.surfaceSubtle,
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                                borderSide: const BorderSide(color: AppColors.border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                                borderSide: const BorderSide(color: AppColors.border),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Text(
                                'No matches found',
                                style: AppTypography.bodySmall(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1, color: AppColors.border),
                              itemBuilder: (_, i) {
                                final item = filtered[i];
                                final selected = item == current;
                                return ListTile(
                                  title: Text(
                                    item,
                                    style: AppTypography.body().copyWith(
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                  trailing: selected
                                      ? const Icon(
                                          Icons.check_rounded,
                                          color: AppColors.primaryDark,
                                          size: 18,
                                        )
                                      : null,
                                  onTap: () => Navigator.of(ctx).pop(item),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPickerField({
    required BuildContext context,
    required String? value,
    required String hint,
    required bool enabled,
    required FormFieldValidator<String>? validator,
    required VoidCallback onTap,
  }) {
    return FormField<String>(
      key: ValueKey('$hint:$value'),
      initialValue: value,
      validator: validator,
      builder: (field) {
        final hasError = field.hasError;
        final text = (value != null && value.isNotEmpty) ? value : hint;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: enabled
                  ? () async {
                      onTap();
                    }
                  : null,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: verticalPadding,
                ),
                decoration: BoxDecoration(
                  color: enabled
                      ? AppColors.surfaceSubtle
                      : AppColors.surfaceSubtle.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: hasError ? AppColors.danger : AppColors.border,
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(
                          color: (value != null && value.isNotEmpty)
                              ? AppColors.textPrimary
                              : AppColors.textMuted,
                        ).copyWith(fontSize: 13.5),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: enabled
                          ? AppColors.textSecondary
                          : AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            if (hasError && field.errorText != null) ...[
              const SizedBox(height: 5),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(
                  field.errorText!,
                  style: AppTypography.caption(color: AppColors.danger),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final normState = IndianLocations.normalizeState(selectedState);
    final cities = IndianLocations.citiesForState(normState);
    final normCity = IndianLocations.normalizeCity(normState, selectedCity) ??
        (cities.contains(selectedCity) ? selectedCity : null);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _buildPickerField(
            context: context,
            value: normState,
            hint: 'Select State',
            enabled: true,
            validator: stateValidator ??
                (v) => (v == null || v.trim().isEmpty) ? 'Select state' : null,
            onTap: () async {
              final picked = await _openSearchPicker(
                context,
                title: 'State',
                options: IndianLocations.states,
                current: normState,
              );
              if (picked != null && picked != normState) {
                onStateChanged(picked);
                onCityChanged(null);
              }
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildPickerField(
            context: context,
            value: normCity,
            hint: normState == null ? 'Select State first' : 'Select City',
            enabled: normState != null,
            validator: cityValidator ??
                (v) => (v == null || v.trim().isEmpty) ? 'Select city' : null,
            onTap: () async {
              final picked = await _openSearchPicker(
                context,
                title: 'City',
                options: cities,
                current: normCity,
              );
              if (picked != null) {
                onCityChanged(picked);
              }
            },
          ),
        ),
      ],
    );
  }
}
