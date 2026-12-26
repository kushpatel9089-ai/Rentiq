import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_typography.dart';
import 'outlined_pill_button.dart';

/// Smooth GPU-friendly shimmer placeholder matching Rentiq's surface palette.
/// Automatically falls back to a static placeholder when reduced-motion is on.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    required this.height,
    this.width = double.infinity,
    this.borderRadius = 14,
  });

  final double height;
  final double width;
  final double borderRadius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (disableAnimations) {
      if (_controller.isAnimating) _controller.stop();
    } else if (!_started) {
      _started = true;
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (disableAnimations) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final slide = (_controller.value * 2.4) - 1.2;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              begin: Alignment(slide - 1.0, -0.2),
              end: Alignment(slide + 1.0, 0.2),
              colors: const [
                AppColors.borderLight,
                AppColors.surfaceSubtle,
                AppColors.borderLight,
              ],
              stops: const [0.15, 0.5, 0.85],
            ),
          ),
        );
      },
    );
  }
}

/// Card-shaped skeleton matching Rentiq's list rows (thumbnail, title, meta).
class SkeletonCardTile extends StatelessWidget {
  const SkeletonCardTile({super.key, this.height = 92});

  final double height;

  @override
  Widget build(BuildContext context) {
    final thumbSize = (height - 28).clamp(44.0, 76.0);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SkeletonBox(width: thumbSize, height: thumbSize, borderRadius: 12),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(height: 14, width: 170, borderRadius: 6),
                SizedBox(height: 8),
                SkeletonBox(height: 11, width: 118, borderRadius: 6),
                SizedBox(height: 10),
                SkeletonBox(height: 13, width: 78, borderRadius: 6),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ListSkeletonView extends StatelessWidget {
  const ListSkeletonView({
    super.key,
    this.itemCount = 4,
    this.itemHeight = 92,
    this.shrinkWrap = false,
  });

  final int itemCount;
  final double itemHeight;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: shrinkWrap
          ? EdgeInsets.zero
          : const EdgeInsets.all(AppSpacing.screenHorizontal),
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, _) => SkeletonCardTile(height: itemHeight),
    );
  }
}

/// 2-column shimmering product grid matching Home, Search, and Categories cards.
class ProductGridSkeletonView extends StatelessWidget {
  const ProductGridSkeletonView({
    super.key,
    this.itemCount = 4,
    this.shrinkWrap = false,
    this.padding = AppSpacing.screenPadding,
  });

  final int itemCount;
  final bool shrinkWrap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: padding,
      itemCount: itemCount,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.72,
      ),
      itemBuilder: (_, _) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.brLg,
          border: Border.all(color: AppColors.borderLight),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: SkeletonBox(height: double.infinity, borderRadius: 12)),
            SizedBox(height: 10),
            SkeletonBox(height: 13, width: 112, borderRadius: 6),
            SizedBox(height: 6),
            SkeletonBox(height: 11, width: 76, borderRadius: 6),
            SizedBox(height: 8),
            SkeletonBox(height: 14, width: 88, borderRadius: 6),
          ],
        ),
      ),
    );
  }
}

/// 2x2 category bento placeholder matching Home's category grid.
class CategoryGridSkeletonView extends StatelessWidget {
  const CategoryGridSkeletonView({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: AppSpacing.screenPadding,
      child: GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.96,
        children: List.generate(
          4,
          (_) => Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.brXl,
              border: Border.all(color: AppColors.borderLight),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(height: 16, width: 96, borderRadius: 6),
                SizedBox(height: 6),
                SkeletonBox(height: 11, width: 118, borderRadius: 6),
                Spacer(),
                SkeletonBox(height: 76, borderRadius: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-page shimmer matching Product Details and Rental Duration screens.
class ProductDetailSkeletonView extends StatelessWidget {
  const ProductDetailSkeletonView({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
              children: const [
                SkeletonBox(height: 260, borderRadius: 20),
                SizedBox(height: 18),
                SkeletonBox(height: 22, width: 220, borderRadius: 8),
                SizedBox(height: 10),
                SkeletonBox(height: 14, width: 140, borderRadius: 6),
                SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: SkeletonBox(height: 54, borderRadius: 14)),
                    SizedBox(width: 10),
                    Expanded(child: SkeletonBox(height: 54, borderRadius: 14)),
                    SizedBox(width: 10),
                    Expanded(child: SkeletonBox(height: 54, borderRadius: 14)),
                  ],
                ),
                SizedBox(height: 18),
                SkeletonBox(height: 14, borderRadius: 6),
                SizedBox(height: 8),
                SkeletonBox(height: 14, width: 240, borderRadius: 6),
                SizedBox(height: 8),
                SkeletonBox(height: 14, width: 190, borderRadius: 6),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.borderLight)),
            ),
            child: const SkeletonBox(height: 52, borderRadius: 28),
          ),
        ],
      ),
    );
  }
}

/// Map + timeline shimmer matching Delivery Tracking screen.
class TrackingSkeletonView extends StatelessWidget {
  const TrackingSkeletonView({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
        children: const [
          SkeletonBox(height: 44, width: 190, borderRadius: 10),
          SizedBox(height: 14),
          SkeletonBox(height: 210, borderRadius: 20),
          SizedBox(height: 16),
          SkeletonCardTile(height: 78),
          SizedBox(height: 16),
          SkeletonBox(height: 18, width: 160, borderRadius: 6),
          SizedBox(height: 12),
          SkeletonBox(height: 42, borderRadius: 12),
          SizedBox(height: 10),
          SkeletonBox(height: 42, borderRadius: 12),
          SizedBox(height: 10),
          SkeletonBox(height: 42, borderRadius: 12),
          SizedBox(height: 10),
          SkeletonBox(height: 42, borderRadius: 12),
        ],
      ),
    );
  }
}

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: AppColors.surfaceSubtle,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 30, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.sectionTitle(),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: AppTypography.bodySmall(color: AppColors.textSecondary),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: 180,
                child: OutlinedPillButton(
                  label: actionLabel!,
                  onPressed: onAction,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyStateView(
      icon: Icons.cloud_off_rounded,
      title: 'Something went wrong',
      subtitle: message,
      actionLabel: 'Retry',
      onAction: onRetry,
    );
  }
}
