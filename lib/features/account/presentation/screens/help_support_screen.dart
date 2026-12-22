import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/services/runtime_config_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/dashed_empty_card.dart';
import '../../../../core/widgets/high_quality_image.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../booking/domain/booking.dart';
import '../../../booking/presentation/providers/booking_provider.dart';
import '../../domain/account_models.dart';
import '../providers/account_provider.dart';

/// Redesigned Help & Support screen matching the clean white reference layout:
/// pill action buttons ("Chat with Us" / "Raise a Ticket"), dashed empty cards
/// for active tickets & recent order, expandable FAQ accordion card, and
/// preserved helpline dialer + unlimited-length support ticket submission.
class HelpSupportScreen extends ConsumerStatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  ConsumerState<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends ConsumerState<HelpSupportScreen> {
  String _expandedFaqId = '';
  bool _showAllFaqsInline = false;

  Future<void> _dialSupport() async {
    final phone =
        ref.read(runtimeAppConfigProvider).value?.helplinePhone.trim() ?? '';
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Helpline number is not configured yet. Please raise a support ticket.',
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
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.sheetTop,
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screenH,
              20,
              AppSpacing.screenH,
              MediaQuery.viewInsetsOf(ctx).bottom + 24,
            ),
            child: Form(
              key: formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: const BoxDecoration(
                        color: AppColors.borderSubtle,
                        borderRadius: AppRadius.brPill,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Raise a Support Ticket',
                    style: AppTypography.sectionTitle(),
                  ),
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
                  // Multiline description without character cap (QA Round 3 fix preserved).
                  CustomTextField(
                    controller: msgCtrl,
                    hintText: 'Describe how we can help...',
                    maxLines: 5,
                    validator: (v) => (v == null || v.trim().length < 5)
                        ? 'Enter at least 5 characters'
                        : null,
                  ),
                  const SizedBox(height: 16),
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

  Future<void> _openAllFaqsSheet(List<FaqItem> faqs) async {
    final searchCtrl = TextEditingController();
    String query = '';
    String expandedId = _expandedFaqId;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.94,
        builder: (_, scrollCtrl) => StatefulBuilder(
          builder: (ctx, setSheetState) {
            final q = query.trim().toLowerCase();
            final filtered = q.isEmpty
                ? faqs
                : faqs
                    .where(
                      (f) =>
                          f.question.toLowerCase().contains(q) ||
                          f.answer.toLowerCase().contains(q),
                    )
                    .toList();

            return SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.screenH,
                  14,
                  AppSpacing.screenH,
                  MediaQuery.viewInsetsOf(ctx).bottom + 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: const BoxDecoration(
                          color: AppColors.borderSubtle,
                          borderRadius: AppRadius.brPill,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text('All FAQs', style: AppTypography.sectionTitle()),
                    const SizedBox(height: 12),
                    CustomTextField(
                      controller: searchCtrl,
                      hintText: 'Search help topics...',
                      prefixIcon: Icons.search_rounded,
                      verticalPadding: 12,
                      onChanged: (v) => setSheetState(() => query = v),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: filtered.isEmpty
                          ? const EmptyStateView(
                              icon: Icons.help_outline_rounded,
                              title: 'No matching help topics',
                              subtitle: 'Try searching with a different keyword.',
                            )
                          : ListView.separated(
                              controller: scrollCtrl,
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) => const Divider(
                                height: 1,
                                color: AppColors.borderLight,
                              ),
                              itemBuilder: (_, index) {
                                final faq = filtered[index];
                                return _FaqAccordionRow(
                                  faq: faq,
                                  isExpanded: faq.id == expandedId,
                                  onTap: () => setSheetState(() {
                                    expandedId =
                                        faq.id == expandedId ? '' : faq.id;
                                  }),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    searchCtrl.dispose();
  }

  void _openPastTicketsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => Consumer(
          builder: (_, ref, _) {
            final ticketsAsync = ref.watch(supportTicketsProvider);
            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenH,
                  14,
                  AppSpacing.screenH,
                  20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: const BoxDecoration(
                          color: AppColors.borderSubtle,
                          borderRadius: AppRadius.brPill,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text('Past Tickets', style: AppTypography.sectionTitle()),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ticketsAsync.when(
                        loading: () => const ListSkeletonView(itemCount: 3),
                        error: (_, _) => ErrorStateView(
                          message: 'Unable to load past tickets.',
                          onRetry: () => ref.invalidate(supportTicketsProvider),
                        ),
                        data: (allTickets) {
                          final past =
                              allTickets.where((t) => !t.isActive).toList();
                          if (past.isEmpty) {
                            return const EmptyStateView(
                              icon: Icons.confirmation_number_outlined,
                              title: 'No past tickets yet',
                              subtitle:
                                  'Resolved and closed support tickets will appear here.',
                            );
                          }
                          return ListView.separated(
                            controller: scrollCtrl,
                            itemCount: past.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, idx) => _SupportTicketCard(
                              ticket: past[idx],
                              onTap: () => _showTicketDetail(past[idx]),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _showTicketDetail(SupportTicketItem ticket) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(ticket.subject, style: AppTypography.cardTitle()),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${ticket.id} · ${ticket.statusLabel} · ${DateFormat('dd MMM yyyy').format(ticket.createdAt)}',
                style: AppTypography.caption(color: AppColors.textMuted),
              ),
              if (ticket.bookingId.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Booking: ${ticket.bookingId}',
                  style: AppTypography.caption(color: AppColors.primaryBlue),
                ),
              ],
              const SizedBox(height: 12),
              Text(ticket.message, style: AppTypography.body()),
              if (ticket.adminReply.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.lavenderPayable,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Support Reply',
                        style: AppTypography.caption(
                          color: AppColors.primaryBlue,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(ticket.adminReply, style: AppTypography.bodySmall()),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final isLoggedIn = auth.isAuthenticated;
    final faqsAsync = ref.watch(faqsProvider);
    final ticketsAsync = ref.watch(supportTicketsProvider);
    final bookingsAsync = ref.watch(bookingsProvider);
    final helpline =
        ref.watch(runtimeAppConfigProvider).value?.helplinePhone.trim() ?? '';

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Responsive.clampWidth(context),
            ),
            child: Column(
              children: [
                // Crisp left-aligned header matching reference screenshot
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, AppSpacing.screenH, 8),
                  child: Row(
                    children: [
                      Semantics(
                        button: true,
                        label: 'Back',
                        child: SizedBox(
                          width: AppSpacing.minTapTarget,
                          height: AppSpacing.minTapTarget,
                          child: InkWell(
                            borderRadius: AppRadius.brPill,
                            onTap: () => popOrGoRoleProfile(
                              context,
                              auth.currentUser.role,
                            ),
                            child: const Icon(
                              Icons.chevron_left_rounded,
                              size: 28,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Expanded(
                        child: Text(
                          'Help & Support',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.headlineMedium(
                            color: AppColors.textPrimary,
                          ).copyWith(fontSize: 20),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    color: AppColors.primaryBlue,
                    onRefresh: () async {
                      ref.invalidate(faqsProvider);
                      if (isLoggedIn) ref.invalidate(bookingsProvider);
                    },
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenH,
                        8,
                        AppSpacing.screenH,
                        28,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Dual Pill CTAs: filled Chat with Us + outlined Raise a Ticket
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: AppSpacing.minTapTarget,
                                  child: ElevatedButton.icon(
                                    onPressed: () =>
                                        context.push(AppRoutes.chats),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primaryAction,
                                      foregroundColor: AppColors.surface,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      shape: const RoundedRectangleBorder(
                                        borderRadius: AppRadius.brPill,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Chat with Us',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: SizedBox(
                                  height: AppSpacing.minTapTarget,
                                  child: OutlinedButton.icon(
                                    onPressed: _showSubmitTicketSheet,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.primaryAction,
                                      backgroundColor: AppColors.surface,
                                      side: const BorderSide(
                                        color: AppColors.primaryAction,
                                        width: 1.3,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      shape: const RoundedRectangleBorder(
                                        borderRadius: AppRadius.brPill,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.confirmation_number_outlined,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Raise a Ticket',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 26),

                          // ACTIVE TICKETS section
                          _SupportSectionHeader(
                            title: 'ACTIVE TICKETS',
                            linkLabel: 'View Past Tickets',
                            onTap: () {
                              if (!isLoggedIn) {
                                context.push(AppRoutes.login);
                                return;
                              }
                              _openPastTicketsSheet();
                            },
                          ),
                          const SizedBox(height: 12),
                          if (!isLoggedIn)
                            DashedEmptyCard(
                              message:
                                  'Login to view your tickets and orders.',
                              actionLabel: 'Login',
                              onAction: () => context.push(AppRoutes.login),
                            )
                          else
                            ticketsAsync.when(
                              loading: () => const SkeletonBox(
                                height: 84,
                                borderRadius: AppRadius.lg,
                              ),
                              error: (_, _) => ErrorStateView(
                                message: 'Unable to load support tickets.',
                                onRetry: () =>
                                    ref.invalidate(supportTicketsProvider),
                              ),
                              data: (tickets) {
                                final active = tickets
                                    .where((t) => t.isActive)
                                    .toList();
                                if (active.isEmpty) {
                                  return DashedEmptyCard(
                                    message:
                                        'No active tickets right now. Raise a ticket if you need help.',
                                    actionLabel: 'Raise a Ticket',
                                    onAction: _showSubmitTicketSheet,
                                  );
                                }
                                return Column(
                                  children: [
                                    for (final ticket in active) ...[
                                      _SupportTicketCard(
                                        ticket: ticket,
                                        onTap: () => _showTicketDetail(ticket),
                                      ),
                                      const SizedBox(height: 10),
                                    ],
                                  ],
                                );
                              },
                            ),
                          const SizedBox(height: 26),

                          // RECENT ORDER section
                          _SupportSectionHeader(
                            title: 'RECENT ORDER',
                            linkLabel: 'Need Help with Previous Orders',
                            onTap: () {
                              if (!isLoggedIn) {
                                context.push(AppRoutes.login);
                                return;
                              }
                              context.push(AppRoutes.rentalHistory);
                            },
                          ),
                          const SizedBox(height: 12),
                          if (!isLoggedIn)
                            DashedEmptyCard(
                              message:
                                  'Login to view your tickets and orders.',
                              actionLabel: 'Login',
                              onAction: () => context.push(AppRoutes.login),
                            )
                          else
                            bookingsAsync.when(
                              loading: () => const SkeletonBox(
                                height: 92,
                                borderRadius: AppRadius.lg,
                              ),
                              error: (_, _) => ErrorStateView(
                                message: 'Unable to load your recent order.',
                                onRetry: () => ref.invalidate(bookingsProvider),
                              ),
                              data: (bookings) {
                                if (bookings.isEmpty) {
                                  return const DashedEmptyCard(
                                    message:
                                        'No recent orders yet. Rent something to track it here.',
                                  );
                                }
                                final latest = bookings.first;
                                return _RecentOrderCard(
                                  booking: latest,
                                  onTap: () => context.push(
                                    '/tracking/${Uri.encodeComponent(latest.id)}',
                                  ),
                                );
                              },
                            ),
                          const SizedBox(height: 28),

                          // FAQs accordion card
                          _SupportSectionHeader(
                            title: 'FAQs',
                            linkLabel: 'View All FAQs',
                            onTap: () {
                              final faqs = faqsAsync.value ?? const <FaqItem>[];
                              if (faqs.isEmpty) return;
                              _openAllFaqsSheet(faqs);
                            },
                          ),
                          const SizedBox(height: 12),
                          faqsAsync.when(
                            loading: () => const Column(
                              children: [
                                SkeletonBox(
                                  height: 54,
                                  borderRadius: AppRadius.md,
                                ),
                                SizedBox(height: 10),
                                SkeletonBox(
                                  height: 54,
                                  borderRadius: AppRadius.md,
                                ),
                                SizedBox(height: 10),
                                SkeletonBox(
                                  height: 54,
                                  borderRadius: AppRadius.md,
                                ),
                              ],
                            ),
                            error: (_, _) => ErrorStateView(
                              message: 'Unable to load help topics.',
                              onRetry: () => ref.invalidate(faqsProvider),
                            ),
                            data: (faqs) {
                              if (faqs.isEmpty) {
                                return const DashedEmptyCard(
                                  icon: Icons.help_outline_rounded,
                                  message:
                                      'No FAQs available yet. Frequently asked questions will appear here.',
                                );
                              }
                              final visibleCount = _showAllFaqsInline
                                  ? faqs.length
                                  : (faqs.length > 5 ? 5 : faqs.length);
                              final visible = faqs.take(visibleCount).toList();
                              final hasMore = faqs.length > visibleCount;

                              return Container(
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: AppRadius.brXl,
                                  border: Border.all(
                                    color: AppColors.borderLight,
                                  ),
                                  boxShadow: AppShadows.cardSubtle,
                                ),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  6,
                                  16,
                                  18,
                                ),
                                child: Column(
                                  children: [
                                    for (var i = 0; i < visible.length; i++) ...[
                                      _FaqAccordionRow(
                                        faq: visible[i],
                                        isExpanded:
                                            visible[i].id == _expandedFaqId,
                                        onTap: () => setState(() {
                                          _expandedFaqId =
                                              _expandedFaqId == visible[i].id
                                                  ? ''
                                                  : visible[i].id;
                                        }),
                                      ),
                                      if (i != visible.length - 1)
                                        const Divider(
                                          height: 1,
                                          color: AppColors.borderLight,
                                        ),
                                    ],
                                    if (hasMore) ...[
                                      const SizedBox(height: 16),
                                      SizedBox(
                                        height: 44,
                                        child: TextButton(
                                          onPressed: () => setState(
                                            () => _showAllFaqsInline = true,
                                          ),
                                          style: TextButton.styleFrom(
                                            backgroundColor:
                                                AppColors.faqPillBg,
                                            foregroundColor:
                                                AppColors.textPrimary,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 28,
                                            ),
                                            shape: const RoundedRectangleBorder(
                                              borderRadius: AppRadius.brPill,
                                            ),
                                          ),
                                          child: Text(
                                            'View more FAQs',
                                            style: AppTypography.button(
                                              color: AppColors.textPrimary,
                                            ).copyWith(fontSize: 13.5),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),

                          // Preserved helpline dialer action when configured in app_config
                          if (helpline.isNotEmpty) ...[
                            const SizedBox(height: 20),
                            Center(
                              child: TextButton.icon(
                                onPressed: _dialSupport,
                                icon: const Icon(
                                  Icons.phone_outlined,
                                  size: 18,
                                  color: AppColors.primaryAction,
                                ),
                                label: Text(
                                  'Call Rentiq Helpline ($helpline)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodySmall(
                                    color: AppColors.primaryAction,
                                  ).copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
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

class _SupportSectionHeader extends StatelessWidget {
  const _SupportSectionHeader({
    required this.title,
    required this.linkLabel,
    required this.onTap,
  });

  final String title;
  final String linkLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          title,
          style: AppTypography.cardTitle(color: AppColors.textPrimary)
              .copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              borderRadius: AppRadius.brSm,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        linkLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: AppTypography.bodySmall(
                          color: AppColors.primaryAction,
                        ).copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: AppColors.primaryAction,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RecentOrderCard extends StatelessWidget {
  const _RecentOrderCard({
    required this.booking,
    required this.onTap,
  });

  final RentalBooking booking;
  final VoidCallback onTap;

  String _statusLabel(BookingStatus status) {
    return switch (status) {
      BookingStatus.requested => 'Requested',
      BookingStatus.confirmed => 'Confirmed',
      BookingStatus.qualityChecked => 'Ready',
      BookingStatus.outForDelivery => 'Out for delivery',
      BookingStatus.delivered => 'Active',
      BookingStatus.returned => 'Completed',
      BookingStatus.cancelled => 'Cancelled',
    };
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('d MMM');
    final range =
        '${df.format(booking.startDate)} – ${df.format(booking.endDate)}';
    final statusColor = booking.isCancelled
        ? AppColors.dangerRed
        : (booking.isCompleted
            ? AppColors.walletBadgeAccent
            : AppColors.ordersAccentOrange);

    return Material(
      color: AppColors.surface,
      borderRadius: AppRadius.brLg,
      child: InkWell(
        borderRadius: AppRadius.brLg,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: AppRadius.brLg,
            border: Border.all(color: AppColors.borderLight),
            boxShadow: AppShadows.cardSubtle,
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: AppRadius.brSm,
                child: SizedBox(
                  width: 60,
                  height: 60,
                  child: HighQualityImage(
                    source: booking.product.imageAsset,
                    width: 60,
                    height: 60,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      booking.product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardTitle(
                        color: AppColors.textPrimary,
                      ).copyWith(fontSize: 14),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${booking.orderCode} · $range',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption(
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: AppRadius.brPill,
                          ),
                          child: Text(
                            _statusLabel(booking.status),
                            style: AppTypography.caption(color: statusColor)
                                .copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          CurrencyFormatter.format(booking.totalPaid),
                          style: AppTypography.cardTitle(
                            color: AppColors.textPrimary,
                          ).copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FaqAccordionRow extends StatelessWidget {
  const _FaqAccordionRow({
    required this.faq,
    required this.isExpanded,
    required this.onTap,
  });

  final FaqItem faq;
  final bool isExpanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: AppRadius.brSm,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    faq.question,
                    style: AppTypography.cardTitle(
                      color: AppColors.textPrimary,
                    ).copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      height: 1.32,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                AnimatedRotation(
                  turns: isExpanded ? 0.5 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 22,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: isExpanded
                  ? Padding(
                      padding: const EdgeInsets.only(top: 10, right: 20),
                      child: Text(
                        faq.answer,
                        style: AppTypography.body(
                          color: AppColors.textSecondary,
                        ).copyWith(fontSize: 13.5, height: 1.45),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportTicketCard extends StatelessWidget {
  const _SupportTicketCard({
    required this.ticket,
    required this.onTap,
  });

  final SupportTicketItem ticket;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isOpen = ticket.isActive;
    final badgeBg = isOpen ? AppColors.lavenderPayable : AppColors.walletBadgeFill;
    final badgeFg =
        isOpen ? AppColors.primaryBlue : AppColors.walletBadgeAccent;

    return Material(
      color: AppColors.surface,
      borderRadius: AppRadius.brLg,
      child: InkWell(
        borderRadius: AppRadius.brLg,
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.brLg,
            border: Border.all(color: AppColors.borderLight),
            boxShadow: AppShadows.cardSubtle,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ticket.subject,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardTitle().copyWith(fontSize: 14.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: AppRadius.brPill,
                    ),
                    child: Text(
                      ticket.statusLabel,
                      style: AppTypography.caption(color: badgeFg).copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${ticket.id} · ${DateFormat('dd MMM yyyy').format(ticket.createdAt)}',
                style: AppTypography.caption(color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
