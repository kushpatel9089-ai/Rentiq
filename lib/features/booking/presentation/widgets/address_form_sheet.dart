import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/app_validators.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/rentiq_free_map.dart';
import '../../../../core/widgets/segmented_pill_toggle.dart';
import '../../../../core/widgets/state_city_dropdowns.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../data/booking_repository.dart';
import '../../domain/booking.dart';
import '../providers/booking_provider.dart';

/// Maps Firestore/repository failures into clear user-facing address error copy.
String formatAddressErrorMessage(Object error) {
  if (error is AddressOperationException) return error.message;
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return 'Permission denied while updating addresses. Please sign in again.';
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return 'No internet connection. Please check your network and try again.';
      case 'unauthenticated':
        return 'Your session has expired. Please sign in again.';
    }
    final msg = error.message?.trim();
    if (msg != null && msg.isNotEmpty) return msg;
  }
  return 'Could not update delivery address. Please try again.';
}

/// Shows an error SnackBar when a [ScaffoldMessenger] is available in scope.
void showAddressErrorSnackBar(BuildContext context, Object error) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(formatAddressErrorMessage(error)),
        backgroundColor: AppColors.danger,
      ),
    );
}

/// Opens a validated bottom sheet to add or edit a [DeliveryAddress].
/// Returns the persisted [DeliveryAddress] on success, or `null` if dismissed.
Future<DeliveryAddress?> showAddressFormSheet(
  BuildContext context, {
  DeliveryAddress? existing,
  bool forceDefault = false,
  required Future<DeliveryAddress> Function(DeliveryAddress address) onSave,
}) {
  return showModalBottomSheet<DeliveryAddress>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _AddressFormModal(
      existing: existing,
      forceDefault: forceDefault,
      onSave: onSave,
    ),
  );
}

