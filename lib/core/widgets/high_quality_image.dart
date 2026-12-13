import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';

/// Unified high-quality image renderer for local assets and remote URLs.
/// Uses `FilterQuality.high`, preserves aspect ratios with [fit], calculates
/// `cacheWidth` / `memCacheWidth` from the device pixel ratio, and wraps network
/// images in [CachedNetworkImage] with placeholder & error states.
class HighQualityImage extends StatelessWidget {
  const HighQualityImage({
    super.key,
    required this.source,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.semanticLabel,
  });

  final String source;
  final double? width;
  final double? height;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final String? semanticLabel;

  bool get _isNetwork =>
      source.startsWith('http://') || source.startsWith('https://');

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final double? targetLogicalWidth =
            (width != null && width!.isFinite)
                ? width
                : (constraints.hasBoundedWidth && constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : null);
        final int? targetCacheWidth = (targetLogicalWidth != null &&
                targetLogicalWidth.isFinite &&
                targetLogicalWidth > 0)
            ? (targetLogicalWidth * dpr).round().clamp(1, 2400)
            : null;

        if (_isNetwork) {
          return CachedNetworkImage(
            imageUrl: source,
            width: width,
            height: height,
            fit: fit,
            alignment: alignment is Alignment ? alignment as Alignment : Alignment.center,
            filterQuality: FilterQuality.high,
            memCacheWidth: targetCacheWidth,
            placeholder: (_, _) => Container(
              width: width,
              height: height,
              color: AppColors.surfaceTile,
              alignment: Alignment.center,
              child: const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
            errorWidget: (_, _, _) => Container(
              width: width,
              height: height,
              color: AppColors.surfaceTile,
              alignment: Alignment.center,
              child: const Icon(
                Icons.broken_image_outlined,
                color: AppColors.textMuted,
              ),
            ),
          );
        }

        return Image.asset(
          source,
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
          filterQuality: FilterQuality.high,
          cacheWidth: targetCacheWidth,
          semanticLabel: semanticLabel,
          errorBuilder: (_, _, _) => Container(
            width: width,
            height: height,
            color: AppColors.surfaceTile,
            alignment: Alignment.center,
            child: const Icon(
              Icons.broken_image_outlined,
              color: AppColors.textMuted,
            ),
          ),
        );
      },
    );
  }
}
