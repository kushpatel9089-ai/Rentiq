import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';

/// Interactive 5-star rating bar matching Screen 18 (Review & Rating).
class InteractiveRatingStars extends StatelessWidget {
  const InteractiveRatingStars({
    super.key,
    required this.rating,
    required this.onChanged,
  });

  final int rating;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(5, (index) {
        final starValue = index + 1;
        final active = starValue <= rating;
        return GestureDetector(
          onTap: () => onChanged(starValue),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(
              Icons.star_rounded,
              size: 40,
              color: active ? AppColors.tealAccent : AppColors.border,
            ),
          ),
        );
      }),
    );
  }
}
