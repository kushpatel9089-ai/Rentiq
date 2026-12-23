import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_shadows.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/account_provider.dart';

/// Dedicated My Tickets screen (separate from Help & Support hub) with
/// Active / Past tabs, search, status chips, detail dialog, and Raise a Ticket.
class MyTicketsScreen extends ConsumerStatefulWidget {
  const MyTicketsScreen({super.key});

  @override
  ConsumerState<MyTicketsScreen> createState() => _MyTicketsScreenState();
}

class _MyTicketsScreenState extends ConsumerState<MyTicketsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _showPast = false;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showRaiseTicketSheet() async {
    final subjectCtrl = TextEditingController();
    final bookingCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var submitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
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
                  Text(
                    'Raise a Support Ticket',
                    style: AppTypography.sectionTitle(),
                  ),
                  const SizedBox(height: 12),
                  CustomTextField(
                    controller: subjectCtrl,
                    hintText: 'Subject',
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
                    hintText: 'Describe your issue...',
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
                                    'Support ticket submitted! We will reply shortly.',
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

  void _showTicketDetail(SupportTicketItem ticket) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.brLg),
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
    final role = ref.watch(authProvider.select((s) => s.currentUser.role));
    final ticketsAsync = ref.watch(supportTicketsProvider);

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
                  title: 'My Tickets',
                  onBack: () => popOrGoRoleProfile(context, role),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenHorizontal,
                  ),
                  child: CustomTextField(
                    controller: _searchCtrl,
                    hintText: 'Search by ticket ID or subject...',
                    prefixIcon: Icons.search_rounded,
                    verticalPadding: 12,
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenHorizontal,
                  ),
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Active'),
                        selected: !_showPast,
                        onSelected: (_) => setState(() => _showPast = false),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Past'),
                        selected: _showPast,
                        onSelected: (_) => setState(() => _showPast = true),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ticketsAsync.when(
                    loading: () => const ListSkeletonView(itemCount: 3),
                    error: (_, _) => ErrorStateView(
                      message: 'Unable to load tickets.',
                      onRetry: () => ref.invalidate(supportTicketsProvider),
                    ),
                    data: (allTickets) {
                      final q = _query.trim().toLowerCase();
                      final filtered = allTickets.where((t) {
                        if (_showPast ? t.isActive : !t.isActive) return false;
                        if (q.isEmpty) return true;
                        return t.id.toLowerCase().contains(q) ||
                            t.subject.toLowerCase().contains(q) ||
                            t.message.toLowerCase().contains(q);
                      }).toList();

                      if (filtered.isEmpty) {
                        return EmptyStateView(
                          icon: Icons.confirmation_number_outlined,
                          title: _showPast
                              ? 'No past tickets yet'
                              : 'No active tickets',
                          subtitle: _showPast
                              ? 'Resolved and closed tickets will appear here.'
                              : 'Need help with a rental? Raise a ticket below.',
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          0,
                          AppSpacing.screenHorizontal,
                          16,
                        ),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final t = filtered[idx];
                          final bg = t.isActive
                              ? AppColors.lavenderPayable
                              : AppColors.walletBadgeFill;
                          final fg = t.isActive
                              ? AppColors.primaryBlue
                              : AppColors.walletBadgeAccent;
                          return Material(
                            color: AppColors.surface,
                            borderRadius: AppRadius.brLg,
                            child: InkWell(
                              borderRadius: AppRadius.brLg,
                              onTap: () => _showTicketDetail(t),
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  borderRadius: AppRadius.brLg,
                                  border: Border.all(
                                    color: AppColors.borderLight,
                                  ),
                                  boxShadow: AppShadows.cardSubtle,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            t.subject,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTypography.cardTitle(),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: bg,
                                            borderRadius: AppRadius.brPill,
                                          ),
                                          child: Text(
                                            t.statusLabel,
                                            style: AppTypography.caption(
                                              color: fg,
                                            ).copyWith(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${t.id} · ${DateFormat('dd MMM yyyy').format(t.createdAt)}',
                                      style: AppTypography.caption(
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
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
                    label: 'Raise a Ticket',
                    onPressed: _showRaiseTicketSheet,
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
