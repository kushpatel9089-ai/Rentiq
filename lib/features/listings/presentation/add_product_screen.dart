import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/app_validators.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_input_field.dart';
import '../../../core/widgets/provider_switch.dart';
import '../../../core/widgets/rentiq_loader.dart';
import '../../../core/widgets/state_views.dart';
import '../../../routes/app_router.dart';
import '../../catalog/presentation/providers/catalog_provider.dart';
import '../providers/listings_provider.dart';
import 'widgets/product_image_cropper_dialog.dart';

/// 03 Add New Product: Multi-photo upload (up to 8), repository categories & validation.
class AddProductScreen extends ConsumerStatefulWidget {
  const AddProductScreen({
    super.key,
    this.initialPhotos = const [],
  });

  final List<Uint8List> initialPhotos;

  @override
  ConsumerState<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends ConsumerState<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();

  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _customCategoryCtrl = TextEditingController();
  final TextEditingController _rateCtrl = TextEditingController();
  final TextEditingController _depositCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();

  final FocusNode _titleFocus = FocusNode();
  final FocusNode _customCategoryFocus = FocusNode();
  final FocusNode _rateFocus = FocusNode();
  final FocusNode _depositFocus = FocusNode();
  final FocusNode _descFocus = FocusNode();

  late final List<Uint8List> _photos;
  String? _selectedCategoryId;
  bool _instantBooking = true;
  bool _isUploading = false;
  double _uploadProgress = 0;
  String? _photoError;

  @override
  void initState() {
    super.initState();
    _photos = List<Uint8List>.from(widget.initialPhotos);
    _titleCtrl.addListener(_onPreviewFieldChanged);
    _rateCtrl.addListener(_onPreviewFieldChanged);
  }

