import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/filter_chip_pill.dart';
import '../../../../core/widgets/interactive_rating_stars.dart';
import '../../../../core/widgets/order_summary_card.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../domain/booking.dart';
import '../providers/booking_provider.dart';

/// Screen 18: Review & Rating matching `sheet_17_20_post_rental.jpg` Col 2.
class ReviewRatingScreen extends ConsumerStatefulWidget {
  const ReviewRatingScreen({
    super.key,
    required this.orderId,
  });

  final String orderId;

  @override
  ConsumerState<ReviewRatingScreen> createState() => _ReviewRatingScreenState();
}

class _ReviewRatingScreenState extends ConsumerState<ReviewRatingScreen> {
  int _rating = 0;
  final Set<String> _selectedTags = {};
  final TextEditingController _reviewController = TextEditingController();
  bool _photoAttached = false;
  Uint8List? _photoBytes;
  bool _submitting = false;

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _photoAttached = true;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to pick photo.')),
      );
    }
  }

  Future<void> _submitReview(RentalBooking booking) async {
    if (_submitting) return;
    if (_rating < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a star rating.')),
      );
      return;
    }
    if (_selectedTags.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one review option.'),
        ),
      );
      return;
    }
    final comment = _reviewController.text.trim();
    if (comment.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please write a short review comment.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final photoUrls = <String>[];
      if (_photoBytes != null) {
        final url = await StorageService.uploadReturnPhoto(
          bookingId: 'review_${booking.id}',
          bytes: _photoBytes!,
        );
        photoUrls.add(url);
      }
      await ref.read(bookingsProvider.notifier).submitReview(
            bookingId: booking.id,
            rating: _rating.toDouble(),
            tags: _selectedTags.toList(),
            comment: comment,
            photoUrls: photoUrls,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thanks for sharing your review!')),
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.rentalHistory);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  static const _tags = [
    'Clean Condition',
    'Fast Delivery',
    'Great Value',
    'Smooth Return',
  ];

  @override
  void dispose() {
    _reviewController.dispose();
    super.dispose();
  }

  String get _ratingLabel {
    switch (_rating) {
      case 0:
        return 'Tap a star to rate';
      case 5:
        return 'Excellent Experience!';
      case 4:
        return 'Great Experience!';
      case 3:
        return 'Good Experience';
      case 2:
        return 'Fair Experience';
      default:
        return 'Needs Improvement';
    }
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
              child: Column(
                children: [
                  AppHeaderBar(
                    title: 'Review & Rating',
                    onBack: () => popOrGo(context, AppRoutes.rentalHistory),
                  ),
                  const Expanded(
                    child: EmptyStateView(
                      icon: Icons.rate_review_outlined,
                      title: 'No booking found',
                      subtitle: 'Select a completed rental to review.',
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        final booking = bookings.where((b) => b.id == decodedId).firstOrNull;
        if (booking == null) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: Column(
                children: [
                  AppHeaderBar(
                    title: 'Rate & Review',
                    onBack: () => popOrGo(context, AppRoutes.bookings),
                  ),
                  const Expanded(
                    child: EmptyStateView(
                      icon: Icons.rate_review_outlined,
                      title: 'Booking not found',
                      subtitle: 'Select a completed rental to review.',
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        final startStr = DateFormat('dd MMM').format(booking.startDate);
        final endStr = DateFormat('dd MMM, yyyy').format(booking.endDate);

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
                      title: 'Review & Rating',
                      onBack: () => popOrGo(context, AppRoutes.bookings),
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
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OrderSummaryCard(
                              imageAsset: booking.product.imageAsset,
                              padding: const EdgeInsets.all(12),
                              details: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    booking.product.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.cardTitle()
                                        .copyWith(fontSize: 15),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$startStr - $endStr',
                                    style: AppTypography.bodySmall(
                                      color: AppColors.textSecondary,
                                    ).copyWith(fontSize: 12),
                                  ),
                                  const SizedBox(height: 3),
                                  RichText(
                                    text: TextSpan(
                                      text: CurrencyFormatter.format(
                                        booking.product
                                            .priceForPlan(booking.planType),
                                      ),
                                      style: AppTypography.cardTitle().copyWith(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      children: [
                                        TextSpan(
                                          text:
                                              ' / ${booking.product.unitForPlan(booking.planType)}',
                                          style: AppTypography.bodySmall(
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 22),
                            InteractiveRatingStars(
                              rating: _rating,
                              onChanged: (val) => setState(() => _rating = val),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _ratingLabel,
                              textAlign: TextAlign.center,
                              style: AppTypography.cardTitle().copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 8,
                              runSpacing: 8,
                              children: _tags.map((tag) {
                                final selected = _selectedTags.contains(tag);
                                return FilterChipPill(
                                  label: tag,
                                  selected: selected,
                                  onTap: () {
                                    setState(() {
                                      if (selected) {
                                        _selectedTags.remove(tag);
                                      } else {
                                        _selectedTags.add(tag);
                                      }
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 18),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.borderLight),
                              ),
                              child: TextField(
                                controller: _reviewController,
                                minLines: 3,
                                maxLines: 5,
                                style: AppTypography.body().copyWith(
                                  fontSize: 13.5,
                                ),
                                decoration: InputDecoration(
                                  border: InputBorder.none,
                                  isDense: true,
                                  hintText: 'Share your experience...',
                                  hintStyle: AppTypography.bodySmall(
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: GestureDetector(
                                onTap: _pickPhoto,
                                child: CustomPaint(
                                  painter: _DashedBorderPainter(
                                    color: _photoAttached
                                        ? AppColors.tealAccent
                                        : AppColors.border,
                                    radius: 14,
                                  ),
                                  child: Container(
                                    width: 104,
                                    height: 98,
                                    decoration: BoxDecoration(
                                      color: _photoAttached
                                          ? AppColors.mintSoft
                                          : AppColors.surfaceSubtle,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          _photoAttached
                                              ? Icons.check_circle_outline
                                              : Icons.camera_alt_outlined,
                                          size: 26,
                                          color: _photoAttached
                                              ? AppColors.deepMint
                                              : AppColors.primaryDark,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          _photoAttached
                                              ? '1 Photo Added'
                                              : 'Add Photos',
                                          style: AppTypography.caption(
                                            color: _photoAttached
                                                ? AppColors.deepMint
                                                : AppColors.textPrimary,
                                          ).copyWith(fontSize: 11.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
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
                        label: 'Submit Review',
                        showTrailingArrow: true,
                        isLoading: _submitting,
                        onPressed: _submitting
                            ? null
                            : () => _submitReview(booking),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      loading: () => const Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(child: ListSkeletonView(itemCount: 3)),
      ),
      error: (e, st) => Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: ErrorStateView(
            message: 'Unable to load order for review.',
            onRetry: () => ref.invalidate(bookingsStreamProvider),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      const dash = 5.0;
      const gap = 4.0;
      while (distance < metric.length) {
        final next = (distance + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}
