import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_spacing.dart';
import '../constants/india_locations.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Reusable searchable State & dependent City dropdown pair for Indian locations.
class StateCityDropdowns extends ConsumerWidget {
  const StateCityDropdowns({
    super.key,
    required this.selectedState,
    required this.selectedCity,
    required this.onStateChanged,
    required this.onCityChanged,
  });

  final String selectedState;
  final String selectedCity;
  final ValueChanged<String> onStateChanged;
  final ValueChanged<String> onCityChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locations =
        ref.watch(indiaLocationsProvider).value ?? kIndiaStatesAndCities;
    final states = locations.keys.toList()..sort();
    final cities = (locations[selectedState] ?? const <String>[]).toList()
      ..sort();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _SearchablePickerField(
            label: 'State',
            value: selectedState,
            items: states,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Select state' : null,
            onSelected: (nextState) {
              if (nextState != selectedState) {
                onStateChanged(nextState);
                onCityChanged('');
              }
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SearchablePickerField(
            label: 'City',
            value: selectedCity,
            items: cities,
            enabled: selectedState.isNotEmpty,
            disabledHint: 'Select state first',
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Select city' : null,
            onSelected: onCityChanged,
          ),
        ),
      ],
    );
  }
}

class _SearchablePickerField extends StatelessWidget {
  const _SearchablePickerField({
    required this.label,
    required this.value,
    required this.items,
    required this.validator,
    required this.onSelected,
    this.enabled = true,
    this.disabledHint,
  });

  final String label;
  final String value;
  final List<String> items;
  final FormFieldValidator<String> validator;
  final ValueChanged<String> onSelected;
  final bool enabled;
  final String? disabledHint;

  Future<void> _openPicker(
    BuildContext context,
    FormFieldState<String> field,
  ) async {
    if (!enabled) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => _SearchableListSheet(
        title: 'Select $label',
        items: items,
        selected: value,
      ),
    );
    if (picked != null && picked.isNotEmpty) {
      field.didChange(picked);
      onSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: value,
      validator: validator,
      builder: (field) {
        if (field.value != value) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (field.mounted) field.didChange(value);
          });
        }
        final hasValue = value.isNotEmpty;
        final display = hasValue
            ? value
            : (enabled ? label : (disabledHint ?? label));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: enabled ? () => _openPicker(context, field) : null,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: enabled ? AppColors.background : AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: field.hasError
                        ? AppColors.danger
                        : AppColors.border,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        display,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(
                          color: hasValue
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ).copyWith(fontSize: 13.5),
                      ),
                    ),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: enabled
                          ? AppColors.textSecondary
                          : AppColors.textSecondary.withValues(alpha: 0.45),
                    ),
                  ],
                ),
              ),
            ),
            if (field.hasError && field.errorText != null) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  field.errorText!,
                  style: AppTypography.caption(color: AppColors.danger)
                      .copyWith(fontSize: 11.5),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SearchableListSheet extends StatefulWidget {
  const _SearchableListSheet({
    required this.title,
    required this.items,
    required this.selected,
  });

  final String title;
  final List<String> items;
  final String selected;

  @override
  State<_SearchableListSheet> createState() => _SearchableListSheetState();
}

class _SearchableListSheetState extends State<_SearchableListSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.items
        : widget.items.where((i) => i.toLowerCase().contains(q)).toList();

    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.65,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            16,
            AppSpacing.screenHorizontal,
            16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: AppTypography.sectionTitle()),
              const SizedBox(height: 10),
              TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Search...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  filled: true,
                  fillColor: AppColors.surfaceSubtle,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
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
                        separatorBuilder: (_, _) => const Divider(
                          height: 1,
                          color: AppColors.border,
                        ),
                        itemBuilder: (ctx, idx) {
                          final item = filtered[idx];
                          final isSelected = item == widget.selected;
                          return ListTile(
                            dense: true,
                            title: Text(
                              item,
                              style: AppTypography.body(
                                color: AppColors.textPrimary,
                              ).copyWith(
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                            trailing: isSelected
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
      ),
    );
  }
}
