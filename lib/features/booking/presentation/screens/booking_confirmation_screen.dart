import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/order_summary_card.dart';
import '../../../../core/widgets/outlined_pill_button.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/rentiq_loader.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../providers/booking_provider.dart';

/// Tracks which booking IDs already played the confetti burst so navigating back
/// or rebuilding never replays the celebration.
final Set<String> _celebratedOrderIds = <String>{};

/// Screen 12: Booking Confirmation with one-shot party-popper confetti animation,
/// light haptic feedback, and reduce-motion support.
class BookingConfirmationScreen extends ConsumerStatefulWidget {
  const BookingConfirmationScreen({
    super.key,
    required this.orderId,
  });

  final String orderId;

  @override
  ConsumerState<BookingConfirmationScreen> createState() =>
      _BookingConfirmationScreenState();
}

class _BookingConfirmationScreenState
    extends ConsumerState<BookingConfirmationScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _confettiCtrl;
  late final List<_ConfettiPiece> _pieces;
  bool _triggered = false;

  @override
  void initState() {
    super.initState();
    _confettiCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    final rng = math.Random(42);
    const palette = [
      AppColors.primaryBlue,
      AppColors.ratingGold,
      AppColors.walletBadgeAccent,
      AppColors.accentPink,
      AppColors.accentPurple,
      AppColors.accentOrange,
    ];
    _pieces = List.generate(48, (i) {
      final angle = -math.pi / 2 + (rng.nextDouble() - 0.5) * 1.9;
      final speed = 180 + rng.nextDouble() * 240;
      return _ConfettiPiece(
        color: palette[i % palette.length],
        vx: math.cos(angle) * speed,
        vy: math.sin(angle) * speed - 80,
        size: 6 + rng.nextDouble() * 6,
        rotationSpeed: (rng.nextDouble() - 0.5) * 10,
        isCircle: i % 3 == 0,
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final decodedId = Uri.decodeComponent(widget.orderId);
    if (_triggered || _celebratedOrderIds.contains(decodedId)) return;
    _triggered = true;
    _celebratedOrderIds.add(decodedId);

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    HapticFeedback.lightImpact();
    if (!reduceMotion) {
      _confettiCtrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _confettiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bookingsAsync = ref.watch(bookingsProvider);
    final decodedId = Uri.decodeComponent(widget.orderId);

    return bookingsAsync.when(
      data: (bookings) {
        if (bookings.isEmpty) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: EmptyStateView(
                icon: Icons.check_circle_outline_rounded,
                title: 'No booking found',
                subtitle: 'Return home to browse rentals.',
                actionLabel: 'Back to Home',
                onAction: () => context.go(AppRoutes.home),
              ),
            ),
          );
        }
        final booking = bookings.where((b) => b.id == decodedId).firstOrNull;
        if (booking == null) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: Center(
              child: EmptyStateView(
                icon: Icons.receipt_long_outlined,
                title: 'Booking not found',
                subtitle: 'This booking could not be located in your recent orders.',
                actionLabel: 'Back to Home',
                onAction: () => context.go(AppRoutes.home),
              ),
            ),
          );
        }
        final startStr = DateFormat('dd MMM').format(booking.startDate);
        final endStr = DateFormat('dd MMM, yyyy').format(booking.endDate);

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) context.go(AppRoutes.home);
          },
          child: Scaffold(
            backgroundColor: AppColors.background,
            body: Stack(
              children: [
                SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: Responsive.clampWidth(context),
                      ),
                      child: Column(
                        children: [
                          AppHeaderBar(
                            onBack: () => context.go(AppRoutes.home),
                          ),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                return SingleChildScrollView(
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: constraints.maxHeight,
                                    ),
                                    child: IntrinsicHeight(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal:
                                              AppSpacing.screenHorizontal,
                                        ),
                                        child: Column(
                                          children: [
                                            const Spacer(flex: 2),
                                            SizedBox(
                                              width: 120,
                                              height: 100,
                                              child: Stack(
                                                alignment: Alignment.center,
                                                children: [
                                                  Container(
                                                    width: 78,
                                                    height: 78,
                                                    decoration:
                                                        const BoxDecoration(
                                                      color: AppColors
                                                          .walletBadgeFill,
                                                      shape: BoxShape.circle,
                                                    ),
                                                    alignment: Alignment.center,
                                                    child: const Icon(
                                                      Icons.check_rounded,
                                                      size: 40,
                                                      color: AppColors
                                                          .walletBadgeAccent,
                                                    ),
                                                  ),
                                                  const Positioned(
                                                    top: 6,
                                                    right: 10,
                                                    child: Icon(
                                                      Icons.celebration_rounded,
                                                      size: 20,
                                                      color: AppColors
                                                          .ordersAccentOrange,
                                                    ),
                                                  ),
                                                  const Positioned(
                                                    bottom: 8,
                                                    left: 14,
                                                    child: Icon(
                                                      Icons.auto_awesome,
                                                      size: 16,
                                                      color:
                                                          AppColors.ratingGold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 18),
                                            Text(
                                              'Booking Confirmed!',
                                              textAlign: TextAlign.center,
                                              style: AppTypography
                                                      .headlineLarge()
                                                  .copyWith(fontSize: 23),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              'Your rental is confirmed and scheduled\nfor delivery.',
                                              textAlign: TextAlign.center,
                                              style: AppTypography.body(
                                                color: AppColors.textSecondary,
                                              ).copyWith(
                                                fontSize: 13.5,
                                                height: 1.4,
                                              ),
                                            ),
                                            const SizedBox(height: 24),
                                            OrderSummaryCard(
                                              imageAsset:
                                                  booking.product.imageAsset,
                                              details: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    booking.product.name,
                                                    style: AppTypography
                                                            .cardTitle()
                                                        .copyWith(
                                                      fontSize: 14.5,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    'Booking ID: ${booking.id}',
                                                    style: AppTypography
                                                            .bodySmall(
                                                      color: AppColors
                                                          .textSecondary,
                                                    ).copyWith(fontSize: 12.5),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '$startStr - $endStr',
                                                    style: AppTypography
                                                            .bodySmall(
                                                      color: AppColors
                                                          .textSecondary,
                                                    ).copyWith(fontSize: 12.5),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    'Total Paid: ${CurrencyFormatter.format(booking.totalPaid)}',
                                                    style: AppTypography
                                                            .cardTitle()
                                                        .copyWith(
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const Spacer(flex: 3),
                                            PrimaryPillButton(
                                              label: 'Track Order',
                                              showTrailingArrow: true,
                                              onPressed: () => context.push(
                                                '/tracking/${Uri.encodeComponent(booking.id)}',
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            OutlinedPillButton(
                                              label: 'Back to Home',
                                              onPressed: () =>
                                                  context.go(AppRoutes.home),
                                            ),
                                            const SizedBox(height: 16),
                                          ],
                                        ),
                                      ),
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
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _confettiCtrl,
                      builder: (_, _) => CustomPaint(
                        painter: _ConfettiPainter(
                          progress: _confettiCtrl.value,
                          pieces: _pieces,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const Scaffold(
        body: RentiqLoader.fullScreen(message: 'Confirming booking...'),
      ),
      error: (_, _) => const Scaffold(
        body: Center(child: Text('Unable to load confirmation')),
      ),
    );
  }
}

class _ConfettiPiece {
  const _ConfettiPiece({
    required this.color,
    required this.vx,
    required this.vy,
    required this.size,
    required this.rotationSpeed,
    required this.isCircle,
  });

  final Color color;
  final double vx;
  final double vy;
  final double size;
  final double rotationSpeed;
  final bool isCircle;
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter({required this.progress, required this.pieces});
  final double progress;
  final List<_ConfettiPiece> pieces;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final t = progress * 2.6;
    final origin = Offset(size.width / 2, size.height * 0.28);
    final opacity = (1.0 - Curves.easeIn.transform(progress)).clamp(0.0, 1.0);
    const gravity = 420.0;

    for (final p in pieces) {
      final dx = origin.dx + p.vx * t;
      final dy = origin.dy + p.vy * t + 0.5 * gravity * t * t;
      final paint = Paint()..color = p.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(dx, dy);
      canvas.rotate(p.rotationSpeed * t);
      if (p.isCircle) {
        canvas.drawCircle(Offset.zero, p.size / 2, paint);
      } else {
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: p.size,
            height: p.size * 0.55,
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.progress != progress;
}
