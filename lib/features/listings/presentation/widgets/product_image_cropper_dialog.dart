import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/currency_formatter.dart';

enum ProductCropPreset {
  square('1:1', 1.0),
  card('4:3', 4 / 3),
  portrait('4:5', 4 / 5);

  const ProductCropPreset(this.label, this.aspectRatio);
  final String label;
  final double aspectRatio;
}

/// Pure-Flutter, web-safe image cropper with white background canvas, zoom/pan,
/// aspect ratio presets, and a live in-card Rentiq product preview.
Future<Uint8List?> showProductImageCropperDialog(
  BuildContext context, {
  required Uint8List imageBytes,
  String previewTitle = 'Your Product Name',
  int previewDailyRate = 0,
  ProductCropPreset initialPreset = ProductCropPreset.square,
}) {
  return showDialog<Uint8List>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProductImageCropperDialog(
      imageBytes: imageBytes,
      previewTitle: previewTitle,
      previewDailyRate: previewDailyRate,
      initialPreset: initialPreset,
    ),
  );
}

class _ProductImageCropperDialog extends StatefulWidget {
  const _ProductImageCropperDialog({
    required this.imageBytes,
    required this.previewTitle,
    required this.previewDailyRate,
    required this.initialPreset,
  });

  final Uint8List imageBytes;
  final String previewTitle;
  final int previewDailyRate;
  final ProductCropPreset initialPreset;

  @override
  State<_ProductImageCropperDialog> createState() =>
      _ProductImageCropperDialogState();
}

