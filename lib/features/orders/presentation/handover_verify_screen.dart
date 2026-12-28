import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_feedback_dialog.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../routes/app_router.dart';
import '../providers/orders_provider.dart';

/// 06 Handover Verification: Renter QR scan, 4-digit OTP, & pre-handover checklist.
class HandoverVerifyScreen extends ConsumerStatefulWidget {
  const HandoverVerifyScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<HandoverVerifyScreen> createState() =>
      _HandoverVerifyScreenState();
}

class _HandoverVerifyScreenState extends ConsumerState<HandoverVerifyScreen> {
  late final List<TextEditingController> _otpControllers;
  late final List<FocusNode> _focusNodes;
  late final List<FocusNode> _keyListenerNodes;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _otpControllers = List.generate(4, (_) => TextEditingController());
    _focusNodes = List.generate(4, (_) => FocusNode());
    _keyListenerNodes =
        List.generate(4, (_) => FocusNode(skipTraversal: true));
  }

  @override
  void didUpdateWidget(covariant HandoverVerifyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderId != widget.orderId) {
      _initialized = false;
    }
  }

  @override
  void dispose() {
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    for (final k in _keyListenerNodes) {
      k.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ordersState = ref.watch(ordersProvider);
    final order = ordersState.orders
        .where((o) => o.id == widget.orderId)
        .firstOrNull;
    if (order == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              ProviderHeaderBar(
                title: 'Verify Handover',
                onBack: () => context.canPop()
                    ? context.pop()
                    : context.go(AppRoutes.providerOrders),
              ),
              const Expanded(
                child: Center(
                  child: Text('No matching order found.'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (!_initialized) {
      // Do not pre-fill OTP in the provider UI; renter reads OTP aloud at handover.
      _initialized = true;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Handover Verification',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go(AppRoutes.providerOrders),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 20),
                child: Column(
                  children: [
                    _QrScanCard(
                      orderCode: order.code,
                      productTitle: order.productTitle,
                      onScanTap: () => showProviderInfoSheet(
                        context,
                        title: 'Renter QR Matched',
                        body: Text(
                          'QR verification matched ${order.renterName}\'s KYC identity for ${order.code} (${order.productTitle}).',
                          style: AppTextStyles.bodyRegular,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _OtpCard(
                      controllers: _otpControllers,
                      focusNodes: _focusNodes,
                      keyListenerNodes: _keyListenerNodes,
                    ),
                    const SizedBox(height: 14),
                    _ChecklistCard(
                      items: order.checklistItems,
                      checked: order.checklistChecked,
                      onToggle: (idx) => ref
                          .read(ordersProvider.notifier)
                          .toggleChecklist(order.id, idx),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: AppSpacing.screenPadding.copyWith(top: 8, bottom: 16),
              child: ProviderPrimaryButton(
                label: order.isFutureScheduled
                    ? 'Scheduled (Starts ${order.startDateIso.length >= 10 ? order.startDateIso.substring(0, 10) : order.dateRangeShort})'
                    : 'Confirm Handover',
                showArrow: !order.isFutureScheduled,
                onPressed: order.isFutureScheduled
                    ? null
                    : () async {
                  final otpValue =
                      _otpControllers.map((c) => c.text.trim()).join();
                  if (otpValue.length < 4) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Please enter the complete 4-digit handover OTP.',
                        ),
                      ),
                    );
                    return;
                  }
                  try {
                    await ref
                        .read(ordersProvider.notifier)
                        .confirmHandover(order.id, otpValue);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Handover confirmed for ${order.code}. Order is now In Use.',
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

class _QrScanCard extends StatelessWidget {
  const _QrScanCard({
    required this.orderCode,
    required this.productTitle,
    required this.onScanTap,
  });

  final String orderCode;
  final String productTitle;
  final VoidCallback onScanTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onScanTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        decoration: BoxDecoration(
          color: AppColors.heroDark,
          borderRadius: BorderRadius.circular(AppSpacing.radiusHero),
        ),
        child: Column(
          children: [
            Container(
              width: 124,
              height: 124,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: CustomPaint(
                painter: _QrBracketsPainter(),
                child: const Center(
                  child: Icon(
                    Icons.qr_code_2_rounded,
                    size: 76,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Scan Renter QR Code',
              style: AppTextStyles.sectionTitle.copyWith(
                color: AppColors.surface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Order $orderCode • $productTitle',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textOnDarkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QrBracketsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.primaryDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    const double len = 14;
    const double r = 6;
    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(0, len)
        ..lineTo(0, r)
        ..quadraticBezierTo(0, 0, r, 0)
        ..lineTo(len, 0),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - len, 0)
        ..lineTo(size.width - r, 0)
        ..quadraticBezierTo(size.width, 0, size.width, r)
        ..lineTo(size.width, len),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height - len)
        ..lineTo(0, size.height - r)
        ..quadraticBezierTo(0, size.height, r, size.height)
        ..lineTo(len, size.height),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - len, size.height)
        ..lineTo(size.width - r, size.height)
        ..quadraticBezierTo(
          size.width,
          size.height,
          size.width,
          size.height - r,
        )
        ..lineTo(size.width, size.height - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _OtpCard extends StatelessWidget {
  const _OtpCard({
    required this.controllers,
    required this.focusNodes,
    required this.keyListenerNodes,
  });

  final List<TextEditingController> controllers;
  final List<FocusNode> focusNodes;
  final List<FocusNode> keyListenerNodes;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: AppColors.lavenderSoft,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      child: Column(
        children: [
          Text(
            'Or Enter 4-Digit OTP',
            style: AppTextStyles.cardTitle.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(4, (i) {
              return Flexible(
                child: Padding(
                  padding: EdgeInsets.only(right: i == 3 ? 0 : 10),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 52,
                      minWidth: 44,
                      minHeight: 48,
                    ),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                        ),
                        child: KeyboardListener(
                          focusNode: keyListenerNodes[i],
                          onKeyEvent: (event) {
                            if (event is KeyDownEvent &&
                                event.logicalKey ==
                                    LogicalKeyboardKey.backspace &&
                                controllers[i].text.isEmpty &&
                                i > 0) {
                              controllers[i - 1].clear();
                              focusNodes[i - 1].requestFocus();
                            }
                          },
                          child: TextField(
                            controller: controllers[i],
                            focusNode: focusNodes[i],
                            textAlign: TextAlign.center,
                            keyboardType: TextInputType.number,
                            textInputAction: i == 3
                                ? TextInputAction.done
                                : TextInputAction.next,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            onChanged: (val) {
                              final digits =
                                  val.replaceAll(RegExp(r'\D'), '');
                              if (digits.length > 1) {
                                for (int k = 0; k < 4; k++) {
                                  controllers[k].text =
                                      k < digits.length ? digits[k] : '';
                                }
                                final next =
                                    digits.length >= 4 ? 3 : digits.length;
                                focusNodes[next].requestFocus();
                                return;
                              }
                              if (digits.isNotEmpty) {
                                controllers[i].value = TextEditingValue(
                                  text: digits,
                                  selection: const TextSelection.collapsed(
                                    offset: 1,
                                  ),
                                );
                                if (i < 3) {
                                  focusNodes[i + 1].requestFocus();
                                } else {
                                  focusNodes[i].unfocus();
                                }
                              }
                            },
                            style: AppTextStyles.screenTitle.copyWith(
                              fontSize: 20,
                              fontVariations: const [
                                FontVariation('wght', 700),
                              ],
                            ),
                            decoration: const InputDecoration(
                              counterText: '',
                              border: InputBorder.none,
                              isDense: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _ChecklistCard extends StatelessWidget {
  const _ChecklistCard({
    required this.items,
    required this.checked,
    required this.onToggle,
  });

  final List<String> items;
  final List<bool> checked;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pre-Handover Checklist', style: AppTextStyles.cardTitle),
          const SizedBox(height: 10),
          for (int i = 0; i < items.length; i++) ...[
            InkWell(
              onTap: () => onToggle(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Icon(
                      Icons.check,
                      size: 16,
                      color: checked[i]
                          ? AppColors.emerald
                          : AppColors.textMuted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        items[i],
                        style: AppTextStyles.bodyRegular.copyWith(
                          color: checked[i]
                              ? AppColors.textPrimary
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
