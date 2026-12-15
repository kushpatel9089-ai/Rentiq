import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/provider_bottom_nav.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_pills.dart';
import '../../../routes/app_router.dart';
import '../models/wallet_models.dart';
import '../providers/earnings_provider.dart';

/// 09 Earnings & Wallet: Available balance hero, escrow metrics, and payouts ledger.
class EarningsWalletScreen extends ConsumerWidget {
  const EarningsWalletScreen({
    super.key,
    this.openedFromProfile = false,
  });

  final bool openedFromProfile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earnings = ref.watch(earningsProvider);

    return RootTabPopScope(
      isRootTab: !openedFromProfile,
      child: Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Earnings & Wallet',
              onBack: () {
                if (openedFromProfile) {
                  popOrGo(context, AppRoutes.providerProfile);
                } else {
                  navigateProviderTab(context, AppRoutes.providerDashboard);
                }
              },
              trailing: ProviderCircleIconButton(
                icon: Icons.notifications_none_rounded,
                tooltip: 'Notifications',
                onTap: () => context.push(AppRoutes.providerNotifications),
              ),
            ),
            Expanded(
              child: ListView(
                padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 20),
                children: [
                  _BalanceHeroCard(
                    availableBalance: earnings.availableBalance,
                    autoPayoutDate: earnings.autoPayoutDate,
                    onWithdraw: () => context.push(AppRoutes.providerWithdraw),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _WalletSummaryCard(
                          label: 'This Month',
                          amount: earnings.thisMonthEarnings,
                          backgroundColor: AppColors.mintSoft,
                          labelColor: AppColors.mintDeep,
                          onTap: () => context.push(AppRoutes.providerAnalytics),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _WalletSummaryCard(
                          label: 'In Escrow',
                          amount: earnings.inEscrowAmount,
                          backgroundColor: AppColors.lavenderSoft,
                          labelColor: AppColors.lavenderDeep,
                          onTap: () => navigateProviderTab(
                            context,
                            AppRoutes.providerOrders,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Recent Payouts & Earnings',
                    style: AppTextStyles.sectionTitle,
                  ),
                  const SizedBox(height: 10),
                  if (earnings.transactions.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusLg),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Center(
                        child: Text(
                          'No wallet transactions recorded yet.',
                          style: AppTextStyles.subtitle,
                        ),
                      ),
                    )
                  else
                    for (final tx in earnings.transactions) ...[
                      _TransactionCard(transaction: tx),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ProviderBottomNav(
        variant: ProviderNavVariant.walletTabs,
        activeIndex: openedFromProfile ? 3 : 1,
        onSelectRoute: (route) => navigateProviderTab(context, route),
      ),
      ),
    );
  }

}

class _BalanceHeroCard extends StatelessWidget {
  const _BalanceHeroCard({
    required this.availableBalance,
    required this.autoPayoutDate,
    required this.onWithdraw,
  });

  final int availableBalance;
  final String autoPayoutDate;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.heroDark,
        borderRadius: BorderRadius.circular(AppSpacing.radiusHero),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Available Balance',
            style: AppTextStyles.subtitle.copyWith(
              color: AppColors.textOnDarkMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            CurrencyFormatter.format(availableBalance),
            style: AppTextStyles.heroAmount,
          ),
          const SizedBox(height: 8),
          ProviderStatusPill(
            label: 'Auto-payout: $autoPayoutDate',
            backgroundColor: AppColors.mintSoft,
            textColor: AppColors.mintDeep,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          ),
          const SizedBox(height: 14),
          ProviderPrimaryButton(
            label: 'Withdraw Funds',
            showArrow: true,
            height: 42,
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.textPrimary,
            onPressed: onWithdraw,
          ),
        ],
      ),
    );
  }
}

class _WalletSummaryCard extends StatelessWidget {
  const _WalletSummaryCard({
    required this.label,
    required this.amount,
    required this.backgroundColor,
    required this.labelColor,
    required this.onTap,
  });

  final String label;
  final int amount;
  final Color backgroundColor;
  final Color labelColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.subtitle.copyWith(color: labelColor),
              ),
              const SizedBox(height: 4),
              Text(
                CurrencyFormatter.format(amount),
                style: AppTextStyles.screenTitle.copyWith(
                  fontSize: 20,
                  fontVariations: const [FontVariation('wght', 700)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransactionCard extends StatelessWidget {
  const _TransactionCard({required this.transaction});

  final WalletTransaction transaction;

  @override
  Widget build(BuildContext context) {
    final isCredit = transaction.amount >= 0;
    final (icon, bgColor, iconColor) = switch (transaction.kind) {
      WalletTransactionKind.laptop => (
          Icons.laptop_mac_outlined,
          AppColors.mintSoft,
          AppColors.mintDeep,
        ),
      WalletTransactionKind.camera => (
          Icons.camera_alt_outlined,
          AppColors.mintSoft,
          AppColors.mintDeep,
        ),
      WalletTransactionKind.bankWithdrawal => (
          Icons.account_balance_outlined,
          AppColors.lavenderSoft,
          AppColors.lavenderDeep,
        ),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaction.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  CurrencyFormatter.formatSigned(transaction.amount),
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: isCredit ? AppColors.emerald : AppColors.textPrimary,
                    fontVariations: const [FontVariation('wght', 700)],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(transaction.dateLabel, style: AppTextStyles.caption),
        ],
      ),
    );
  }
}