class _ProductImageCropperDialogState
    extends State<_ProductImageCropperDialog> {
  final GlobalKey _cropKey = GlobalKey();
  final TransformationController _transformCtrl = TransformationController();
  late ProductCropPreset _preset;
  bool _fitContain = true;
  bool _isExporting = false;
  double _zoom = 1.0;

  @override
  void initState() {
    super.initState();
    _preset = widget.initialPreset;
    _transformCtrl.addListener(_syncZoomFromMatrix);
  }

  void _syncZoomFromMatrix() {
    final scale = _transformCtrl.value.getMaxScaleOnAxis().clamp(1.0, 4.0);
    if ((scale - _zoom).abs() > 0.02 && mounted) {
      setState(() => _zoom = scale);
    }
  }

  void _setZoom(double nextZoom) {
    final z = nextZoom.clamp(1.0, 3.5);
    final m = Matrix4.diagonal3Values(z, z, 1.0);
    setState(() {
      _zoom = z;
      _transformCtrl.value = m;
    });
  }

  void _resetCrop() {
    setState(() {
      _zoom = 1.0;
      _transformCtrl.value = Matrix4.identity();
    });
  }

  Future<void> _applyCrop() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary =
          _cropKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) Navigator.of(context).pop(null);
        return;
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final bytes = byteData?.buffer.asUint8List();
      if (mounted) Navigator.of(context).pop(bytes);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isExporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not crop image. Please try again.')),
      );
    }
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_syncZoomFromMatrix);
    _transformCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayTitle = widget.previewTitle.trim().isNotEmpty
        ? widget.previewTitle.trim()
        : 'Your Product Name';
    final priceText = widget.previewDailyRate > 0
        ? 'From ${CurrencyFormatter.format(widget.previewDailyRate)}/day'
        : 'From ₹499/day';

    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Crop & Preview Image',
                      style: AppTextStyles.screenTitle.copyWith(fontSize: 18),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _isExporting
                        ? null
                        : () => Navigator.of(context).pop(null),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                'Pinch or drag inside the white frame. Preview updates live inside a Rentiq card.',
                style: AppTextStyles.caption,
              ),
              const SizedBox(height: 12),
              // White-background interactive cropper viewport
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 270),
                  child: AspectRatio(
                    aspectRatio: _preset.aspectRatio,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: AppRadius.brXl,
                        border: Border.all(
                          color: AppColors.primaryBlue,
                          width: 2.5,
                        ),
                        boxShadow: AppShadows.cardSubtle,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          RepaintBoundary(
                            key: _cropKey,
                            child: ColoredBox(
                              color: AppColors.surface,
                              child: InteractiveViewer(
                                transformationController: _transformCtrl,
                                minScale: 1.0,
                                maxScale: 3.5,
                                boundaryMargin: const EdgeInsets.all(120),
                                child: SizedBox.expand(
                                  child: Image.memory(
                                    widget.imageBytes,
                                    fit: _fitContain
                                        ? BoxFit.contain
                                        : BoxFit.cover,
                                    filterQuality: FilterQuality.high,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // Subtle rule-of-thirds overlay (outside RepaintBoundary so never baked into export)
                          const IgnorePointer(
                            child: CustomPaint(painter: _CropGridPainter()),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Ratio + fit toggles
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final preset in ProductCropPreset.values)
                    ChoiceChip(
                      label: Text(preset.label),
                      selected: _preset == preset,
                      selectedColor: AppColors.primaryBlue.withValues(alpha: 0.14),
                      side: BorderSide(
                        color: _preset == preset
                            ? AppColors.primaryBlue
                            : AppColors.border,
                        width: _preset == preset ? 1.6 : 1,
                      ),
                      labelStyle: AppTextStyles.caption.copyWith(
                        color: _preset == preset
                            ? AppColors.primaryBlue
                            : AppColors.textPrimary,
                        fontWeight: _preset == preset
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                      onSelected: (_) {
                        setState(() => _preset = preset);
                        _resetCrop();
                      },
                    ),
                  FilterChip(
                    label: Text(_fitContain ? 'Fit (White BG)' : 'Fill Frame'),
                    selected: _fitContain,
                    selectedColor: AppColors.mintSoft,
                    side: BorderSide(
                      color: _fitContain
                          ? AppColors.emerald
                          : AppColors.border,
                    ),
                    labelStyle: AppTextStyles.caption.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (v) => setState(() => _fitContain = v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.zoom_out_rounded,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                  Expanded(
                    child: Slider(
                      value: _zoom.clamp(1.0, 3.5),
                      min: 1.0,
                      max: 3.5,
                      activeColor: AppColors.primaryBlue,
                      onChanged: _setZoom,
                    ),
                  ),
                  const Icon(
                    Icons.zoom_in_rounded,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                  TextButton(
                    onPressed: _resetCrop,
                    child: const Text('Reset'),
                  ),
                ],
              ),
              const Divider(height: 20, color: AppColors.borderLight),
              // Live miniature In-Card Preview
              Row(
                children: [
                  const Icon(
                    Icons.visibility_outlined,
                    size: 16,
                    color: AppColors.primaryBlue,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'In-Card Preview (White Background)',
                    style: AppTextStyles.fieldLabel.copyWith(fontSize: 12.5),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Center(
                child: ProviderLiveProductCardPreview(
                  imageBytes: widget.imageBytes,
                  title: displayTitle,
                  priceLabel: priceText,
                  fit: _fitContain ? BoxFit.contain : BoxFit.cover,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isExporting
                          ? null
                          : () => Navigator.of(context).pop(null),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        shape: const StadiumBorder(),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _isExporting ? null : _applyCrop,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        minimumSize: const Size.fromHeight(46),
                        shape: const StadiumBorder(),
                      ),
                      icon: _isExporting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.surface,
                              ),
                            )
                          : const Icon(Icons.check_rounded, size: 18),
                      label: Text(_isExporting ? 'Cropping...' : 'Apply Crop'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reusable live white Rentiq product card preview shown in Add Product
/// and inside the Image Cropper dialog.
class ProviderLiveProductCardPreview extends StatelessWidget {
  const ProviderLiveProductCardPreview({
    super.key,
    required this.imageBytes,
    required this.title,
    required this.priceLabel,
    this.fit = BoxFit.contain,
    this.onCropTap,
  });

  final Uint8List? imageBytes;
  final String title;
  final String priceLabel;
  final BoxFit fit;
  final VoidCallback? onCropTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 186,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.brXl,
        border: Border.all(color: AppColors.policyCardBorder, width: 1.6),
        boxShadow: AppShadows.cardSubtle,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              AspectRatio(
                aspectRatio: 1.0,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: imageBytes != null
                      ? Image.memory(
                          imageBytes!,
                          fit: fit,
                          filterQuality: FilterQuality.high,
                        )
                      : const Center(
                          child: Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 34,
                            color: AppColors.textMuted,
                          ),
                        ),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.borderLight),
                  ),
                  child: const Icon(
                    Icons.favorite_border_rounded,
                    size: 16,
                    color: AppColors.textInk,
                  ),
                ),
              ),
              if (onCropTap != null && imageBytes != null)
                Positioned(
                  left: 4,
                  bottom: 4,
                  child: Material(
                    color: AppColors.primaryBlue,
                    borderRadius: AppRadius.brPill,
                    child: InkWell(
                      borderRadius: AppRadius.brPill,
                      onTap: onCropTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.crop_rounded,
                              size: 12,
                              color: AppColors.surface,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Crop',
                              style: AppTextStyles.caption.copyWith(
                                color: AppColors.surface,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Starting rate',
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textMuted,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            priceLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.cardTitle.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyMedium.copyWith(
              fontSize: 12.5,
              height: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _CropGridPainter extends CustomPainter {
  const _CropGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.primaryBlue.withValues(alpha: 0.22)
      ..strokeWidth = 1.0;
    for (var i = 1; i <= 2; i++) {
      final dx = size.width * i / 3;
      final dy = size.height * i / 3;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), p);
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
