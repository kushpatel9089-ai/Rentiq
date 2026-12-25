import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../routes.dart';
import '../../domain/account_models.dart';
import '../providers/account_provider.dart';

/// KYC Verification screen with ONLY: (1) Aadhaar Card + front photo, (2) Selfie photo.
class KycVerificationScreen extends ConsumerStatefulWidget {
  const KycVerificationScreen({super.key});

  @override
  ConsumerState<KycVerificationScreen> createState() =>
      _KycVerificationScreenState();
}

class _KycVerificationScreenState extends ConsumerState<KycVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _aadhaarCtrl = TextEditingController();
  final _aadhaarFocus = FocusNode();
  final ImagePicker _picker = ImagePicker();
  String _rawAadhaarDigits = '';
  bool _isMasked = false;

  @override
  void initState() {
    super.initState();
    final existing = ref.read(kycProvider);
    if (existing.aadhaarLast4.isNotEmpty) {
      _rawAadhaarDigits = existing.aadhaarLast4;
      _isMasked = true;
      _aadhaarCtrl.text = existing.maskedAadhaar;
    }
    _aadhaarFocus.addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (_aadhaarFocus.hasFocus && _isMasked) {
      setState(() {
        _isMasked = false;
        _aadhaarCtrl.text =
            _rawAadhaarDigits.length == 12 ? _rawAadhaarDigits : '';
        _aadhaarCtrl.selection = TextSelection.collapsed(
          offset: _aadhaarCtrl.text.length,
        );
      });
    } else if (!_aadhaarFocus.hasFocus && _rawAadhaarDigits.length == 12) {
      _applyMask();
    }
  }

  void _applyMask() {
    final digits = _rawAadhaarDigits.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 12) return;
    final masked = 'XXXX XXXX ${digits.substring(8)}';
    setState(() {
      _isMasked = true;
      _aadhaarCtrl.text = masked;
    });
  }

  @override
  void dispose() {
    _aadhaarFocus.removeListener(_handleFocusChange);
    _aadhaarFocus.dispose();
    _aadhaarCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAadhaarFront(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1200,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      ref.read(kycProvider.notifier).setAadhaarFront(bytes);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Camera/Gallery permission denied. Please enable access in settings.',
          ),
        ),
      );
    }
  }

  Future<void> _showAadhaarSourceSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Capture Aadhaar Front (Camera)'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickAadhaarFront(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from Gallery'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickAadhaarFront(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickSelfieWithSource(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.front,
        imageQuality: 85,
        maxWidth: 1000,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      ref.read(kycProvider.notifier).setSelfie(bytes);
    } catch (_) {
      if (!mounted) return;
      final deniedMsg = source == ImageSource.camera
          ? 'Camera permission denied or unavailable. Please enable camera access in settings or choose from gallery.'
          : 'Gallery permission denied or unavailable. Please enable photo access in settings.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(deniedMsg)),
      );
    }
  }

  Future<void> _captureSelfie() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take photo (camera)'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickSelfieWithSource(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickSelfieWithSource(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submitKyc() async {
    final kyc = ref.read(kycProvider);
    final isLocked = kyc.status == KycVerificationStatus.verified ||
        kyc.status == KycVerificationStatus.pending;
    if (kyc.isSubmitting || isLocked) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (kyc.aadhaarFrontBytes == null || kyc.aadhaarFrontBytes!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aadhaar card front photo is mandatory.'),
        ),
      );
      return;
    }
    if (kyc.selfieBytes == null || kyc.selfieBytes!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selfie photo is mandatory.')),
      );
      return;
    }
    if (kyc.aadhaarFrontBytes!.length > 5 * 1024 * 1024 ||
        kyc.selfieBytes!.length > 5 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Each image must be smaller than 5 MB.')),
      );
      return;
    }
    _applyMask();
    try {
      await ref
          .read(kycProvider.notifier)
          .submitKyc(rawAadhaarDigits: _rawAadhaarDigits);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('KYC uploaded & submitted for review')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final kyc = ref.watch(kycProvider);
    final isLockedVerified = kyc.status == KycVerificationStatus.verified;
    final isLockedPending = kyc.status == KycVerificationStatus.pending;
    final isLocked = isLockedVerified || isLockedPending;
    final StatusBadgeTone statusTone = switch (kyc.status) {
      KycVerificationStatus.verified => StatusBadgeTone.mint,
      KycVerificationStatus.pending => StatusBadgeTone.lavender,
      KycVerificationStatus.rejected => StatusBadgeTone.neutral,
      KycVerificationStatus.notSubmitted => StatusBadgeTone.neutral,
    };

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: Column(
              children: [
                AppHeaderBar(
                  title: 'KYC Verification',
                  onBack: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.profile);
                    }
                  },
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      8,
                      AppSpacing.screenHorizontal,
                      20,
                    ),
                    child: Form(
                      key: _formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.borderLight),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Verification Status',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.cardTitle()
                                        .copyWith(fontSize: 14),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusBadge(
                                  label: kyc.statusLabel,
                                  tone: statusTone,
                                  showCheckIcon: kyc.status ==
                                      KycVerificationStatus.verified,
                                ),
                              ],
                            ),
                          ),
                          if (isLockedVerified) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.walletBadgeFill,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppColors.walletBadgeAccent
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.lock_rounded,
                                    color: AppColors.walletBadgeAccent,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Verified & Locked — Your identity documents cannot be edited for security.',
                                      style: AppTypography.bodySmall(
                                        color: AppColors.walletBadgeAccent,
                                      ).copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (isLockedPending) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.primaryBlue
                                    .withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppColors.primaryBlue
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.hourglass_top_rounded,
                                    color: AppColors.primaryBlue,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'KYC Submitted — Verification is under review. Duplicate submissions are disabled.',
                                      style: AppTypography.bodySmall(
                                        color: AppColors.primaryBlue,
                                      ).copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          const SizedBox(height: 6),
                          // ITEM 1: Aadhaar Card
                          Text(
                            '1. Aadhaar Card',
                            style: AppTypography.sectionTitle(),
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _aadhaarCtrl,
                            focusNode: _aadhaarFocus,
                            enabled: !isLocked,
                            readOnly: isLocked,
                            keyboardType: TextInputType.number,
                            inputFormatters: _isMasked
                                ? null
                                : [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(12),
                                  ],
                            style: AppTypography.body(
                              color: AppColors.textPrimary,
                            ),
                            onChanged: (val) {
                              final digits =
                                  val.replaceAll(RegExp(r'\D'), '');
                              _rawAadhaarDigits = digits;
                              ref
                                  .read(kycProvider.notifier)
                                  .setAadhaarLast4Preview(digits);
                              if (digits.length == 12) {
                                _aadhaarFocus.unfocus();
                                _applyMask();
                              }
                            },
                            validator: (_) {
                              if (_rawAadhaarDigits.length != 12) {
                                return 'Enter valid 12-digit Aadhaar number';
                              }
                              return null;
                            },
                            decoration: InputDecoration(
                              hintText: '12-digit Aadhaar Number',
                              hintStyle: AppTypography.body(
                                color: AppColors.textMuted,
                              ),
                              filled: true,
                              fillColor: AppColors.surfaceSubtle,
                              prefixIcon: const Icon(
                                Icons.credit_card_outlined,
                                size: 19,
                                color: AppColors.textSecondary,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusMd,
                                ),
                                borderSide: const BorderSide(
                                  color: AppColors.border,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusMd,
                                ),
                                borderSide: const BorderSide(
                                  color: AppColors.border,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusMd,
                                ),
                                borderSide: const BorderSide(
                                  color: AppColors.primaryDark,
                                  width: 1.3,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _PhotoUploadTile(
                            title: 'Aadhaar Front Photo',
                            subtitle: isLockedVerified
                                ? 'Verified & locked'
                                : isLockedPending
                                    ? 'Submitted & locked during review'
                                    : 'Required • Tap to upload via Camera or Gallery',
                            bytes: kyc.aadhaarFrontBytes,
                            onTap: isLocked
                                ? () {}
                                : _showAadhaarSourceSheet,
                            onRemove: (!isLocked &&
                                    kyc.aadhaarFrontBytes != null)
                                ? () => ref
                                    .read(kycProvider.notifier)
                                    .clearAadhaarFront()
                                : null,
                          ),
                          const SizedBox(height: 22),
                          // ITEM 2: Selfie Photo
                          Text(
                            '2. Selfie Photo',
                            style: AppTypography.sectionTitle(),
                          ),
                          const SizedBox(height: 10),
                          _PhotoUploadTile(
                            title: 'Capture Selfie',
                            subtitle: isLockedVerified
                                ? 'Verified & locked'
                                : isLockedPending
                                    ? 'Submitted & locked during review'
                                    : 'Required • Take photo or choose from gallery',
                            bytes: kyc.selfieBytes,
                            icon: Icons.face_retouching_natural_outlined,
                            onTap: isLocked ? () {} : _captureSelfie,
                            onRemove:
                                (!isLocked && kyc.selfieBytes != null)
                                    ? () => ref
                                        .read(kycProvider.notifier)
                                        .clearSelfie()
                                    : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    8,
                    AppSpacing.screenHorizontal,
                    16,
                  ),
                  child: isLockedVerified
                      ? OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            shape: const StadiumBorder(),
                            side: const BorderSide(
                              color: AppColors.primaryBlue,
                            ),
                            foregroundColor: AppColors.primaryBlue,
                          ),
                          onPressed: () async {
                            try {
                              await ref.read(apiClientProvider).post(
                                '/kyc/request-change',
                                body: {
                                  'reason':
                                      'Requesting re-verification to update KYC details',
                                },
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Support ticket created for KYC re-verification.',
                                  ),
                                ),
                              );
                            } catch (_) {
                              if (!context.mounted) return;
                              context.push(AppRoutes.support);
                            }
                          },
                          icon: const Icon(Icons.support_agent_rounded),
                          label: const Text(
                            'Need to change details? Contact support',
                          ),
                        )
                      : PrimaryPillButton(
                          label: isLockedPending
                              ? 'Submitted • Under Review'
                              : kyc.isSubmitting
                                  ? 'Uploading...'
                                  : 'Submit',
                          isLoading: kyc.isSubmitting,
                          onPressed:
                              (kyc.isSubmitting || isLockedPending) ? null : _submitKyc,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoUploadTile extends StatelessWidget {
  const _PhotoUploadTile({
    required this.title,
    required this.subtitle,
    required this.bytes,
    required this.onTap,
    this.onRemove,
    this.icon = Icons.add_a_photo_outlined,
  });

  final String title;
  final String subtitle;
  final Uint8List? bytes;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borderLight),
        ),
        child: Row(
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: AppColors.mintSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              clipBehavior: Clip.antiAlias,
              child: bytes != null
                  ? Image.memory(
                      bytes!,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.high,
                    )
                  : Icon(icon, size: 26, color: AppColors.deepMint),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.cardTitle().copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    bytes != null ? 'Uploaded • Tap to retake' : subtitle,
                    style: AppTypography.caption(
                      color: bytes != null
                          ? AppColors.deepMint
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (onRemove != null)
              IconButton(
                tooltip: 'Remove photo',
                onPressed: onRemove,
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
              )
            else
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
          ],
        ),
      ),
    );
  }
}
