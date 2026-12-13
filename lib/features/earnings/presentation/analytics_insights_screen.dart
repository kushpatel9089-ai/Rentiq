import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/provider_bottom_nav.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/provider_pills.dart';
import '../../../routes/app_router.dart';
import '../../listings/providers/listings_provider.dart';
import '../models/wallet_models.dart';
import '../providers/earnings_provider.dart';

/// 10 Analytics & Insights: Period revenue bars, top listings, and ratings.
class AnalyticsInsightsScreen extends ConsumerStatefulWidget {
  const AnalyticsInsightsScreen({super.key});

  @override
  ConsumerState<AnalyticsInsightsScreen> createState() =>
      _AnalyticsInsightsScreenState();
}

class _AnalyticsInsightsScreenState
    extends ConsumerState<AnalyticsInsightsScreen> {
  int _selectedPeriod = 1; // Default: Month

  @override
  Widget build(BuildContext context) {
    final earnings = ref.watch(earningsProvider);
    final listings = ref.watch(listingsProvider).items;
    final topListings = [...listings]
      ..sort((a, b) => b.rentalCount.compareTo(a.rentalCount));
    final series = earnings.analyticsByPeriod[_selectedPeriod];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Analytics & Insights',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go(AppRoutes.providerEarnings),
            ),
            Expanded(
              child: ListView(
                padding: AppSpacing.screenPadding.copyWith(top: 10, bottom: 20),
                children: [
                  ProviderSegmentedToggle(
                    labels: const ['Week', 'Month', 'Year'],
                    selectedIndex: _selectedPeriod,
                    onSelected: (i) => setState(() => _selectedPeriod = i),
                  ),
                  const SizedBox(height: 14),
                  _MonthlyRevenueChartCard(data: series),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.mintSoft,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusLg),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Top Performing Listings',
                          style: AppTextStyles.cardTitle,
                        ),
                        const SizedBox(height: 10),
                        if (topListings.isEmpty)
                          Text(
                            'No listings analytics available yet.',
                            style: AppTextStyles.bodyRegular.copyWith(
                              color: AppColors.mintDeep,
                            ),
                          )
                        else
                          for (final item in topListings.take(3)) ...[
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                '${item.title} • ${item.rentalCount} rentals',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.bodyRegular.copyWith(
                                  color: AppColors.mintDeep,
                                ),
                              ),
                            ),
                          ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _KpiFooterCard(
                          valueText: '${earnings.acceptanceRate}%',
                          label: 'Acceptance',
                          trailingIcon: Icons.check,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _KpiFooterCard(
                          valueText: earnings.avgRating.toStringAsFixed(1),
                          label: 'Avg Rating',
                          showFilledStar: true,
                          trailingIcon: Icons.star_border,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ProviderBottomNav(
        variant: ProviderNavVariant.walletTabs,
        activeIndex: 1,
        onSelectRoute: (route) => context.go(route),
      ),
    );
  }
}

class _MonthlyRevenueChartCard extends StatelessWidget {
  const _MonthlyRevenueChartCard({required this.data});

  final AnalyticsTimeframeData data;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.lavenderSoft,
        borderRadius: BorderRadius.circular(AppSpacing.radiusHero),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            data.heading,
            style: AppTextStyles.subtitle.copyWith(
              color: AppColors.lavenderDeep,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Flexible(
                child: Text(
                  CurrencyFormatter.format(data.amount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.revenueHeadline,
                ),
              ),
              const SizedBox(width: 8),
              ProviderStatusPill(
                label: data.deltaBadge,
                backgroundColor: AppColors.mintSoft,
                textColor: AppColors.mintDeep,
              ),
            ],
          ),
          const SizedBox(height: 18),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 118),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: data.bars.map((bar) {
                return Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: 22,
                        height: 88 * bar.normalizedHeight,
                        decoration: BoxDecoration(
                          color: bar.isHighlighted
                              ? AppColors.primaryDark
                              : AppColors.chartBarInactive,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                            bottom: Radius.circular(3),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        bar.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.lavenderDeep,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiFooterCard extends StatelessWidget {
  const _KpiFooterCard({
    required this.valueText,
    required this.label,
    required this.trailingIcon,
    this.showFilledStar = false,
  });

  final String valueText;
  final String label;
  final IconData trailingIcon;
  final bool showFilledStar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(valueText, style: AppTextStyles.metricValue),
              if (showFilledStar) ...[
                const SizedBox(width: 3),
                const Icon(
                  Icons.star,
                  size: 18,
                  color: AppColors.textPrimary,
                ),
              ],
              const Spacer(),
              Icon(trailingIcon, size: 20, color: AppColors.textSecondary),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.subtitle,
          ),
        ],
      ),
    );
  }
}
