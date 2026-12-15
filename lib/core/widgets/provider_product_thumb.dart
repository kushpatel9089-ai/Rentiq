import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/profile/providers/profile_provider.dart';
import '../constants/app_assets.dart';
import '../constants/app_spacing.dart';
import '../theme/app_colors.dart';
import 'high_quality_image.dart';

/// Rounded square product thumbnail supporting local uploaded bytes or asset paths.
class ProviderProductThumb extends StatelessWidget {
  const ProviderProductThumb({
    super.key,
    required this.assetPath,
    this.imageBytes,
    this.size = 64,
    this.padding = 6,
    this.radius = AppSpacing.radiusMd,
    this.backgroundColor = AppColors.surfaceThumb,
  });

  final String assetPath;
  final Uint8List? imageBytes;
  final double size;
  final double padding;
  final double radius;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final trimmedPath = assetPath.trim();
    final hasBytes = imageBytes != null && imageBytes!.isNotEmpty;
    final hasImage = hasBytes || trimmedPath.isNotEmpty;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final cacheDim = (size * dpr).round();

    return Container(
      width: size,
      height: size,
      padding: hasImage ? EdgeInsets.zero : EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: hasBytes
            ? Image.memory(
                imageBytes!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.high,
                cacheWidth: cacheDim,
                cacheHeight: cacheDim,
                errorBuilder: (_, _, _) => HighQualityImage(
                  source: trimmedPath,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  backgroundColor: backgroundColor,
                  fallbackIcon: Icons.inventory_2_outlined,
                ),
              )
            : trimmedPath.isEmpty
                ? Icon(
                    Icons.inventory_2_outlined,
                    size: size * 0.42,
                    color: AppColors.textMuted,
                  )
                : HighQualityImage(
                    source: trimmedPath,
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                    backgroundColor: backgroundColor,
                    fallbackIcon: Icons.inventory_2_outlined,
                  ),
      ),
    );
  }
}

/// Circular cropped renter or provider avatar supporting network URLs & initial fallbacks.
class ProviderAvatar extends StatelessWidget {
  const ProviderAvatar({
    super.key,
    required this.assetPath,
    this.size = 40,
    this.nameFallback = '',
  });

  final String assetPath;
  final double size;
  final String nameFallback;

  @override
  Widget build(BuildContext context) {
    final trimmed = assetPath.trim();
    final initial = nameFallback.trim().isNotEmpty
        ? nameFallback.trim()[0].toUpperCase()
        : '';

    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AppColors.surfaceThumb,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: ClipOval(
        child: trimmed.isEmpty
            ? (initial.isNotEmpty
                ? Text(
                    initial,
                    style: TextStyle(
                      fontSize: size * 0.4,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryDark,
                    ),
                  )
                : Icon(
                    Icons.person_outline_rounded,
                    size: size * 0.5,
                    color: AppColors.textSecondary,
                  ))
            : HighQualityImage(
                source: trimmed,
                width: size,
                height: size,
                fit: BoxFit.cover,
              ),
      ),
    );
  }
}

/// Shared reactive Provider profile avatar updated everywhere when changed via Camera/Gallery.
class ProviderBrandAvatar extends ConsumerWidget {
  const ProviderBrandAvatar({
    super.key,
    this.size = 64,
  });

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final avatarBytes = profile.avatarBytes;
    final avatarUrl = profile.avatarUrl.trim();
    final initial = profile.businessName.trim().isNotEmpty
        ? profile.businessName.trim()[0].toUpperCase()
        : 'R';

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surfaceThumb,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.border, width: 1),
      ),
      alignment: Alignment.center,
      child: ClipOval(
        child: avatarBytes != null
            ? Image.memory(
                avatarBytes,
                width: size,
                height: size,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.high,
                errorBuilder: (_, _, _) => HighQualityImage(
                  source: AppAssets.rentiqLogo,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                ),
              )
            : avatarUrl.isNotEmpty
                ? HighQualityImage(
                    source: avatarUrl,
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                  )
                : Text(
                    initial,
                    style: TextStyle(
                      fontSize: size * 0.4,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryDark,
                    ),
                  ),
      ),
    );
  }
}
