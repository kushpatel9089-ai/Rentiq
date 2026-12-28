import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_feedback_dialog.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/high_quality_image.dart';
import '../../../core/widgets/provider_product_thumb.dart';
import '../../../core/widgets/state_views.dart';
import '../../../routes/app_router.dart';
import '../models/provider_order.dart';
import '../providers/orders_provider.dart';

/// 07 Return & Inspection: Condition photos, status selector, and deposit release.
class ReturnInspectionScreen extends ConsumerStatefulWidget {
  const ReturnInspectionScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<ReturnInspectionScreen> createState() =>
      _ReturnInspectionScreenState();
}

class _ReturnInspectionScreenState
    extends ConsumerState<ReturnInspectionScreen> {
  final ImagePicker _picker = ImagePicker();
  InspectionCondition _condition = InspectionCondition.good;
  bool _releaseFullRefund = true;
  final TextEditingController _feeCtrl = TextEditingController(text: '750');
  final List<Uint8List> _capturedPhotos = [];
  bool _initialized = false;
  bool _submitting = false;

  Future<void> _pickPhoto() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1280,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted || bytes.isEmpty) return;
      setState(() => _capturedPhotos.add(bytes));
    } catch (_) {
      try {
        final picked = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 85,
          maxWidth: 1280,
        );
        if (picked == null) return;
        final bytes = await picked.readAsBytes();
        if (!mounted || bytes.isEmpty) return;
        setState(() => _capturedPhotos.add(bytes));
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Unable to pick photo. Check camera/gallery permissions and try again.',
            ),
          ),
        );
      }
    }
  }

  @override
  void didUpdateWidget(covariant ReturnInspectionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderId != widget.orderId) {
      _initialized = false;
    }
  }

  @override
  void dispose() {
    _feeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ordersState = ref.watch(ordersProvider);
    final order = ordersState.orders
        .where((o) => o.id == widget.orderId)
        .firstOrNull;
    if (ordersState.isLoading && order == null) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(child: ListSkeletonView(itemCount: 4, itemHeight: 96)),
      );
    }
    if (order == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              ProviderHeaderBar(
                title: 'Return & Inspection',
                onBack: () => context.canPop()
                    ? context.pop()
                    : context.go(AppRoutes.providerOrders),
              ),
              Expanded(
                child: EmptyStateView(
                  icon: Icons.assignment_outlined,
                  title: 'Order not found',
                  subtitle: 'This order may have moved or been closed.',
                  actionLabel: 'Back to Orders',
                  onAction: () => context.go(AppRoutes.providerOrders),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (!_initialized) {
      _condition = order.inspectionCondition;
      _releaseFullRefund = order.refundFullDeposit;
      if (order.damageFee > 0) {
        _feeCtrl.text = '${order.damageFee}';
      }
      _initialized = true;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Return & Inspection',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go(AppRoutes.providerOrders),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusLg),
                        border: Border.all(color: AppColors.border, width: 1),
                      ),
                      child: Row(
                        children: [
                          ProviderProductThumb(
                            assetPath: order.productImage,
                            size: 54,
                            padding: 5,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${order.productTitle} •\nReturned by ${order.renterName}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.cardTitle,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Order ${order.code}',
                                  style: AppTextStyles.caption,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Return Condition Photos',
                      style: AppTextStyles.cardTitle,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final url in order.returnPhotos)
                          GestureDetector(
                            onTap: () => showProviderInfoSheet(
                              context,
                              title: 'Inspection Photo',
                              body: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusLg,
                                ),
                                child: HighQualityImage(
                                  source: url,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusMd,
                              ),
                              child: HighQualityImage(
                                source: url,
                                width: 84,
                                height: 84,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        for (var i = 0; i < _capturedPhotos.length; i++)
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusMd,
                                ),
                                child: Image.memory(
                                  _capturedPhotos[i],
                                  width: 84,
                                  height: 84,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                right: 2,
                                top: 2,
                                child: GestureDetector(
                                  onTap: () => setState(
                                    () => _capturedPhotos.removeAt(i),
                                  ),
                                  child: Container(
                                    width: 20,
                                    height: 20,
                                    decoration: const BoxDecoration(
                                      color: AppColors.primaryDark,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close,
                                      size: 12,
                                      color: AppColors.surface,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        if (order.stage != OrderStage.completed)
                          GestureDetector(
                            onTap: _pickPhoto,
                            child: Container(
                              width: 84,
                              height: 84,
                              decoration: BoxDecoration(
                                color: AppColors.surfaceMuted,
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusMd,
                                ),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.add_a_photo_outlined,
                                    size: 22,
                                    color: AppColors.textPrimary,
                                  ),
                                  const SizedBox(height: 4),
                                  Text('Add Photo', style: AppTextStyles.caption),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text('Item Condition', style: AppTextStyles.cardTitle),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ConditionChip(
                          label: 'Good Condition',
                          selected: _condition == InspectionCondition.good,
                          onTap: () => setState(
                            () => _condition = InspectionCondition.good,
                          ),
                        ),
                        _ConditionChip(
                          label: 'Minor Wear',
                          selected: _condition == InspectionCondition.minorWear,
                          onTap: () => setState(
                            () => _condition = InspectionCondition.minorWear,
                          ),
                        ),
                        _ConditionChip(
                          label: 'Damaged',
                          selected: _condition == InspectionCondition.damaged,
                          onTap: () => setState(() {
                            _condition = InspectionCondition.damaged;
                            _releaseFullRefund = false;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.lavenderSoft,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusLg),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Security Deposit: ${CurrencyFormatter.format(order.depositAmount)}',
                            style: AppTextStyles.cardTitle,
                          ),
                          if (order.lateFeeAmount > 0) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Late Return Fee (${order.lateDays} day${order.lateDays == 1 ? '' : 's'} · 50%/day): +${CurrencyFormatter.format(order.lateFeeAmount)} to payout',
                              style: AppTextStyles.caption.copyWith(
                                color: AppColors.dangerRed,
                                fontVariations: const [
                                  FontVariation('wght', 700),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          _RadioOptionRow(
                            label:
                                'Release Full ${CurrencyFormatter.format(order.depositAmount)} Refund',
                            selected: _releaseFullRefund,
                            onTap: () =>
                                setState(() => _releaseFullRefund = true),
                          ),
                          const SizedBox(height: 8),
                          _RadioOptionRow(
                            label: 'Deduct Damage Fee',
                            selected: !_releaseFullRefund,
                            onTap: () =>
                                setState(() => _releaseFullRefund = false),
                          ),
                          if (!_releaseFullRefund) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusSm,
                                ),
                              ),
                              child: TextField(
                                controller: _feeCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                style: AppTextStyles.bodyMedium,
                                decoration: const InputDecoration(
                                  prefixText: 'Fee Amount: ₹',
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: AppSpacing.screenPadding.copyWith(top: 8, bottom: 16),
              child: ProviderPrimaryButton(
                label: order.stage == OrderStage.completed
                    ? 'Inspection Completed'
                    : (_submitting ? 'Completing Return...' : 'Complete Return'),
                showArrow:
                    !_submitting && order.stage != OrderStage.completed,
                onPressed: (_submitting || order.stage == OrderStage.completed)
                    ? null
                    : () async {
                        final parsedFee = int.tryParse(
                              _feeCtrl.text.replaceAll(RegExp('[^0-9]'), ''),
                            ) ??
                            0;
                        if (!_releaseFullRefund &&
                            (parsedFee <= 0 ||
                                parsedFee > order.depositAmount)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Enter a damage fee between ₹1 and ${CurrencyFormatter.format(order.depositAmount)}.',
                              ),
                            ),
                          );
                          return;
                        }
                        setState(() => _submitting = true);
                        try {
                          await ref
                              .read(ordersProvider.notifier)
                              .completeInspection(
                                orderId: order.id,
                                condition: _condition,
                                refundFull: _releaseFullRefund,
                                damageFee: _releaseFullRefund ? 0 : parsedFee,
                                photoBytesList: _capturedPhotos,
                                existingPhotoUrls: order.returnPhotos,
                              );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                _releaseFullRefund
                                    ? 'Completed return & released full deposit for ${order.code}'
                                    : 'Completed return with ${CurrencyFormatter.format(parsedFee)} damage deduction',
                              ),
                            ),
                          );
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go(AppRoutes.providerOrders);
                          }
                        } catch (e) {
                          if (!context.mounted) return;
                          setState(() => _submitting = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.toString())),
                          );
                        }
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConditionChip extends StatelessWidget {
  const _ConditionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.mintSoft : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        side: BorderSide(
          color: selected ? AppColors.mintBannerBorder : AppColors.border,
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(
                  Icons.check,
                  size: 14,
                  color: AppColors.mintDeep,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: AppTextStyles.pillLabel.copyWith(
                  color: selected ? AppColors.mintDeep : AppColors.textPrimary,
                  fontVariations: [
                    FontVariation('wght', selected ? 600 : 500),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadioOptionRow extends StatelessWidget {
  const _RadioOptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? AppColors.surface : AppColors.transparent,
              border: Border.all(
                color: selected ? AppColors.primaryDark : AppColors.textSecondary,
                width: selected ? 5 : 1.5,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.bodyRegular,
            ),
          ),
        ],
      ),
    );
  }
}
