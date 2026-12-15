import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

enum LegalDocType { terms, privacy, rentalTerms }

/// Shared screen displaying Terms & Conditions, Privacy Policy, and Rental Policies from app_config.
class LegalDocumentScreen extends ConsumerWidget {
  const LegalDocumentScreen({
    super.key,
    required this.docType,
  });

  final LegalDocType docType;

  /// Resolves a route parameter string into a typed [LegalDocType].
  static LegalDocType parseDocType(String? raw) => switch (raw) {
        'privacy' => LegalDocType.privacy,
        'rentalTerms' => LegalDocType.rentalTerms,
        _ => LegalDocType.terms,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final runtimeCfg =
        ref.watch(runtimeAppConfigProvider).value ?? const RuntimeAppConfig();
    final role = ref.watch(authProvider.select((s) => s.currentUser.role));

    final (title, remoteText, fallbackSections) = switch (docType) {
      LegalDocType.terms => (
          'Terms & Conditions',
          runtimeCfg.legalTerms,
          const [
            (
              '1. Marketplace Eligibility',
              'Users must complete email OTP verification and submit valid Aadhaar/selfie KYC documents before renting high-value hardware.',
            ),
            (
              '2. Security Deposits',
              'Refundable deposits are held safely in escrow and refunded within 24–48 hours following verified return inspection.',
            ),
            (
              '3. Care & Usage',
              'Renters agree to return all accessories, chargers, lenses, and packaging in working order on the scheduled return date.',
            ),
          ],
        ),
      LegalDocType.privacy => (
          'Privacy Policy',
          runtimeCfg.privacyPolicy,
          const [
            (
              '1. Data We Collect',
              'Rentiq collects contact info, delivery addresses, and masked KYC verification records strictly to fulfill insured rentals.',
            ),
            (
              '2. Masking & Storage',
              'Only the last 4 digits of Aadhaar are retained in Firestore and KYC documents reside in owner/admin-only private storage.',
            ),
            (
              '3. Communications',
              'Notification preferences can be updated anytime from Profile > Notification Settings.',
            ),
          ],
        ),
      LegalDocType.rentalTerms => (
          'Rental Terms & Policies',
          runtimeCfg.rentalTerms,
          const [
            (
              '1. Provider Handover Checklist',
              'Providers must verify renter OTP / QR code and complete the device condition checklist prior to handover.',
            ),
            (
              '2. Deposit & Late Returns',
              'Standard security deposit is refunded in full for undamaged returns. Late return fees apply only after a 2-hour grace window.',
            ),
            (
              '3. Damage Deductions',
              'Any repair deduction must include clear return inspection photos and cannot exceed the held security deposit.',
            ),
          ],
        ),
    };

    final displaySections = remoteText.trim().isNotEmpty
        ? [('Policy Overview', remoteText.trim())]
        : fallbackSections;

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
                  title: title,
                  onBack: () => popOrGoRoleProfile(context, role),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      8,
                      AppSpacing.screenHorizontal,
                      24,
                    ),
                    children: [
                      for (final section in displaySections) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                section.$1,
                                style: AppTypography.cardTitle()
                                    .copyWith(fontSize: 14),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                section.$2,
                                style: AppTypography.bodySmall(
                                  color: AppColors.textSecondary,
                                ).copyWith(fontSize: 13, height: 1.4),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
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
