import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_assets.dart';
import '../theme/app_colors.dart';
import 'rentiq_loader.dart';

/// Shared product image widget with immediate neutral placeholder for
/// missing/null/empty/invalid URLs, a 10-second load timeout, subtle inline
/// loader, `FilterQuality.high`, and crisp SVG error fallback.
class ProductImage extends StatefulWidget {
  const ProductImage({
    super.key,
    required this.source,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.backgroundColor = AppColors.surface,
    this.alignment = Alignment.center,
    this.timeout = const Duration(seconds: 10),
    this.fallbackAsset,
  });

  final String? source;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Color backgroundColor;
  final Alignment alignment;
  final Duration timeout;
  final String? fallbackAsset;

  @override
  State<ProductImage> createState() => _ProductImageState();
}

class _ProductImageState extends State<ProductImage> {
  Timer? _timeoutTimer;
  bool _timedOut = false;
  bool _loaded = false;

  bool get _isValidNetworkUrl {
    final trimmed = widget.source?.trim() ?? '';
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    _startTimeoutIfNeeded();
  }

  @override
  void didUpdateWidget(covariant ProductImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _timeoutTimer?.cancel();
      _timedOut = false;
      _loaded = false;
      _startTimeoutIfNeeded();
    }
  }

  void _startTimeoutIfNeeded() {
    _timeoutTimer?.cancel();
    if (!_isValidNetworkUrl) return;
    _timeoutTimer = Timer(widget.timeout, () {
      if (mounted && !_loaded) {
        setState(() => _timedOut = true);
      }
    });
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    super.dispose();
  }

  Widget _placeholder() {
    if (widget.fallbackAsset != null && widget.fallbackAsset!.isNotEmpty) {
      return ColoredBox(
        color: widget.backgroundColor,
        child: Image.asset(
          widget.fallbackAsset!,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          filterQuality: FilterQuality.high,
        ),
      );
    }
    return ColoredBox(
      color: widget.backgroundColor,
      child: Center(
        child: SvgPicture.asset(
          AppAssets.productPlaceholderSvg,
          width: widget.width,
          height: widget.height,
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  Widget _wrap(Widget child) {
    final sized = SizedBox(
      width: widget.width,
      height: widget.height,
      child: child,
    );
    if (widget.borderRadius == null) return sized;
    return ClipRRect(borderRadius: widget.borderRadius!, child: sized);
  }

  @override
  Widget build(BuildContext context) {
    final raw = widget.source?.trim() ?? '';
    if (raw.isEmpty) return _wrap(_placeholder());

    if (!raw.startsWith('http')) {
      if (raw.toLowerCase().endsWith('.svg')) {
        return _wrap(
          ColoredBox(
            color: widget.backgroundColor,
            child: SvgPicture.asset(
              raw,
              width: widget.width,
              height: widget.height,
              fit: widget.fit,
              alignment: widget.alignment,
            ),
          ),
        );
      }
      return _wrap(
        ColoredBox(
          color: widget.backgroundColor,
          child: Image.asset(
            raw,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            alignment: widget.alignment,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, _, _) => _placeholder(),
          ),
        ),
      );
    }

    if (!_isValidNetworkUrl || _timedOut) {
      return _wrap(_placeholder());
    }

    return _wrap(
      CachedNetworkImage(
        imageUrl: raw,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        alignment: widget.alignment,
        filterQuality: FilterQuality.high,
        fadeInDuration: const Duration(milliseconds: 180),
        imageBuilder: (ctx, provider) {
          if (!_loaded) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _timeoutTimer?.cancel();
              if (mounted) _loaded = true;
            });
          }
          return Image(
            image: provider,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            alignment: widget.alignment,
            filterQuality: FilterQuality.high,
          );
        },
        placeholder: (_, _) => ColoredBox(
          color: widget.backgroundColor,
          child: const Center(
            child: RentiqLoader.inline(size: 28, showLogo: false),
          ),
        ),
        errorWidget: (_, _, _) {
          _timeoutTimer?.cancel();
          return _placeholder();
        },
      ),
    );
  }
}
