import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/provider_buttons.dart';
import '../../../core/widgets/provider_header_bar.dart';
import '../../../core/widgets/high_quality_image.dart';
import '../../../routes/app_router.dart';
import '../models/provider_listing.dart';
import '../providers/listings_provider.dart';

/// 08 Availability Calendar: Booked vs blocked dates per listing.
class AvailabilityCalendarScreen extends ConsumerStatefulWidget {
  const AvailabilityCalendarScreen({super.key});

  @override
  ConsumerState<AvailabilityCalendarScreen> createState() =>
      _AvailabilityCalendarScreenState();
}

class _AvailabilityCalendarScreenState
    extends ConsumerState<AvailabilityCalendarScreen> {
  late DateTime _visibleMonth;
  int? _pendingDay;

  static const List<String> _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _visibleMonth = DateTime(now.year, now.month, 1);
  }

  String _isoForDay(int day) =>
      '${_visibleMonth.year.toString().padLeft(4, '0')}-${_visibleMonth.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  String get _monthTitle =>
      '${_monthNames[_visibleMonth.month - 1]} ${_visibleMonth.year}';

  @override
  Widget build(BuildContext context) {
    final listingsState = ref.watch(listingsProvider);
    if (listingsState.items.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              ProviderHeaderBar(
                title: 'Availability Calendar',
                onBack: () => context.canPop()
                    ? context.pop()
                    : context.go(AppRoutes.providerDashboard),
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: AppSpacing.screenPadding,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'No listings available yet.',
                          style: AppTextStyles.sectionTitle,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Add a product listing first to manage its calendar.',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.subtitle,
                        ),
                        const SizedBox(height: 16),
                        ProviderPrimaryButton(
                          label: 'Add Listing',
                          fullWidth: false,
                          onPressed: () =>
                              context.push(AppRoutes.providerAddProduct),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final selectedListing = listingsState.items
            .where((e) => e.id == listingsState.selectedListingId)
            .firstOrNull ??
        listingsState.items.first;
    final calendar = listingsState.calendars[selectedListing.id] ??
        const ListingCalendarData(
          bookedDateIsos: {},
          blockedDateIsos: {},
          bookingNotes: [],
        );

    final emptyLeading = _visibleMonth.weekday % 7; // Sunday = 0 .. Saturday = 6
    final daysCount = DateTime(_visibleMonth.year, _visibleMonth.month + 1, 0).day;
    final booked = calendar.bookedDaysForMonth(_visibleMonth.year, _visibleMonth.month);
    final blocked = calendar.blockedDaysForMonth(_visibleMonth.year, _visibleMonth.month);
    final activeNote = calendar.bookingNotes.firstOrNull;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            ProviderHeaderBar(
              title: 'Availability Calendar',
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go(AppRoutes.providerDashboard),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: AppSpacing.screenPadding.copyWith(top: 8, bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(color: AppColors.border, width: 1),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: selectedListing.id,
                          isExpanded: true,
                          dropdownColor: AppColors.surface,
                          icon: const Icon(
                            Icons.keyboard_arrow_down,
                            color: AppColors.textSecondary,
                          ),
                          items: listingsState.items.map((item) {
                            return DropdownMenuItem<String>(
                              value: item.id,
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: HighQualityImage(
                                      source: item.imageAsset,
                                      width: 26,
                                      height: 26,
                                      fit: BoxFit.cover,
                                      fallbackIcon: Icons.inventory_2_outlined,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      item.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.cardTitle,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (id) {
                            if (id != null) {
                              setState(() => _pendingDay = null);
                              ref
                                  .read(listingsProvider.notifier)
                                  .selectCalendarListing(id);
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _monthTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.sectionTitle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                          onPressed: () => setState(() {
                            _pendingDay = null;
                            _visibleMonth = DateTime(
                              _visibleMonth.year,
                              _visibleMonth.month - 1,
                              1,
                            );
                          }),
                          icon: const Icon(Icons.chevron_left, size: 22),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                          onPressed: () => setState(() {
                            _pendingDay = null;
                            _visibleMonth = DateTime(
                              _visibleMonth.year,
                              _visibleMonth.month + 1,
                              1,
                            );
                          }),
                          icon: const Icon(Icons.chevron_right, size: 22),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Row(
                      children: [
                        _WeekdayHeader('S'),
                        _WeekdayHeader('M'),
                        _WeekdayHeader('T'),
                        _WeekdayHeader('W'),
                        _WeekdayHeader('T'),
                        _WeekdayHeader('F'),
                        _WeekdayHeader('S'),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _CalendarGrid(
                      emptyLeading: emptyLeading,
                      daysCount: daysCount,
                      bookedDays: booked,
                      blockedDays: blocked,
                      selectedDay: _pendingDay,
                      onTapDay: (day) {
                        if (booked.contains(day)) return;
                        setState(() {
                          _pendingDay = _pendingDay == day ? null : day;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    const Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        _LegendDot(
                          color: AppColors.lavenderSoft,
                          label: 'Booked',
                        ),
                        _LegendDot(
                          color: AppColors.primaryDark,
                          label: 'Blocked',
                        ),
                        _LegendDot(
                          color: AppColors.surface,
                          borderColor: AppColors.border,
                          label: 'Available',
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.mintSoft,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                      child: activeNote != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  activeNote.dateLabel,
                                  style: AppTextStyles.cardTitle,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Booked by ${activeNote.renterName} • ${CurrencyFormatter.format(activeNote.payoutAmount)}',
                                  style: AppTextStyles.subtitle.copyWith(
                                    color: AppColors.mintDeep,
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              'No bookings scheduled for ${selectedListing.title}.',
                              style: AppTextStyles.subtitle.copyWith(
                                color: AppColors.mintDeep,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: AppSpacing.screenPadding.copyWith(top: 6, bottom: 16),
              child: ProviderPrimaryButton(
                label: 'Block Unavailable Dates',
                onPressed: () async {
                  final target = _pendingDay;
                  if (target == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Please tap an available date on the calendar first.',
                        ),
                      ),
                    );
                    return;
                  }
                  final wasBlocked = blocked.contains(target);
                  final iso = _isoForDay(target);
                  try {
                    await ref
                        .read(listingsProvider.notifier)
                        .toggleBlockIsoDate(selectedListing.id, iso);
                    if (!context.mounted) return;
                    setState(() => _pendingDay = null);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '${wasBlocked ? 'Unblocked' : 'Blocked'} $target $_monthTitle',
                        ),
                      ),
                    );
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(e.toString())),
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekdayHeader extends StatelessWidget {
  const _WeekdayHeader(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Center(
        child: Text(label, style: AppTextStyles.subtitle),
      ),
    );
  }
}

class _CalendarGrid extends StatelessWidget {
  const _CalendarGrid({
    required this.emptyLeading,
    required this.daysCount,
    required this.bookedDays,
    required this.blockedDays,
    required this.selectedDay,
    required this.onTapDay,
  });

  final int emptyLeading;
  final int daysCount;
  final Set<int> bookedDays;
  final Set<int> blockedDays;
  final int? selectedDay;
  final ValueChanged<int> onTapDay;

  @override
  Widget build(BuildContext context) {
    final totalCells = emptyLeading + daysCount;
    final rowsCount = (totalCells / 7).ceil();

    return Column(
      children: List.generate(rowsCount, (r) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Row(
            children: List.generate(7, (c) {
              final cellIndex = r * 7 + c;
              final day = cellIndex - emptyLeading + 1;
              if (day < 1 || day > daysCount) {
                return const Expanded(child: SizedBox(height: 44));
              }
              final isBooked = bookedDays.contains(day);
              final isBlocked = blockedDays.contains(day);
              final isSelected = selectedDay == day;

              final bgColor = isBlocked
                  ? AppColors.primaryDark
                  : isBooked
                      ? AppColors.lavenderSoft
                      : isSelected
                          ? AppColors.mintSoft
                          : AppColors.surface;
              final numColor =
                  isBlocked ? AppColors.surface : AppColors.textPrimary;
              final subText = isBlocked
                  ? 'Blocked'
                  : isBooked
                      ? 'Booked'
                      : null;
              final subColor =
                  isBlocked ? AppColors.surface : AppColors.lavenderDeep;

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: GestureDetector(
                    onTap: () => onTapDay(day),
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(8),
                        border: (!isBooked && !isBlocked)
                            ? Border.all(
                                color: isSelected
                                    ? AppColors.mintDeep
                                    : AppColors.border,
                                width: 1,
                              )
                            : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$day',
                            style: AppTextStyles.bodyMedium.copyWith(
                              fontSize: 13,
                              color: numColor,
                              height: 1.1,
                            ),
                          ),
                          if (subText != null)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 2),
                                child: Text(
                                  subText,
                                  maxLines: 1,
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 8.5,
                                    color: subColor,
                                    height: 1.1,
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
            }),
          ),
        );
      }),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    this.borderColor,
  });

  final Color color;
  final String label;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: borderColor == null
                ? null
                : Border.all(color: borderColor!, width: 1),
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: AppTextStyles.caption),
      ],
    );
  }
}