  void _onPreviewFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _titleCtrl.removeListener(_onPreviewFieldChanged);
    _rateCtrl.removeListener(_onPreviewFieldChanged);
    _titleCtrl.dispose();
    _customCategoryCtrl.dispose();
    _rateCtrl.dispose();
    _depositCtrl.dispose();
    _descCtrl.dispose();
    _titleFocus.dispose();
    _customCategoryFocus.dispose();
    _rateFocus.dispose();
    _depositFocus.dispose();
    _descFocus.dispose();
    super.dispose();
  }

  Future<void> _showPhotoSourceSheet() async {
    if (_isUploading) return;
    if (_photos.length >= AppConstants.maxProductPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Maximum ${AppConstants.maxProductPhotos} product photos allowed.',
          ),
        ),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderSubtle,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('Upload Product Photos', style: AppTextStyles.screenTitle),
                const SizedBox(height: 4),
                Text(
                  'Add up to ${AppConstants.maxProductPhotos} photos. First image is the cover photo.',
                  style: AppTextStyles.subtitle,
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.photo_library_outlined,
                    color: AppColors.primaryDark,
                  ),
                  title: Text(
                    'Choose Multiple from Gallery',
                    style: AppTextStyles.cardTitle,
                  ),
                  subtitle: Text(
                    'Select up to ${AppConstants.maxProductPhotos - _photos.length} more photo(s)',
                    style: AppTextStyles.subtitle,
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _pickFromGallery();
                  },
                ),
                const Divider(height: 1, color: AppColors.border),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.camera_alt_outlined,
                    color: AppColors.primaryDark,
                  ),
                  title: Text(
                    'Take Photo with Camera',
                    style: AppTextStyles.cardTitle,
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _pickFromCamera();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickFromGallery() async {
    try {
      final picked = await _picker.pickMultiImage(
        imageQuality: 90,
        maxWidth: 1600,
      );
      if (picked.isEmpty) return;

      final remaining = AppConstants.maxProductPhotos - _photos.length;
      final selected = picked.take(remaining).toList();
      final bytesList = <Uint8List>[];
      for (final file in selected) {
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) bytesList.add(bytes);
      }

      if (!mounted) return;
      final startIdx = _photos.length;
      setState(() {
        _photos.addAll(bytesList);
        if (_photos.isNotEmpty) _photoError = null;
      });
      // When selecting a single photo, open the cropper + in-card preview right away.
      if (bytesList.length == 1) {
        await _cropPhoto(startIdx);
      }
      if (!mounted) return;
      if (picked.length > remaining) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Only ${AppConstants.maxProductPhotos} photos can be attached.',
            ),
          ),
        );
      }
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Gallery permission is required to select product photos.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load photos from gallery.')),
      );
    }
  }

  Future<void> _pickFromCamera() async {
    try {
      final photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
        maxWidth: 1600,
      );
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      if (bytes.isEmpty || !mounted) return;
      final startIdx = _photos.length;
      setState(() {
        _photos.add(bytes);
        _photoError = null;
      });
      await _cropPhoto(startIdx);
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Camera permission denied. Enable it in settings.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open camera right now.')),
      );
    }
  }

  Future<void> _cropPhoto(int index) async {
    if (_isUploading || index < 0 || index >= _photos.length) return;
    final cropped = await showProductImageCropperDialog(
      context,
      imageBytes: _photos[index],
      previewTitle: _titleCtrl.text.trim(),
      previewDailyRate: int.tryParse(_rateCtrl.text.trim()) ?? 0,
    );
    if (cropped != null && cropped.isNotEmpty && mounted) {
      setState(() {
        _photos[index] = cropped;
      });
    }
  }

  void _removePhoto(int index) {
    setState(() {
      _photos.removeAt(index);
      if (_photos.isEmpty) {
        _photoError = 'Please upload at least 1 product photo.';
      }
    });
  }

  void _movePhoto(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _photos.length) return;
    setState(() {
      final item = _photos.removeAt(index);
      _photos.insert(target, item);
    });
  }

  Future<void> _publishListing(
    List<({String id, String name})> categories,
  ) async {
    if (_isUploading) return;
    final formValid = _formKey.currentState?.validate() ?? false;
    if (_photos.isEmpty) {
      setState(() {
        _photoError = 'Please upload at least 1 product photo.';
      });
    }
    if (!formValid || _photos.isEmpty) {
      return;
    }

    final isOther = _selectedCategoryId == 'other';
    final catMatch = isOther
        ? (id: 'other', name: 'Other')
        : (categories.where((c) => c.id == _selectedCategoryId).firstOrNull ??
            categories.firstOrNull);
    if (catMatch == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a category.')),
      );
      return;
    }
    final customCategory =
        isOther ? _customCategoryCtrl.text.trim() : null;

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.05;
    });

    final title = _titleCtrl.text.trim();
    final dailyRate = int.tryParse(_rateCtrl.text.trim()) ?? 0;
    final depositAmount = int.tryParse(_depositCtrl.text.trim()) ?? 0;

    try {
      await ref.read(listingsProvider.notifier).addListing(
            title: title,
            categoryId: catMatch.id,
            categoryName: catMatch.name,
            customCategory: customCategory,
            dailyRate: dailyRate,
            depositAmount: depositAmount,
            description: _descCtrl.text.trim(),
            instantBooking: _instantBooking,
            photoBytesList: _photos,
            onUploadProgress: (p) {
              if (mounted) {
                setState(() => _uploadProgress = p);
              }
            },
          );
      if (!mounted) return;
      setState(() => _isUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Submitted "$title" for review & publishing!',
          ),
        ),
      );
      popOrGo(context, AppRoutes.providerListings);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploading = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Failed to publish listing: $e'),
            action: SnackBarAction(
              label: 'Retry',
              onPressed: () => _publishListing(categories),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(providerCategoryOptionsProvider);
    final categoryItems = (categoriesAsync.value ?? const [])
        .map((c) => (id: c.id, name: c.name))
        .toList();
    final selectedId = (_selectedCategoryId == 'other' ||
            categoryItems.any((c) => c.id == _selectedCategoryId))
        ? _selectedCategoryId
        : categoryItems.firstOrNull?.id;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Add New Product',
              onBack: () => popOrGo(context, AppRoutes.providerListings),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 20),
                child: Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _UploadPhotosBanner(
                        photos: _photos,
                        hasError: _photoError != null,
                        onUploadTap: _showPhotoSourceSheet,
                      ),
                      if (_photoError != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _photoError!,
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.danger,
                          ),
                        ),
                      ],
                      if (_photos.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 112,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _photos.length +
                                (_photos.length < AppConstants.maxProductPhotos
                                    ? 1
                                    : 0),
                            separatorBuilder: (_, _) => const SizedBox(width: 10),
                            itemBuilder: (context, index) {
                              if (index == _photos.length) {
                                return _AddMoreTile(
                                  onTap: _showPhotoSourceSheet,
                                );
                              }
                              return _PhotoThumbnailItem(
                                bytes: _photos[index],
                                index: index,
                                totalCount: _photos.length,
                                isCover: index == 0,
                                onCrop: () => _cropPhoto(index),
                                onRemove: () => _removePhoto(index),
                                onMoveLeft: index > 0
                                    ? () => _movePhoto(index, -1)
                                    : null,
                                onMoveRight: index < _photos.length - 1
                                    ? () => _movePhoto(index, 1)
                                    : null,
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusLg),
                            border: Border.all(
                              color: AppColors.policyCardBorder,
                              width: 1.4,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.visibility_outlined,
                                    size: 16,
                                    color: AppColors.primaryBlue,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Live In-Card Preview',
                                      style: AppTextStyles.fieldLabel,
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () => _cropPhoto(0),
                                    icon: const Icon(
                                      Icons.crop_rounded,
                                      size: 15,
                                    ),
                                    label: const Text('Crop Cover'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Center(
                                child: ProviderLiveProductCardPreview(
                                  imageBytes: _photos.first,
                                  title: _titleCtrl.text.trim().isNotEmpty
                                      ? _titleCtrl.text.trim()
                                      : 'Your Product Title',
                                  priceLabel:
                                      (int.tryParse(_rateCtrl.text.trim()) ??
                                                  0) >
                                              0
                                          ? 'From ${CurrencyFormatter.format(int.parse(_rateCtrl.text.trim()))}/day'
                                          : 'From ₹0/day',
                                  onCropTap: () => _cropPhoto(0),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_isUploading) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: _uploadProgress,
                            minHeight: 6,
                            backgroundColor: AppColors.mintSoft,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.emerald,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Uploading ${_photos.length} photo(s)... ${(_uploadProgress * 100).round()}%',
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.mintDeep,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      ProviderLabeledField(
                        label: 'Product Title',
                        controller: _titleCtrl,
                        focusNode: _titleFocus,
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _rateFocus.requestFocus(),
                        hint: 'e.g. MacBook Pro M3',
                        validator: (v) =>
                            AppValidators.requiredField(v, 'Product title'),
                      ),
                      const SizedBox(height: 14),
                      Text('Category', style: AppTextStyles.fieldLabel),
                      const SizedBox(height: 6),
                      if (categoriesAsync.isLoading && categoryItems.isEmpty)
                        const SkeletonBox(height: 48)
                      else if (categoriesAsync.hasError && categoryItems.isEmpty)
                        OutlinedButton.icon(
                          onPressed: () =>
                              ref.invalidate(providerCategoryOptionsProvider),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Retry loading categories'),
                        )
                      else
                        DropdownButtonFormField<String>(
                          initialValue: selectedId,
                          isExpanded: true,
                          dropdownColor: AppColors.surface,
                          icon: const Icon(
                            Icons.keyboard_arrow_down,
                            color: AppColors.textSecondary,
                          ),
                          style: AppTextStyles.bodyMedium,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: AppColors.surfaceMuted,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusMd),
                              borderSide:
                                  const BorderSide(color: AppColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusMd),
                              borderSide:
                                  const BorderSide(color: AppColors.border),
                            ),
                          ),
                          items: [
                            ...categoryItems.map(
                              (cat) => DropdownMenuItem<String>(
                                value: cat.id,
                                child: Text(cat.name),
                              ),
                            ),
                            const DropdownMenuItem<String>(
                              value: 'other',
                              child: Text('Other'),
                            ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _selectedCategoryId = value);
                            }
                          },
                          validator: (v) => v == null || v.isEmpty
                              ? 'Please select a category.'
                              : null,
                        ),
                      if (selectedId == 'other') ...[
                        const SizedBox(height: 14),
                        ProviderLabeledField(
                          label: 'Custom Category Name',
                          controller: _customCategoryCtrl,
                          focusNode: _customCategoryFocus,
                          textInputAction: TextInputAction.next,
                          onFieldSubmitted: (_) => _rateFocus.requestFocus(),
                          hint: 'e.g. Musical Instruments',
                          validator: (v) {
                            if (_selectedCategoryId != 'other') return null;
                            return AppValidators.minLengthField(
                              v,
                              min: 2,
                              emptyMessage: 'Enter custom category name',
                              shortMessage: 'Minimum 2 characters',
                            );
                          },
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: ProviderLabeledField(
                              label: 'Daily Rate',
                              controller: _rateCtrl,
                              focusNode: _rateFocus,
                              prefixText: '₹',
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) =>
                                  _depositFocus.requestFocus(),
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              validator: (v) {
                                final parsed = int.tryParse(v?.trim() ?? '');
                                if (parsed == null || parsed <= 0) {
                                  return 'Enter valid rate';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ProviderLabeledField(
                              label: 'Deposit',
                              controller: _depositCtrl,
                              focusNode: _depositFocus,
                              prefixText: '₹',
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) =>
                                  _descFocus.requestFocus(),
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              validator: (v) {
                                final parsed = int.tryParse(v?.trim() ?? '');
                                if (parsed == null || parsed < 0) {
                                  return 'Enter valid deposit';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ProviderLabeledField(
                        label: 'Description',
                        controller: _descCtrl,
                        focusNode: _descFocus,
                        maxLines: 3,
                        textInputAction: TextInputAction.done,
                        hint: 'Condition, included accessories, pickup notes...',
                        validator: (v) =>
                            AppValidators.requiredField(v, 'Description'),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Instant Booking',
                              style: AppTextStyles.cardTitle,
                            ),
                          ),
                          ProviderSwitch(
                            value: _instantBooking,
                            onChanged: (v) =>
                                setState(() => _instantBooking = v),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: AppSpacing.screenPadding.copyWith(top: 8, bottom: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isUploading) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const RentiqLoader.immediate(
                          size: 28,
                          showLogo: false,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Uploading photos… ${(_uploadProgress * 100).round()}%',
                          style: AppTextStyles.subtitle,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: _uploadProgress.clamp(0.05, 1.0),
                        minHeight: 5,
                        backgroundColor: AppColors.borderLight,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.primaryBlue,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  ProviderPrimaryButton(
                    label: _isUploading ? 'Publishing...' : 'Publish Listing',
                    showArrow: !_isUploading,
                    onPressed: _isUploading
                        ? null
                        : () => _publishListing(categoryItems),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UploadPhotosBanner extends StatelessWidget {
  const _UploadPhotosBanner({
    required this.photos,
    required this.hasError,
    required this.onUploadTap,
  });

  final List<Uint8List> photos;
  final bool hasError;
  final VoidCallback onUploadTap;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final cachePx = (62 * dpr).round();
    return Semantics(
      button: true,
      label: 'Upload Product Photos',
      child: InkWell(
        onTap: onUploadTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: CustomPaint(
          painter: _DashedRRectPainter(
            color: hasError ? AppColors.danger : AppColors.mintBannerBorder,
            radius: AppSpacing.radiusLg,
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: hasError ? AppColors.dangerSoft : AppColors.mintSoft,
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.photo_camera_outlined,
                        size: 24,
                        color: AppColors.textPrimary,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Upload Product Photos',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.subtitle.copyWith(
                          color: AppColors.textPrimary,
                          fontVariations: const [FontVariation('wght', 600)],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${photos.length}/${AppConstants.maxProductPhotos} added • Tap to pick',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.caption,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _PreviewSlot(
                  bytes: photos.isNotEmpty ? photos[0] : null,
                  cachePx: cachePx,
                ),
                const SizedBox(width: 8),
                _PreviewSlot(
                  bytes: photos.length > 1 ? photos[1] : null,
                  cachePx: cachePx,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewSlot extends StatelessWidget {
  const _PreviewSlot({
    required this.bytes,
    required this.cachePx,
  });

  final Uint8List? bytes;
  final int cachePx;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 62,
      height: 62,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd - 1),
        child: bytes != null
            ? Image.memory(
                bytes!,
                width: 62,
                height: 62,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.high,
                cacheWidth: cachePx,
                cacheHeight: cachePx,
                errorBuilder: (_, _, _) => const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 20,
                    color: AppColors.textMuted,
                  ),
                ),
              )
            : const Center(
                child: Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 22,
                  color: AppColors.textMuted,
                ),
              ),
      ),
    );
  }
}

class _PhotoThumbnailItem extends StatelessWidget {
  const _PhotoThumbnailItem({
    required this.bytes,
    required this.index,
    required this.totalCount,
    required this.isCover,
    required this.onCrop,
    required this.onRemove,
    this.onMoveLeft,
    this.onMoveRight,
  });

  final Uint8List bytes;
  final int index;
  final int totalCount;
  final bool isCover;
  final VoidCallback onCrop;
  final VoidCallback onRemove;
  final VoidCallback? onMoveLeft;
  final VoidCallback? onMoveRight;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final cachePx = (96 * dpr).round();

    return SizedBox(
      width: 96,
      height: 112,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border.all(
                    color: isCover ? AppColors.primaryDark : AppColors.border,
                    width: isCover ? 1.8 : 1.2,
                  ),
                ),
                child: Image.memory(
                  bytes,
                  width: 96,
                  height: 112,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  cacheWidth: cachePx,
                  cacheHeight: cachePx,
                  errorBuilder: (_, _, _) => const Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      size: 24,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (isCover)
            Positioned(
              left: 6,
              top: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryDark,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                ),
                child: Text(
                  'Cover',
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 9.5,
                    color: AppColors.textOnDark,
                    fontVariations: const [FontVariation('wght', 600)],
                  ),
                ),
              ),
            ),
          Positioned(
            right: 4,
            top: 4,
            child: Semantics(
              button: true,
              label: 'Remove photo ${index + 1}',
              child: InkWell(
                onTap: onRemove,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryDark,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: AppColors.textOnDark,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 4,
            bottom: totalCount > 1 ? 30 : 4,
            child: Semantics(
              button: true,
              label: 'Crop photo ${index + 1}',
              child: InkWell(
                onTap: onCrop,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryBlue,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.crop_rounded,
                    size: 13,
                    color: AppColors.textOnDark,
                  ),
                ),
              ),
            ),
          ),
          if (totalCount > 1)
            Positioned(
              left: 4,
              right: 4,
              bottom: 4,
              child: Container(
                height: 24,
                decoration: BoxDecoration(
                  color: AppColors.primaryDark.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    GestureDetector(
                      onTap: onMoveLeft,
                      child: Icon(
                        Icons.chevron_left_rounded,
                        size: 18,
                        color: onMoveLeft != null
                            ? AppColors.textOnDark
                            : AppColors.textMutedOnDark,
                      ),
                    ),
                    GestureDetector(
                      onTap: onMoveRight,
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: onMoveRight != null
                            ? AppColors.textOnDark
                            : AppColors.textMutedOnDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddMoreTile extends StatelessWidget {
  const _AddMoreTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: Container(
        width: 84,
        height: 112,
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.add_photo_alternate_outlined,
              size: 24,
              color: AppColors.textPrimary,
            ),
            const SizedBox(height: 4),
            Text(
              'Add Photo',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );

    for (final metric in path.computeMetrics()) {
      double distance = 0;
      const double dash = 5;
      const double gap = 4;
      while (distance < metric.length) {
        final next = (distance + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
