import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../routes.dart';
import '../../../booking/domain/booking.dart';
import '../../../booking/presentation/providers/booking_provider.dart';
import '../../../booking/presentation/widgets/address_form_sheet.dart';

/// Manage Saved Delivery Addresses screen sharing state with Checkout.
class ManageAddressesScreen extends ConsumerWidget {
  const ManageAddressesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final addresses = ref.watch(addressesProvider);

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
                  title: 'Manage Addresses',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.profile);
                    }
                  },
                ),
                Expanded(
                  child: addresses.isEmpty
                      ? Center(
                          child: Text(
                            'No addresses saved yet.',
                            style: AppTypography.body(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.screenHorizontal,
                            8,
                            AppSpacing.screenHorizontal,
                            18,
                          ),
                          itemCount: addresses.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final addr = addresses[index];
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: addr.isDefault
                                      ? AppColors.primaryBlue
                                      : AppColors.borderLight,
                                  width: addr.isDefault ? 1.4 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.location_on_outlined,
                                        size: 19,
                                        color: AppColors.primaryDark,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                addr.label,
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                                style: AppTypography.cardTitle()
                                                    .copyWith(fontSize: 14.5),
                                              ),
                                            ),
                                            if (addr.isDefault) ...[
                                              const SizedBox(width: 8),
                                              const StatusBadge(
                                                label: 'Default',
                                                showCheckIcon: true,
                                              ),
                                            ],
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
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () async {
                                          final updated =
                                              await showAddressFormSheet(
                                            context,
                                            existing: addr,
                                            onSave: (edited) => ref
                                                .read(addressesProvider.notifier)
                                                .updateAddress(edited),
                                          );
                                          if (updated != null &&
                                              (updated.isDefault ||
                                                  ref
                                                          .read(
                                                            bookingDraftProvider,
                                                          )
                                                          .address
                                                          .id ==
                                                      updated.id)) {
                                            ref
                                                .read(
                                                  bookingDraftProvider.notifier,
                                                )
                                                .setAddress(updated);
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
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () =>
                                            showDeleteAddressDialog(
                                          context,
                                          address: addr,
                                          onConfirm: () async {
                                            try {
                                              await ref
                                                  .read(
                                                    addressesProvider.notifier,
                                                  )
                                                  .deleteAddress(addr.id);
                                              final nextDef = ref
                                                  .read(
                                                    addressesProvider.notifier,
                                                  )
                                                  .defaultAddress;
                                              if (ref
                                                      .read(
                                                        bookingDraftProvider,
                                                      )
                                                      .address
                                                      .id ==
                                                  addr.id) {
                                                ref
                                                    .read(
                                                      bookingDraftProvider
                                                          .notifier,
                                                    )
                                                    .setAddress(
                                                      nextDef ??
                                                          const DeliveryAddress.empty(),
                                                    );
                                              }
                                            } catch (e) {
                                              if (context.mounted) {
                                                showAddressErrorSnackBar(
                                                  context,
                                                  e,
                                                );
                                              }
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
                                  const SizedBox(height: 6),
                                  Text(
                                    '${addr.name} • ${addr.phone}',
                                    style: AppTypography.cardTitle()
                                        .copyWith(fontSize: 13),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    addr.addressLine,
                                    style: AppTypography.bodySmall(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  if (!addr.isDefault) ...[
                                    const SizedBox(height: 8),
                                    GestureDetector(
                                      onTap: () async {
                                        try {
                                          await ref
                                              .read(addressesProvider.notifier)
                                              .setDefault(addr.id);
                                          ref
                                              .read(
                                                bookingDraftProvider.notifier,
                                              )
                                              .setAddress(
                                                addr.copyWith(isDefault: true),
                                              );
                                        } catch (e) {
                                          if (context.mounted) {
                                            showAddressErrorSnackBar(
                                              context,
                                              e,
                                            );
                                          }
                                        }
                                      },
                                      child: Text(
                                        'Set as Default Address',
                                        style: AppTypography.caption(
                                          color: AppColors.deepMint,
                                        ).copyWith(fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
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
                    label: '+ Add New Address',
                    onPressed: () async {
                      final saved = await showAddressFormSheet(
                        context,
                        forceDefault: addresses.isEmpty,
                        onSave: (addr) => ref
                            .read(addressesProvider.notifier)
                            .addAddress(addr),
                      );
                      if (saved != null && saved.isDefault) {
                        ref
                            .read(bookingDraftProvider.notifier)
                            .setAddress(saved);
                      }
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
}
