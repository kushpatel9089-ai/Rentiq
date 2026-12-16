import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../routes.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/account_provider.dart';

/// Screen 19: Help & Support with Chat screen navigation and url_launcher phone dialer.
class HelpSupportScreen extends ConsumerStatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  ConsumerState<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends ConsumerState<HelpSupportScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _expandedFaqId = 'faq_deposit';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _dialSupport() async {
    final phone =
        ref.read(runtimeAppConfigProvider).value?.helplinePhone.trim() ?? '';
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Helpline number is not configured yet. Please submit a support ticket.',
          ),
        ),
      );
      return;
    }
    final telUri = Uri(scheme: 'tel', path: phone);
    try {
      final launched = await launchUrl(telUri);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Unable to open phone dialer on this device ($phone).',
            ),
          ),
        );
      }
    } on MissingPluginException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to open phone dialer ($phone).')),
      );
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to open phone dialer ($phone).')),
      );
    }
  }

  Future<void> _showSubmitTicketSheet() async {
    final subjectCtrl = TextEditingController();
    final bookingCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var submitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              16,
              AppSpacing.screenHorizontal,
              MediaQuery.viewInsetsOf(ctx).bottom + 20,
            ),
            child: Form(
              key: formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Submit Support Ticket', style: AppTypography.sectionTitle()),
                  const SizedBox(height: 12),
                  CustomTextField(
                    controller: subjectCtrl,
                    hintText: 'Subject (e.g. Deposit refund inquiry)',
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Enter a brief subject'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  CustomTextField(
                    controller: bookingCtrl,
                    hintText: 'Booking ID (optional)',
                  ),
                  const SizedBox(height: 10),
                  CustomTextField(
                    controller: msgCtrl,
                    hintText: 'Describe how we can help...',
                    maxLines: 4,
                    validator: (v) => (v == null || v.trim().length < 5)
                        ? 'Enter at least 5 characters'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  PrimaryPillButton(
                    label: 'Submit Ticket',
                    isLoading: submitting,
                    onPressed: submitting
                        ? null
                        : () async {
                            if (!(formKey.currentState?.validate() ?? false)) {
                              return;
                            }
                            setModalState(() => submitting = true);
                            try {
                              await ref
                                  .read(accountRepositoryProvider)
                                  .submitSupportTicket(
                                    subject: subjectCtrl.text.trim(),
                                    message: msgCtrl.text.trim(),
                                    bookingId: bookingCtrl.text.trim(),
                                  );
                              if (!ctx.mounted) return;
                              Navigator.of(ctx).pop();
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Support ticket submitted! Our team will respond shortly.',
                                  ),
                                ),
                              );
                            } catch (e) {
                              setModalState(() => submitting = false);
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(e.toString())),
                              );
                            }
                          },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    subjectCtrl.dispose();
    bookingCtrl.dispose();
    msgCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final faqsAsync = ref.watch(faqsProvider);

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
                  title: 'Help & Support',
                  onBack: () => popOrGoRoleProfile(
                    context,
                    ref.read(authProvider).currentUser.role,
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenHorizontal,
                      4,
                      AppSpacing.screenHorizontal,
                      16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CustomTextField(
                          controller: _searchCtrl,
                          hintText: 'Search help topics...',
                          prefixIcon: Icons.search_rounded,
                          verticalPadding: 13,
                          onChanged: (v) => setState(() => _searchQuery = v),
                        ),
                        const SizedBox(height: 16),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _SupportQuickCard(
                                  icon: Icons.chat_outlined,
                                  title: 'Chat',
                                  subtitle: 'Message product\nproviders',
                                  onTap: () => context.push(AppRoutes.chats),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _SupportQuickCard(
                                  icon: Icons.phone_outlined,
                                  title: 'Call Support',
                                  subtitle: 'Available 24/7',
                                  onTap: _dialSupport,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                        Text(
                          'Frequently Asked Questions',
                          style: AppTypography.sectionTitle().copyWith(
                            fontSize: 15.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                        faqsAsync.when(
                          data: (faqs) {
                            final q = _searchQuery.trim().toLowerCase();
                            final filtered = q.isEmpty
                                ? faqs
                                : faqs
                                    .where(
                                      (f) =>
                                          f.question
                                              .toLowerCase()
                                              .contains(q) ||
                                          f.answer.toLowerCase().contains(q),
                                    )
                                    .toList();

                            if (filtered.isEmpty) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 20,
                                ),
                                child: Center(
                                  child: Text(
                                    'No help topics match your search.',
                                    style: AppTypography.bodySmall(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              );
                            }

                            return Column(
                              children: filtered.map((faq) {
                                final isExpanded = faq.id == _expandedFaqId;
                                if (isExpanded) {
                                  return GestureDetector(
                                    onTap: () =>
                                        setState(() => _expandedFaqId = ''),
                                    child: Container(
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(bottom: 6),
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: AppColors.mintSoft,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  faq.question,
                                                  style:
                                                      AppTypography.cardTitle()
                                                          .copyWith(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              const Icon(
                                                Icons.keyboard_arrow_down_rounded,
                                                size: 20,
                                                color: AppColors.textSecondary,
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            faq.answer,
                                            style: AppTypography.bodySmall(
                                              color: AppColors.textPrimary,
                                            ).copyWith(
                                              fontSize: 12.5,
                                              height: 1.4,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }

                                return Column(
                                  children: [
                                    InkWell(
                                      onTap: () => setState(
                                        () => _expandedFaqId = faq.id,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 14,
                                          horizontal: 4,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                faq.question,
                                                style: AppTypography.cardTitle()
                                                    .copyWith(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            const Icon(
                                              Icons.chevron_right_rounded,
                                              size: 20,
                                              color: AppColors.textSecondary,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const Divider(
                                      height: 1,
                                      color: AppColors.border,
                                    ),
                                  ],
                                );
                              }).toList(),
                            );
                          },
                          loading: () => const Column(
                            children: [
                              SkeletonBox(height: 52),
                              SizedBox(height: 10),
                              SkeletonBox(height: 52),
                              SizedBox(height: 10),
                              SkeletonBox(height: 52),
                            ],
                          ),
                          error: (e, st) => ErrorStateView(
                            message: 'Unable to load help topics.',
                            onRetry: () => ref.invalidate(faqsProvider),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _showSubmitTicketSheet,
                            icon: const Icon(
                              Icons.confirmation_number_outlined,
                              size: 18,
                              color: AppColors.primaryDark,
                            ),
                            label: Text(
                              'Still need help? Submit a support ticket',
                              style: AppTypography.bodySmall(
                                color: AppColors.primaryDark,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ],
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
                  child: PrimaryPillButton(
                    label: 'Chat with Providers',
                    showTrailingArrow: true,
                    onPressed: () => context.push(AppRoutes.chats),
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

class _SupportQuickCard extends StatelessWidget {
  const _SupportQuickCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.lavenderPayable,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 116),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, size: 24, color: AppColors.primaryDark),
                const SizedBox(height: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.cardTitle().copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: AppTypography.caption(
                        color: AppColors.textSecondary,
                      ).copyWith(fontSize: 11.5, height: 1.3),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
