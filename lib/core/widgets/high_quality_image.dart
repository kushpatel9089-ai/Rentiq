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

  Widget _buildFallback({double? boxWidth, double? boxHeight}) {
    return Container(
      width: boxWidth,
      height: boxHeight,
      color: backgroundColor,
      alignment: Alignment.center,
      child: Icon(
        fallbackIcon,
        color: errorIconColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trimmedSource = source.trim();
    if (trimmedSource.isEmpty) {
      return _buildFallback(boxWidth: width, boxHeight: height);
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final double? targetLogicalWidth =
            (width != null && width!.isFinite)
                ? width
                : (constraints.hasBoundedWidth && constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : null);
        final double? targetLogicalHeight =
            (height != null && height!.isFinite)
                ? height
                : (constraints.hasBoundedHeight && constraints.maxHeight.isFinite
                    ? constraints.maxHeight
                    : null);
        final int? targetCacheWidth = (targetLogicalWidth != null &&
                targetLogicalWidth.isFinite &&
                targetLogicalWidth > 0)
            ? (targetLogicalWidth * dpr).round().clamp(1, 2000)
            : null;
        final int? targetCacheHeight = (targetLogicalHeight != null &&
                targetLogicalHeight.isFinite &&
                targetLogicalHeight > 0)
            ? (targetLogicalHeight * dpr).round().clamp(1, 2000)
            : null;

        if (_isNetwork) {
          return CachedNetworkImage(
            imageUrl: trimmedSource,
            width: width,
            height: height,
            fit: fit,
            alignment:
                alignment is Alignment ? alignment as Alignment : Alignment.center,
            filterQuality: FilterQuality.high,
            fadeInDuration: const Duration(milliseconds: 180),
            // Cap disk & memory decode sizes cleanly without distorting aspect ratio.
            maxWidthDiskCache: targetCacheWidth,
            maxHeightDiskCache: targetCacheHeight,
            memCacheWidth: targetCacheWidth,
            placeholder: (_, _) => Container(
              width: width,
              height: height,
              color: backgroundColor,
              alignment: Alignment.center,
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: progressColor,
                ),
              ),
            ),
            errorWidget: (_, _, _) => _buildFallback(
              boxWidth: width,
              boxHeight: height,
            ),
          );
        }

        return Image.asset(
          trimmedSource,
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
          filterQuality: FilterQuality.high,
          cacheWidth: targetCacheWidth,
          semanticLabel: semanticLabel,
          errorBuilder: (_, _, _) => _buildFallback(
            boxWidth: width,
            boxHeight: height,
          ),
        );
      },
    );
  }
}
