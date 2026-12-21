import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Full-width dark pill slider CTA with a draggable circular thumb labeled "Get Started".
/// Completes [onPressed] only when dragged to the end; otherwise animates back to start.
class OnboardingNextButton extends StatefulWidget {
  const OnboardingNextButton({
    super.key,
    required this.isLastPage,
    required this.onPressed,
    this.height = 64,
    this.label = 'Get Started',
  });

  final bool isLastPage;
  final VoidCallback onPressed;
  final double height;
  final String label;

  @override
  State<OnboardingNextButton> createState() => _OnboardingNextButtonState();
}

class _OnboardingNextButtonState extends State<OnboardingNextButton>
    with SingleTickerProviderStateMixin {
  AnimationController? _resetController;
  Animation<double>? _offsetAnimation;
  double _dragOffset = 0;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _resetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
  }

  @override
  void dispose() {
    _resetController?.dispose();
    super.dispose();
  }

  void _animateTo(double target, {VoidCallback? onEnd}) {
    final controller = _resetController;
    if (controller == null) return;
    controller.stop();
    final anim = Tween<double>(begin: _dragOffset, end: target).animate(
      CurvedAnimation(parent: controller, curve: Curves.easeOutCubic),
    );
    void listener() {
      if (mounted) {
        setState(() => _dragOffset = anim.value);
      }
    }

    _offsetAnimation?.removeListener(listener);
    _offsetAnimation = anim..addListener(listener);
    controller
      ..reset()
      ..forward().whenComplete(() {
        anim.removeListener(listener);
        if (mounted) onEnd?.call();
      });
  }

  void _onDragStart(DragStartDetails details) {
    if (_completed) return;
    _resetController?.stop();
  }

  void _onDragUpdate(DragUpdateDetails details, double maxDrag) {
    if (_completed || maxDrag <= 0) return;
    setState(() {
      _dragOffset = (_dragOffset + details.delta.dx).clamp(0.0, maxDrag);
    });
  }

  void _onDragEnd(DragEndDetails details, double maxDrag) {
    if (_completed || maxDrag <= 0) return;
    if (_dragOffset >= maxDrag * 0.90) {
      _completed = true;
      _animateTo(maxDrag, onEnd: () {
        widget.onPressed();
        if (mounted) {
          setState(() {
            _completed = false;
            _dragOffset = 0;
          });
        }
      });
    } else {
      _animateTo(0);
    }
  }

  void _onDragCancel() {
    if (_completed) return;
    _animateTo(0);
  }

  @override
  Widget build(BuildContext context) {
    const horizontalPadding = 8.0;
    final thumbSize = widget.height - 14;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDrag =
            (constraints.maxWidth - thumbSize - horizontalPadding * 2)
                .clamp(0.0, double.infinity);
        final clampedOffset = _dragOffset.clamp(0.0, maxDrag);
        final progress = maxDrag > 0 ? clampedOffset / maxDrag : 0.0;

        return Semantics(
          button: true,
          label: 'Slide to ${widget.label}',
          onTap: widget.onPressed,
          child: SizedBox(
            width: double.infinity,
            height: widget.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.onboardingCardDark,
                borderRadius: BorderRadius.circular(widget.height / 2),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Opacity(
                      opacity: (1.0 - progress * 1.15).clamp(0.0, 1.0),
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: widget.height),
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.onboardingCta(),
                        ),
                      ),
                    ),
                    Positioned(
                      left: clampedOffset,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: _onDragStart,
                        onHorizontalDragUpdate: (d) =>
                            _onDragUpdate(d, maxDrag),
                        onHorizontalDragEnd: (d) => _onDragEnd(d, maxDrag),
                        onHorizontalDragCancel: _onDragCancel,
                        child: Container(
                          width: thumbSize,
                          height: thumbSize,
                          decoration: const BoxDecoration(
                            color: AppColors.onboardingArrowCircle,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 20,
                            color: AppColors.onboardingCardDark,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
