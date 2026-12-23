import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/rentiq_loader.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

enum LegalDocType { terms, privacy, rentalTerms }

/// Loads a legal document from Firestore `legal/{docId}` (`terms`, `privacy`, `rentalTerms`).
final legalDocumentStreamProvider =
    StreamProvider.family<Map<String, dynamic>?, LegalDocType>((ref, docType) {
  if (Firebase.apps.isEmpty) return Stream.value(null);
  final docId = switch (docType) {
    LegalDocType.terms => 'terms',
    LegalDocType.privacy => 'privacy',
    LegalDocType.rentalTerms => 'rentalTerms',
  };
  return FirebaseFirestore.instance
      .collection('legal')
      .doc(docId)
      .snapshots()
      .map((snap) => snap.data());
});

/// Dedicated screen displaying Terms & Conditions, Privacy Policy, and Rental Policies
/// with separate routes, formatted sections, Last Updated date, and draft notice.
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
    final legalAsync = ref.watch(legalDocumentStreamProvider(docType));
    final role = ref.watch(authProvider.select((s) => s.currentUser.role));

    final (title, appConfigText, fallbackSections) = switch (docType) {
      LegalDocType.terms => (
          'Terms & Conditions',
          runtimeCfg.legalTerms,
          const [
            (
              '1. Marketplace Eligibility',
              'Users must complete email verification and valid KYC before renting eligible items. Keep account details accurate and secure.',
            ),
            (
              '2. Bookings, Pricing & Deposits',
              'Rental totals are computed from duration using day, week, or month tiers. Refundable security deposits are held and returned after inspection.',
            ),
            (
              '3. Cancellations & Refunds',
              'Orders may be cancelled before delivery handover per platform policy. Applicable refunds are initiated through the original payment method.',
            ),
            (
              '4. Care, Returns & Damage',
              'Renters agree to return items with all original accessories in working condition on time. Verified damage deductions are capped at the deposit.',
            ),
          ],
        ),
      LegalDocType.privacy => (
          'Privacy Policy',
          runtimeCfg.privacyPolicy,
          const [
            (
              '1. Data We Collect',
              'Rentiq collects account contact details, delivery addresses, booking history, and masked KYC verification data required to fulfill rentals.',
            ),
            (
              '2. Protection & Masking',
              'Full Aadhaar numbers are never stored — only the last 4 digits are kept. Bank account numbers are encrypted server-side and shown masked.',
            ),
            (
              '3. Location Usage',
              'Location permission is requested only when you tap "Use current location" to detect your city. Only your city name is stored.',
            ),
            (
              '4. Your Controls & Deletion',
              'You can update notification preferences or permanently delete your account from Profile at any time.',
            ),
          ],
        ),
      LegalDocType.rentalTerms => (
          'Rental Terms & Policies',
          runtimeCfg.rentalTerms,
          const [
            (
              '1. Provider Handover Checklist',
              'Providers must verify renter OTP and record condition photos at handover and return.',
            ),
            (
              '2. Late Returns & Extensions',
              'Late fees apply only after the configured grace period. Extensions depend on item availability.',
            ),
            (
              '3. Dispute Resolution',
              'Condition disputes are reviewed by support using timestamped handover and return photos.',
            ),
          ],
        ),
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
                  title: title,
                  onBack: () => popOrGoRoleProfile(context, role),
                ),
                Expanded(
                  child: legalAsync.when(
                    loading: () => const RentiqLoader.fullScreen(
                      message: 'Loading document...',
                    ),
                    error: (_, _) => ErrorStateView(
                      message: 'Unable to load $title.',
                      onRetry: () =>
                          ref.invalidate(legalDocumentStreamProvider(docType)),
                    ),
                    data: (doc) {
                      final remoteSectionsRaw = doc?['sections'];
                      final remoteBody = doc?['content']?.toString().trim() ??
                          appConfigText.trim();
                      final lastUpdated =
                          doc?['lastUpdated']?.toString().trim() ??
                              'Pending review';
                      final isDraft = doc == null || (doc['isDraft'] == true);

                      final List<(String, String)> sections;
                      if (remoteSectionsRaw is List &&
                          remoteSectionsRaw.isNotEmpty) {
                        sections = remoteSectionsRaw
                            .whereType<Map>()
                            .map((m) => (
                                  m['heading']?.toString().trim() ?? 'Section',
                                  m['body']?.toString().trim() ?? '',
                                ))
                            .toList();
                      } else if (remoteBody.isNotEmpty) {
                        sections = [('Overview', remoteBody)];
                      } else {
                        sections = fallbackSections;
                      }

                      return ListView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          8,
                          AppSpacing.screenHorizontal,
                          24,
                        ),
                        children: [
                          if (isDraft)
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.accentOrangeTint,
                                borderRadius: AppRadius.brMd,
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.info_outline_rounded,
                                    size: 16,
                                    color: AppColors.accentOrange,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Draft — Needs legal review before final publication.',
                                      style: AppTypography.caption(
                                        color: AppColors.accentOrange,
                                      ).copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              'Last updated: $lastUpdated',
                              style: AppTypography.caption(
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                          for (final section in sections)
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border:
                                    Border.all(color: AppColors.borderLight),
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
                                    ).copyWith(fontSize: 13, height: 1.45),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    },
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
