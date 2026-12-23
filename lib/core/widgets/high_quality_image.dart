import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';
import 'product_image.dart';

/// Unified high-quality image renderer for local assets and remote URLs.
/// Delegates network & missing/empty rendering to [ProductImage] for
/// `FilterQuality.high`, 10-second timeout, inline loader, and crisp SVG fallback.
class HighQualityImage extends StatelessWidget {
  const HighQualityImage({
    super.key,
    required this.source,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.semanticLabel,
    this.backgroundColor = AppColors.surfaceTile,
    this.errorIconColor = AppColors.textMuted,
    this.progressColor = AppColors.primaryDark,
    this.fallbackIcon = Icons.image_not_supported_outlined,
  });

  final String source;
  final double? width;
  final double? height;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final String? semanticLabel;
  final Color backgroundColor;
  final Color errorIconColor;
  final Color progressColor;
  final IconData fallbackIcon;

  bool get _isNetwork {
    final trimmed = source.trim();
    return trimmed.startsWith('http://') || trimmed.startsWith('https://');
  }

  @override
  Widget build(BuildContext context) {
    final trimmedSource = source.trim();
    if (_isNetwork || trimmedSource.isEmpty) {
      return ProductImage(
        source: trimmedSource,
        width: width,
        height: height,
        fit: fit,
        alignment:
            alignment is Alignment ? alignment as Alignment : Alignment.center,
        backgroundColor: backgroundColor,
      );
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final double? targetLogicalWidth = (width != null && width!.isFinite)
            ? width
            : (constraints.hasBoundedWidth && constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : null);
        final int? targetCacheWidth = (targetLogicalWidth != null &&
                targetLogicalWidth.isFinite &&
                targetLogicalWidth > 0)
            ? (targetLogicalWidth * dpr).round().clamp(1, 2000)
            : null;

        return Image.asset(
          trimmedSource,
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
          filterQuality: FilterQuality.high,
          cacheWidth: targetCacheWidth,
          semanticLabel: semanticLabel,
          errorBuilder: (_, _, _) => ProductImage(
            source: '',
            width: width,
            height: height,
            fit: fit,
            backgroundColor: backgroundColor,
          ),
        );
      },
    );
  }
}
