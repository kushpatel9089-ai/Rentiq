import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/segmented_pill_toggle.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../domain/booking.dart';
import '../providers/booking_provider.dart';

/// Opens a validated bottom sheet to add or edit a [DeliveryAddress].
Future<void> showAddressFormSheet(
  BuildContext context, {
  DeliveryAddress? existing,
  required ValueChanged<DeliveryAddress> onSave,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _AddressFormModal(
      existing: existing,
      onSave: onSave,
    ),
  );
}

/// Shows confirmation dialog before deleting an address.
Future<void> showDeleteAddressDialog(
  BuildContext context, {
  required DeliveryAddress address,
  required VoidCallback onConfirm,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dCtx) => AlertDialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text('Delete Address', style: AppTypography.sectionTitle()),
      content: Text(
        'Are you sure you want to delete ${address.label} (${address.houseFlat})?',
        style: AppTypography.body(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dCtx).pop(false),
          child: Text(
            'Cancel',
            style: AppTypography.bodySmall(color: AppColors.textSecondary),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(dCtx).pop(true),
          child: Text(
            'Delete',
            style: AppTypography.bodySmall(color: AppColors.danger).copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    onConfirm();
  }
}

/// Shared bottom sheet used by Checkout to Select, Set Default, Add, Edit, or Delete addresses.
Future<void> showCheckoutAddressPickerSheet(
  BuildContext context,
  WidgetRef ref,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return Consumer(
        builder: (consumerCtx, sheetRef, _) {
          final addresses = sheetRef.watch(addressesProvider);
          final selectedId = sheetRef.watch(bookingDraftProvider).address.id;

          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screenHorizontal,
                14,
                AppSpacing.screenHorizontal,
                MediaQuery.viewInsetsOf(consumerCtx).bottom + 18,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(consumerCtx).height * 0.72,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Delivery Addresses',
                          style: AppTypography.sectionTitle(),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            showAddressFormSheet(
                              consumerCtx,
                              onSave: (addr) {
                                sheetRef
                                    .read(addressesProvider.notifier)
                                    .addAddress(addr);
                                sheetRef
                                    .read(bookingDraftProvider.notifier)
                                    .setAddress(addr);
                              },
                            );
                          },
                          icon: const Icon(
                            Icons.add_rounded,
                            size: 18,
                            color: AppColors.primaryDark,
                          ),
                          label: Text(
                            'Add New',
                            style: AppTypography.cardTitle().copyWith(
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: addresses.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 28),
                              child: Center(
                                child: Text(
                                  'No saved addresses yet. Tap Add New above.',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodySmall(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: addresses.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final addr = addresses[idx];
                          final isSelected = addr.id == selectedId;
                          return GestureDetector(
                            onTap: () {
                              sheetRef
                                  .read(bookingDraftProvider.notifier)
                                  .setAddress(addr);
                              Navigator.of(ctx).pop();
                            },
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppColors.surfaceSubtle
                                    : AppColors.background,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? AppColors.primaryDark
                                      : AppColors.border,
                                  width: isSelected ? 1.4 : 1,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    isSelected
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_unchecked,
                                    size: 20,
                                    color: AppColors.primaryDark,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                addr.label,
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                                style: AppTypography.cardTitle()
                                                    .copyWith(fontSize: 14),
                                              ),
                                            ),
                                            if (addr.isDefault) ...[
                                              const SizedBox(width: 8),
                                              const StatusBadge(
                                                label: 'Default',
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${addr.name} • ${addr.phone}',
                                          style: AppTypography.caption(
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          addr.addressLine,
                                          style: AppTypography.bodySmall(
                                            color: AppColors.textSecondary,
                                          ).copyWith(fontSize: 12),
                                        ),
                                        if (!addr.isDefault)
                                          GestureDetector(
                                            onTap: () => sheetRef
                                                .read(addressesProvider.notifier)
                                                .setDefault(addr.id),
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                top: 6,
                                              ),
                                              child: Text(
                                                'Set as default',
                                                style: AppTypography.caption(
                                                  color: AppColors.deepMint,
                                                ).copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      showAddressFormSheet(
                                        consumerCtx,
                                        existing: addr,
                                        onSave: (updated) {
                                          sheetRef
                                              .read(addressesProvider.notifier)
                                              .updateAddress(updated);
                                          if (isSelected || updated.isDefault) {
                                            sheetRef
                                                .read(bookingDraftProvider
                                                    .notifier)
                                                .setAddress(updated);
                                          }
                                        },
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => showDeleteAddressDialog(
                                      consumerCtx,
                                      address: addr,
                                      onConfirm: () {
                                        sheetRef
                                            .read(addressesProvider.notifier)
                                            .deleteAddress(addr.id);
                                        final fallback = sheetRef
                                            .read(addressesProvider.notifier)
                                            .defaultAddress;
                                        if (isSelected && fallback != null) {
                                          sheetRef
                                              .read(
                                                  bookingDraftProvider.notifier)
                                              .setAddress(fallback);
                                        }
                                      },
                                    ),
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: AppColors.danger,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

class _AddressFormModal extends StatefulWidget {
  const _AddressFormModal({
    this.existing,
    required this.onSave,
  });

  final DeliveryAddress? existing;
  final ValueChanged<DeliveryAddress> onSave;

  @override
  State<_AddressFormModal> createState() => _AddressFormModalState();
}

class _AddressFormModalState extends State<_AddressFormModal> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _houseCtrl;
  late final TextEditingController _streetCtrl;
  late final TextEditingController _areaCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _stateCtrl;
  late final TextEditingController _pinCtrl;
  late AddressType _type;
  late bool _isDefault;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _phoneCtrl = TextEditingController(text: e?.phone ?? '');
    _houseCtrl = TextEditingController(text: e?.houseFlat ?? '');
    _streetCtrl = TextEditingController(text: e?.street ?? '');
    _areaCtrl = TextEditingController(text: e?.area ?? '');
    _cityCtrl = TextEditingController(text: e?.city ?? '');
    _stateCtrl = TextEditingController(text: e?.stateName ?? '');
    _pinCtrl = TextEditingController(text: e?.pincode ?? '');
    _type = e?.type ?? AddressType.home;
    _isDefault = e?.isDefault ?? false;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _houseCtrl.dispose();
    _streetCtrl.dispose();
    _areaCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  String? _requiredValidator(String? val, String field) =>
      (val ?? '').trim().isEmpty ? 'Enter $field' : null;

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final id = widget.existing?.id ??
        'addr_${DateTime.now().millisecondsSinceEpoch}';
    final addr = DeliveryAddress(
      id: id,
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      houseFlat: _houseCtrl.text.trim(),
      street: _streetCtrl.text.trim(),
      area: _areaCtrl.text.trim(),
      city: _cityCtrl.text.trim(),
      stateName: _stateCtrl.text.trim(),
      pincode: _pinCtrl.text.trim(),
      type: _type,
      isDefault: _isDefault,
    );
    widget.onSave(addr);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screenHorizontal,
          16,
          AppSpacing.screenHorizontal,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.existing == null ? 'Add Address' : 'Edit Address',
                  style: AppTypography.headlineMedium().copyWith(fontSize: 19),
                ),
                const SizedBox(height: 14),
                SegmentedPillToggle(
                  options: const ['Home', 'Work', 'Other'],
                  selectedIndex: _type.index,
                  onChanged: (i) =>
                      setState(() => _type = AddressType.values[i]),
                ),
                const SizedBox(height: 12),
                CustomTextField(
                  controller: _nameCtrl,
                  hintText: 'Full Name',
                  prefixIcon: Icons.person_outline_rounded,
                  verticalPadding: 11,
                  validator: (v) => _requiredValidator(v, 'name'),
                ),
                const SizedBox(height: 10),
                CustomTextField(
                  controller: _phoneCtrl,
                  hintText: 'Phone Number',
                  prefixIcon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(15),
                  ],
                  verticalPadding: 11,
                  validator: (v) {
                    final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                    if (digits.length < 10) return 'Enter 10-digit phone number';
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                CustomTextField(
                  controller: _houseCtrl,
                  hintText: 'House / Flat / Building',
                  prefixIcon: Icons.home_outlined,
                  verticalPadding: 11,
                  validator: (v) => _requiredValidator(v, 'house/flat'),
                ),
                const SizedBox(height: 10),
                CustomTextField(
                  controller: _streetCtrl,
                  hintText: 'Street / Road',
                  prefixIcon: Icons.add_road_outlined,
                  verticalPadding: 11,
                  validator: (v) => _requiredValidator(v, 'street'),
                ),
                const SizedBox(height: 10),
                CustomTextField(
                  controller: _areaCtrl,
                  hintText: 'Area / Locality',
                  prefixIcon: Icons.location_city_outlined,
                  verticalPadding: 11,
                  validator: (v) => _requiredValidator(v, 'area'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: CustomTextField(
                        controller: _cityCtrl,
                        hintText: 'City',
                        verticalPadding: 11,
                        validator: (v) => _requiredValidator(v, 'city'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: CustomTextField(
                        controller: _stateCtrl,
                        hintText: 'State',
                        verticalPadding: 11,
                        validator: (v) => _requiredValidator(v, 'state'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                CustomTextField(
                  controller: _pinCtrl,
                  hintText: '6-digit Pincode',
                  prefixIcon: Icons.pin_drop_outlined,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  verticalPadding: 11,
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (!RegExp(r'^\d{6}$').hasMatch(t)) {
                      return 'Enter a valid 6-digit pincode';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () => setState(() => _isDefault = !_isDefault),
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    children: [
                      Checkbox(
                        value: _isDefault,
                        onChanged: (v) =>
                            setState(() => _isDefault = v ?? false),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Set as default delivery address',
                          style: AppTypography.bodySmall(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                PrimaryPillButton(
                  label: 'Save Address',
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
