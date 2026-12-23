import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../domain/booking.dart';
import '../providers/booking_provider.dart';
import '../widgets/address_form_sheet.dart';

/// Screen 10: Booking & Checkout matching `sheet_09_12_booking.jpg` Col 2.
class BookingCheckoutScreen extends ConsumerWidget {
  const BookingCheckoutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(bookingDraftProvider);
    final addresses = ref.watch(addressesProvider);
    final selectedOrDefaultAddress = draft.address.isEmpty
        ? (addresses.where((a) => a.isDefault).firstOrNull ??
            addresses.firstOrNull ??
            const DeliveryAddress.empty())
        : draft.address;
    final hasAddress = addresses.isNotEmpty && !selectedOrDefaultAddress.isEmpty;
    final effectiveDraft = draft.copyWith(address: selectedOrDefaultAddress);
    final product = effectiveDraft.product;

    if (product == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              AppHeaderBar(
                title: 'Booking & Checkout',
                onBack: () => context.canPop()
                    ? context.pop()
                    : context.go(AppRoutes.home),
              ),
              Expanded(
                child: EmptyStateView(
                  icon: Icons.shopping_bag_outlined,
                  title: 'No item selected',
                  subtitle: 'Select a product before proceeding to checkout.',
                  actionLabel: 'Browse Rentals',
                  onAction: () => context.go(AppRoutes.home),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final unitPrice = product.priceForPlan(effectiveDraft.planType);
    final unitName = product.unitForPlan(effectiveDraft.planType);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: Column(
              children: [
                AppHeaderBar(
                  title: 'Booking & Checkout',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.home);
                    }
                  },
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      6,
                      AppSpacing.screenHorizontal,
                      16,
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: AppRadius.brLg,
                            border: Border.all(color: AppColors.borderLight),
                            boxShadow: AppShadows.cardSubtle,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Rental Summary',
                                style: AppTypography.cardTitle().copyWith(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: ColoredBox(
                                      color: AppColors.surfaceTile,
                                      child: SizedBox(
                                        width: 56,
                                        height: 56,
                                        child: HighQualityImage(
                                          source: product.imageAsset,
                                          width: 56,
                                          height: 56,
                                          fit: BoxFit.cover,
                                          fallbackIcon:
                                              Icons.inventory_2_outlined,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          product.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.cardTitle()
                                              .copyWith(fontSize: 14.5),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          effectiveDraft.durationLabel,
                                          style: AppTypography.bodySmall(
                                            color: AppColors.textSecondary,
                                          ).copyWith(fontSize: 12),
                                        ),
                                        const SizedBox(height: 2),
                                        RichText(
                                          text: TextSpan(
                                            text: CurrencyFormatter.format(
                                              unitPrice,
                                            ),
                                            style: AppTypography.cardTitle()
                                                .copyWith(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                            children: [
                                              TextSpan(
                                                text: '/$unitName',
                                                style: AppTypography.caption(
                                                  color:
                                                      AppColors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _QuantityStepper(
                                    quantity: effectiveDraft.quantity,
                                    onDecrement: () => ref
                                        .read(bookingDraftProvider.notifier)
                                        .decrementQuantity(),
                                    onIncrement: () => ref
                                        .read(bookingDraftProvider.notifier)
                                        .incrementQuantity(),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: AppRadius.brLg,
                            border: Border.all(color: AppColors.borderLight),
                            boxShadow: AppShadows.cardSubtle,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Delivery Address',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.cardTitle().copyWith(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () => _showAddressPicker(
                                      context,
                                      ref,
                                    ),
                                    child: Text(
                                      'Change',
                                      style: AppTypography.bodySmall(
                                        color: AppColors.textSecondary,
                                      ).copyWith(fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.location_on_outlined,
                                    size: 22,
                                    color: AppColors.primaryDark,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          hasAddress
                                              ? selectedOrDefaultAddress.label
                                              : 'No address saved',
                                          style: AppTypography.cardTitle()
                                              .copyWith(fontSize: 14),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          hasAddress
                                              ? selectedOrDefaultAddress
                                                  .addressLine
                                              : 'Tap Change to add a delivery address.',
                                          style: AppTypography.bodySmall(
                                            color: AppColors.textSecondary,
                                          ).copyWith(fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: AppRadius.brLg,
                            border: Border.all(color: AppColors.borderLight),
                            boxShadow: AppShadows.cardSubtle,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Price Breakdown',
                                style: AppTypography.cardTitle().copyWith(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 12),
                              _PriceRow(
                                label: 'Subtotal',
                                value: CurrencyFormatter.format(
                                  effectiveDraft.subtotal,
                                ),
                              ),
                              const SizedBox(height: 8),
                              _PriceRow(
                                label: 'Security Deposit',
                                value: CurrencyFormatter.format(
                                  effectiveDraft.securityDeposit,
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Divider(color: AppColors.border),
                              ),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Total Amount',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.cardTitle().copyWith(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    CurrencyFormatter.format(
                                      effectiveDraft.totalPayable,
                                    ),
                                    style: AppTypography.cardTitle().copyWith(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.lavenderPayable,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: AppColors.lavenderCircle,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.shield_outlined,
                                  size: 18,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Deposit will be refunded after the rental period ends.',
                                  style: AppTypography.bodySmall(
                                    color: AppColors.textPrimary,
                                  ).copyWith(fontSize: 12.5, height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    8,
                    AppSpacing.screenHorizontal,
                    16,
                  ),
                  child: PrimaryPillButton(
                    label: 'Proceed to Payment',
                    showTrailingArrow: true,
                    onPressed: () {
                      if (!effectiveDraft.hasDates ||
                          effectiveDraft.totalDays < 1) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Please select valid rental dates (minimum 1 day).',
                            ),
                          ),
                        );
                        context.push('/rental-duration/${product.id}');
                        return;
                      }
                      if (!hasAddress) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Please add a delivery address first.',
                            ),
                          ),
                        );
                        _showAddressPicker(context, ref);
                        return;
                      }
                      if (draft.product == null ||
                          (draft.address.isEmpty &&
                              !selectedOrDefaultAddress.isEmpty)) {
                        if (draft.product == null) {
                          ref
                              .read(bookingDraftProvider.notifier)
                              .initForProduct(product);
                        }
                        if (!selectedOrDefaultAddress.isEmpty) {
                          ref
                              .read(bookingDraftProvider.notifier)
                              .setAddress(selectedOrDefaultAddress);
                        }
                      }
                      context.push(AppRoutes.payment);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showAddressPicker(BuildContext context, WidgetRef ref) {
    return showCheckoutAddressPickerSheet(context, ref);
  }
}

class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({
    required this.quantity,
    required this.onDecrement,
    required this.onIncrement,
  });

  final int quantity;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 30,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onDecrement,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Icon(Icons.remove, size: 14, color: AppColors.textPrimary),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '$quantity',
              style: AppTypography.cardTitle().copyWith(fontSize: 13),
            ),
          ),
          InkWell(
            onTap: onIncrement,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Icon(Icons.add, size: 14, color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySmall(color: AppColors.textSecondary)
                .copyWith(fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: AppTypography.cardTitle().copyWith(fontSize: 13.5),
        ),
      ],
    );
  }
}