/// Shows confirmation dialog before deleting an address.
Future<void> showDeleteAddressDialog(
  BuildContext context, {
  required DeliveryAddress address,
  required Future<void> Function() onConfirm,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dCtx) => AlertDialog(
      backgroundColor: AppColors.surface,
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
    await onConfirm();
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
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      String? sheetError;
      bool isBusy = false;
      return StatefulBuilder(
        builder: (modalCtx, setSheetState) {
          return Consumer(
            builder: (consumerCtx, sheetRef, _) {
              final addresses = sheetRef.watch(addressesProvider);
              final selectedId = sheetRef.watch(bookingDraftProvider).address.id;

              Future<void> runAction(Future<void> Function() action) async {
                if (isBusy) return;
                setSheetState(() {
                  isBusy = true;
                  sheetError = null;
                });
                try {
                  await action();
                } catch (e) {
                  if (modalCtx.mounted) {
                    setSheetState(() => sheetError = formatAddressErrorMessage(e));
                  }
                  if (context.mounted) {
                    showAddressErrorSnackBar(context, e);
                  }
                } finally {
                  if (modalCtx.mounted) {
                    setSheetState(() => isBusy = false);
                  }
                }
              }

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
                            Expanded(
                              child: Text(
                                'Delivery Addresses',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.sectionTitle(),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: isBusy
                                  ? null
                                  : () async {
                                      final saved = await showAddressFormSheet(
                                        consumerCtx,
                                        forceDefault: addresses.isEmpty,
                                        onSave: (addr) => sheetRef
                                            .read(addressesProvider.notifier)
                                            .addAddress(addr),
                                      );
                                      if (saved != null) {
                                        sheetRef
                                            .read(bookingDraftProvider.notifier)
                                            .setAddress(saved);
                                      }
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
                        if (sheetError != null) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.dangerSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              sheetError!,
                              style: AppTypography.bodySmall(
                                color: AppColors.danger,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Flexible(
                          child: addresses.isEmpty
                              ? Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 28),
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
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (_, idx) {
                                    final addr = addresses[idx];
                                    final isSelected = addr.id == selectedId ||
                                        (selectedId.isEmpty && addr.isDefault);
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
                                              ? AppColors.lavenderPayable
                                              : AppColors.surface,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: isSelected
                                                ? AppColors.primaryDark
                                                : AppColors.border,
                                            width: isSelected ? 1.4 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Icon(
                                              isSelected
                                                  ? Icons.radio_button_checked
                                                  : Icons
                                                      .radio_button_unchecked,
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
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: AppTypography
                                                                  .cardTitle()
                                                              .copyWith(
                                                                  fontSize: 14),
                                                        ),
                                                      ),
                                                      if (addr.isDefault) ...[
                                                        const SizedBox(
                                                            width: 8),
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
                                                      color:
                                                          AppColors.textPrimary,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    addr.addressLine,
                                                    style: AppTypography.bodySmall(
                                                      color: AppColors
                                                          .textSecondary,
                                                    ).copyWith(fontSize: 12),
                                                  ),
                                                  if (!addr.isDefault)
                                                    GestureDetector(
                                                      onTap: isBusy
                                                          ? null
                                                          : () => runAction(
                                                                () async {
                                                                  await sheetRef
                                                                      .read(
                                                                        addressesProvider
                                                                            .notifier,
                                                                      )
                                                                      .setDefault(
                                                                        addr.id,
                                                                      );
                                                                  sheetRef
                                                                      .read(
                                                                        bookingDraftProvider
                                                                            .notifier,
                                                                      )
                                                                      .setAddress(
                                                                        addr.copyWith(
                                                                          isDefault:
                                                                              true,
                                                                        ),
                                                                      );
                                                                },
                                                              ),
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(
                                                          top: 6,
                                                        ),
                                                        child: Text(
                                                          'Set as default',
                                                          style: AppTypography
                                                              .caption(
                                                            color: AppColors
                                                                .deepMint,
                                                          ).copyWith(
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: 'Edit address',
                                              constraints: const BoxConstraints(
                                                minWidth: 40,
                                                minHeight: 40,
                                              ),
                                              padding: EdgeInsets.zero,
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed: isBusy
                                                  ? null
                                                  : () async {
                                                      final updated =
                                                          await showAddressFormSheet(
                                                        consumerCtx,
                                                        existing: addr,
                                                        onSave: (edited) =>
                                                            sheetRef
                                                                .read(
                                                                  addressesProvider
                                                                      .notifier,
                                                                )
                                                                .updateAddress(
                                                                  edited,
                                                                ),
                                                      );
                                                      if (updated != null &&
                                                          (isSelected ||
                                                              updated
                                                                  .isDefault)) {
                                                        sheetRef
                                                            .read(
                                                              bookingDraftProvider
                                                                  .notifier,
                                                            )
                                                            .setAddress(
                                                              updated,
                                                            );
                                                      }
                                                    },
                                              icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 18,
                                                color: AppColors.textSecondary,
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: 'Delete address',
                                              constraints: const BoxConstraints(
                                                minWidth: 40,
                                                minHeight: 40,
                                              ),
                                              padding: EdgeInsets.zero,
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed: isBusy
                                                  ? null
                                                  : () =>
                                                      showDeleteAddressDialog(
                                                        consumerCtx,
                                                        address: addr,
                                                        onConfirm: () =>
                                                            runAction(
                                                          () async {
                                                            await sheetRef
                                                                .read(
                                                                  addressesProvider
                                                                      .notifier,
                                                                )
                                                                .deleteAddress(
                                                                  addr.id,
                                                                );
                                                            final fallback =
                                                                sheetRef
                                                                    .read(
                                                                      addressesProvider
                                                                          .notifier,
                                                                    )
                                                                    .defaultAddress;
                                                            if (isSelected) {
                                                              sheetRef
                                                                  .read(
                                                                    bookingDraftProvider
                                                                        .notifier,
                                                                  )
                                                                  .setAddress(
                                                                    fallback ??
                                                                        const DeliveryAddress.empty(),
                                                                  );
                                                            }
                                                          },
                                                        ),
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
    },
  );
}

class _AddressFormModal extends StatefulWidget {
  const _AddressFormModal({
    this.existing,
    this.forceDefault = false,
    required this.onSave,
  });

  final DeliveryAddress? existing;
  final bool forceDefault;
  final Future<DeliveryAddress> Function(DeliveryAddress address) onSave;

  @override
  State<_AddressFormModal> createState() => _AddressFormModalState();
}

class _AddressFormModalState extends State<_AddressFormModal> {
  final _formKey = GlobalKey<FormState>();
  final _scrollCtrl = ScrollController();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _houseCtrl;
  late final TextEditingController _streetCtrl;
  late final TextEditingController _areaCtrl;
  late final TextEditingController _pinCtrl;

  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _houseFocus = FocusNode();
  final _streetFocus = FocusNode();
  final _areaFocus = FocusNode();
  final _pinFocus = FocusNode();

  late String _selectedState;
  late String _selectedCity;
  late AddressType _type;
  late bool _isDefault;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _phoneCtrl = TextEditingController(text: e?.phone ?? '');
    _houseCtrl = TextEditingController(text: e?.houseFlat ?? '');
    _streetCtrl = TextEditingController(text: e?.street ?? '');
    _areaCtrl = TextEditingController(text: e?.area ?? '');
    _selectedCity = e?.city ?? '';
    _selectedState = e?.stateName ?? '';
    _pinCtrl = TextEditingController(text: e?.pincode ?? '');
    _type = e?.type ?? AddressType.home;
    _isDefault = widget.forceDefault ? true : (e?.isDefault ?? false);
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _houseCtrl.dispose();
    _streetCtrl.dispose();
    _areaCtrl.dispose();
    _pinCtrl.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _houseFocus.dispose();
    _streetFocus.dispose();
    _areaFocus.dispose();
    _pinFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() {
        _errorMessage = 'Please check the highlighted fields above.';
      });
      if (_scrollCtrl.hasClients) {
        unawaited(
          _scrollCtrl.animateTo(
            0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          ),
        );
      }
      return;
    }

    // Leave id empty on creation so Firestore generates the doc id and writes `createdAt`.
    final addr = DeliveryAddress(
      id: widget.existing?.id ?? '',
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      houseFlat: _houseCtrl.text.trim(),
      street: _streetCtrl.text.trim(),
      area: _areaCtrl.text.trim(),
      city: _selectedCity.trim(),
      stateName: _selectedState.trim(),
      pincode: _pinCtrl.text.trim(),
      type: _type,
      isDefault: widget.forceDefault ? true : _isDefault,
    );

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final saved = await widget.onSave(addr);
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (e) {
      final message = formatAddressErrorMessage(e);
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = message;
      });
      showAddressErrorSnackBar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screenHorizontal,
            16,
            AppSpacing.screenHorizontal,
            MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            child: Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              onChanged: () {
                if (_errorMessage != null) {
                  setState(() => _errorMessage = null);
                }
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.existing == null ? 'Add Address' : 'Edit Address',
                    style: AppTypography.headlineMedium().copyWith(fontSize: 19),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryBlue,
                      side: const BorderSide(color: AppColors.primaryBlue),
                      shape: const StadiumBorder(),
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: _isSaving
                        ? null
                        : () async {
                            final picked = await showMapLocationPicker(
                              context,
                              title: 'Pin Delivery Location',
                            );
                            if (picked == null || !mounted) return;
                            setState(() {
                              if (picked.street.isNotEmpty) {
                                _streetCtrl.text = picked.street;
                              }
                              if (picked.area.isNotEmpty) {
                                _areaCtrl.text = picked.area;
                              }
                              if (picked.pincode.length == 6) {
                                _pinCtrl.text = picked.pincode;
                              }
                            });
                          },
                    icon: const Icon(Icons.map_outlined, size: 18),
                    label: const Text('Pick Delivery Pin on Free Map'),
                  ),
                  const SizedBox(height: 12),
                  SegmentedPillToggle(
                    options: const ['Home', 'Work', 'Other'],
                    selectedIndex: _type.index,
                    onChanged: _isSaving
                        ? (_) {}
                        : (i) => setState(() => _type = AddressType.values[i]),
                  ),
                  const SizedBox(height: 12),
                  CustomTextField(
                    controller: _nameCtrl,
                    focusNode: _nameFocus,
                    hintText: 'Full Name',
                    prefixIcon: Icons.person_outline_rounded,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _phoneFocus.requestFocus(),
                    verticalPadding: 11,
                    validator: (v) => AppValidators.minLengthField(
                      v,
                      min: 2,
                      emptyMessage: 'Enter name',
                      shortMessage: 'Name must be at least 2 characters',
                    ),
                  ),
                  const SizedBox(height: 10),
                  CustomTextField(
                    controller: _phoneCtrl,
                    focusNode: _phoneFocus,
                    hintText: 'Phone Number',
                    prefixIcon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _houseFocus.requestFocus(),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d\s+\-]')),
                      LengthLimitingTextInputFormatter(15),
                    ],
                    verticalPadding: 11,
                    validator: (v) {
                      final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                      final valid = digits.length == 10 ||
                          (digits.length == 11 && digits.startsWith('0')) ||
                          (digits.length == 12 && digits.startsWith('91'));
                      return valid ? null : 'Enter 10-digit phone number';
                    },
                  ),
                  const SizedBox(height: 10),
                  CustomTextField(
                    controller: _houseCtrl,
                    focusNode: _houseFocus,
                    hintText: 'House / Flat / Building',
                    prefixIcon: Icons.home_outlined,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _streetFocus.requestFocus(),
                    verticalPadding: 11,
                    validator: (v) => AppValidators.requiredField(
                      v,
                      'Enter house/flat',
                    ),
                  ),
                  const SizedBox(height: 10),
                  CustomTextField(
                    controller: _streetCtrl,
                    focusNode: _streetFocus,
                    hintText: 'Street / Road',
                    prefixIcon: Icons.add_road_outlined,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _areaFocus.requestFocus(),
                    verticalPadding: 11,
                    validator: (v) => AppValidators.requiredField(
                      v,
                      'Enter street',
                    ),
                  ),
                  const SizedBox(height: 10),
                  CustomTextField(
                    controller: _areaCtrl,
                    focusNode: _areaFocus,
                    hintText: 'Area / Locality',
                    prefixIcon: Icons.location_city_outlined,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _pinFocus.requestFocus(),
                    verticalPadding: 11,
                    validator: (v) => AppValidators.requiredField(
                      v,
                      'Enter area',
                    ),
                  ),
                  const SizedBox(height: 10),
                  StateCityDropdowns(
                    selectedState: _selectedState,
                    selectedCity: _selectedCity,
                    onStateChanged: (next) => setState(() {
                      _selectedState = next;
                      _selectedCity = '';
                    }),
                    onCityChanged: (next) => setState(() {
                      _selectedCity = next;
                    }),
                  ),
                  const SizedBox(height: 10),
                  CustomTextField(
                    controller: _pinCtrl,
                    focusNode: _pinFocus,
                    hintText: '6-digit Pincode',
                    prefixIcon: Icons.pin_drop_outlined,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    verticalPadding: 11,
                    validator: AppValidators.pincode,
                  ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: (_isSaving || widget.forceDefault)
                        ? null
                        : () => setState(() => _isDefault = !_isDefault),
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      children: [
                        Checkbox(
                          value: widget.forceDefault ? true : _isDefault,
                          onChanged: (_isSaving || widget.forceDefault)
                              ? null
                              : (v) => setState(() => _isDefault = v ?? false),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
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
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.dangerSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: AppTypography.bodySmall(
                          color: AppColors.danger,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  PrimaryPillButton(
                    label: 'Save Address',
                    isLoading: _isSaving,
                    onPressed: _isSaving ? null : _submit,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
