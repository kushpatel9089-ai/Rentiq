import 'package:material_ui/material_ui.dart';
import '../constants/app_spacing.dart';
import '../theme/app_typography.dart';
import 'circle_icon_button.dart';

/// Consistent header bar matching Screens 02 and 06–20.
class AppHeaderBar extends StatelessWidget {
  const AppHeaderBar({
    super.key,
    this.title,
    this.onBack,
    this.trailing,
    this.showBackButton = true,
  });

  final String? title;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenHorizontal,
        vertical: 10,
      ),
      child: SizedBox(
        height: 42,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (showBackButton)
              Align(
                alignment: Alignment.centerLeft,
                child: CircleIconButton(
                  icon: Icons.arrow_back_rounded,
                  onTap: onBack ?? () => Navigator.of(context).maybePop(),
                ),
              ),
            if (title != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 52),
                child: Text(
                  title!,
                  style: AppTypography.appBarTitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (trailing != null)
              Align(
                alignment: Alignment.centerRight,
                child: trailing!,
              ),
          ],
        ),
      ),
    );
  }
}
