import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/order_summary_card.dart';
import '../../../../core/widgets/primary_pill_button.dart';
import '../../../../core/widgets/segmented_pill_toggle.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../routes.dart';
import '../../../catalog/domain/product.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../providers/booking_provider.dart';

/// Screen 09: Rental Duration with single-date & range calendar + two-way DD/MM/YYYY inputs.
class RentalDurationScreen extends ConsumerStatefulWidget {
  const RentalDurationScreen({
    super.key,
    required this.productId,
    this.initialPlan,
  });

  final String productId;
  final RentalPlanType? initialPlan;

  @override
  ConsumerState<RentalDurationScreen> createState() =>
      _RentalDurationScreenState();
}

class _RentalDurationScreenState extends ConsumerState<RentalDurationScreen> {
  final TextEditingController _startCtrl = TextEditingController();
  final TextEditingController _endCtrl = TextEditingController();
  late DateTime _visibleMonth;
  bool _initialized = false;
  bool _syncingFromModel = false;
  bool _pickingStartDate = false;
  String? _dateError;

  static final DateFormat _inputFmt = DateFormat('dd/MM/yyyy');

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _visibleMonth = DateTime(now.year, now.month, 1);
  }

  @override
  void didUpdateWidget(covariant RentalDurationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.productId != widget.productId ||
        oldWidget.initialPlan != widget.initialPlan) {
      _initialized = false;
    }
  }

  @override
  void dispose() {
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  void _syncControllersFromDraft(BookingDraft draft) {
    _syncingFromModel = true;
    final nextStart =
        draft.startDate != null ? _inputFmt.format(draft.startDate!) : '';
    final nextEnd = draft.endDate != null
        ? _inputFmt.format(draft.endDate!)
        : '';
    if (_startCtrl.text != nextStart) {
      _startCtrl.text = nextStart;
    }
    if (_endCtrl.text != nextEnd) {
      _endCtrl.text = nextEnd;
    }
    _syncingFromModel = false;
  }

  void _ensureDraftInitialized(Product product) {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(bookingDraftProvider.notifier)
          .initForProduct(product, plan: widget.initialPlan);
      final updated = ref.read(bookingDraftProvider);
      if (updated.startDate != null) {
        setState(() {
          _visibleMonth =
              DateTime(updated.startDate!.year, updated.startDate!.month, 1);
          _syncControllersFromDraft(updated);
        });
      }
    });
  }

  DateTime? _parseStrictDdMmYyyy(String raw) {
    final trimmed = raw.trim();
    if (!RegExp(r'^\d{2}/\d{2}/\d{4}$').hasMatch(trimmed)) {
      return null;
    }
    final parts = trimmed.split('/');
    final day = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final year = int.tryParse(parts[2]);
    if (day == null || month == null || year == null) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final candidate = DateTime(year, month, day);
    if (candidate.year != year ||
        candidate.month != month ||
        candidate.day != day) {
      return null;
    }
    return candidate;
  }

  void _onDateTextChanged({required bool startChanged}) {
    if (_syncingFromModel) return;
    final startRaw = _startCtrl.text.trim();
    final endRaw = _endCtrl.text.trim();
    final notifier = ref.read(bookingDraftProvider.notifier);

    if (startRaw.isEmpty && endRaw.isEmpty) {
      notifier.clearDates();
      setState(() => _dateError = 'Please select or enter rental dates.');
      return;
    }

    final parsedStart = _parseStrictDdMmYyyy(startRaw);
    if (parsedStart == null) {
      setState(() => _dateError = 'Enter Start Date as DD/MM/YYYY.');
      return;
    }

    DateTime? parsedEnd;
    if (endRaw.isNotEmpty) {
      parsedEnd = _parseStrictDdMmYyyy(endRaw);
      if (parsedEnd == null) {
        setState(() => _dateError = 'Enter End Date as DD/MM/YYYY.');
        return;
      }
    }

    final prevEnd = parsedEnd;
    final error = notifier.setTypedDates(
      start: parsedStart,
      end: parsedEnd,
      autoAdjustEndOnStartMove: startChanged,
    );
    final updated = ref.read(bookingDraftProvider);
    final adjustedEnd = updated.endDate;
    final didAutoAdjust = startChanged &&
        error == null &&
        adjustedEnd != null &&
        (prevEnd == null ||
            prevEnd.year != adjustedEnd.year ||
            prevEnd.month != adjustedEnd.month ||
            prevEnd.day != adjustedEnd.day);
    setState(() {
      _dateError = error;
      if (error == null) {
        _visibleMonth = DateTime(parsedStart.year, parsedStart.month, 1);
        _syncControllersFromDraft(updated);
        if (didAutoAdjust) {
          _pickingStartDate = false;
        }
      }
    });
    if (didAutoAdjust && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'End date adjusted to ${_inputFmt.format(adjustedEnd)} (minimum 1 day).',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final productAsync = ref.watch(productByIdProvider(widget.productId));
    final draft = ref.watch(bookingDraftProvider);
    final notifier = ref.read(bookingDraftProvider.notifier);

    return productAsync.when(
      data: (product) {
        if (product == null) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: Column(
                children: [
                  AppHeaderBar(
                    title: 'Rental Duration',
                    onBack: () => context.canPop()
                        ? context.pop()
                        : context.go(AppRoutes.home),
                  ),
                  const Expanded(
                    child: EmptyStateView(
                      icon: Icons.event_busy_outlined,
                      title: 'Listing not available',
                      subtitle: 'This item could not be found.',
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        _ensureDraftInitialized(product);

        final activeProduct = draft.product ?? product;
        final unitPrice = activeProduct.priceForPlan(draft.planType);
        final unitName = activeProduct.unitForPlan(draft.planType);
        final monthFmt = DateFormat('MMMM yyyy');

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
                      title: 'Rental Duration',
                      onBack: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(AppRoutes.home);
                        }
                      },
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenHorizontal,
                          4,
                          AppSpacing.screenHorizontal,
                          12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            OrderSummaryCard(
                              imageAsset: activeProduct.imageAsset,
                              padding: const EdgeInsets.all(12),
                              details: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    activeProduct.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.cardTitle().copyWith(
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  RichText(
                                    text: TextSpan(
                                      text: CurrencyFormatter.format(unitPrice),
                                      style: AppTypography.cardTitle().copyWith(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      children: [
                                        TextSpan(
                                          text: ' / $unitName',
                                          style: AppTypography.bodySmall(
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.star_rounded,
                                        size: 14,
                                        color: AppColors.starGold,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        activeProduct.rating.toStringAsFixed(1),
                                        style: AppTypography.caption(
                                          color: AppColors.textPrimary,
                                        ).copyWith(fontWeight: FontWeight.w600),
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          '(${activeProduct.reviewCountLabel})',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.caption(
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            SegmentedPillToggle(
                              options: const ['Days', 'Week', 'Month'],
                              selectedIndex: draft.planType.index,
                              trackColor: AppColors.surfaceTile,
                              height: 40,
                              onChanged: (idx) {
                                final err = notifier
                                    .setPlan(RentalPlanType.values[idx]);
                                final updated = ref.read(bookingDraftProvider);
                                setState(() {
                                  _pickingStartDate = false;
                                  _dateError = err;
                                  _syncControllersFromDraft(updated);
                                });
                              },
                            ),
                            const SizedBox(height: 14),
                            _CalendarRangeGrid(
                              visibleMonth: _visibleMonth,
                              monthTitle: monthFmt.format(_visibleMonth),
                              startDate: draft.startDate,
                              endDate: draft.effectiveEndDate,
                              pickingEndDate: draft.planType ==
                                      RentalPlanType.days &&
                                  draft.startDate != null &&
                                  (draft.endDate == null || !_pickingStartDate),
                              isPastFn: notifier.isPastDate,
                              isUnavailableFn: notifier.isDateUnavailable,
                              onPrevMonth: () => setState(() {
                                _visibleMonth = DateTime(
                                  _visibleMonth.year,
                                  _visibleMonth.month - 1,
                                  1,
                                );
                              }),
                              onNextMonth: () => setState(() {
                                _visibleMonth = DateTime(
                                  _visibleMonth.year,
                                  _visibleMonth.month + 1,
                                  1,
                                );
                              }),
                              onSelectDate: (date) {
                                final prevEnd = draft.endDate;
                                final err = notifier.selectDate(
                                  date,
                                  editingStart: _pickingStartDate ||
                                      draft.startDate == null,
                                );
                                final updated = ref.read(bookingDraftProvider);
                                setState(() {
                                  _dateError = err;
                                  if (err == null) {
                                    _syncControllersFromDraft(updated);
                                    if (updated.startDate == null) {
                                      _pickingStartDate = true;
                                    } else if (updated.endDate == null) {
                                      _pickingStartDate = false;
                                    } else {
                                      _pickingStartDate = false;
                                    }
                                  }
                                });
                                if (err == null &&
                                    _pickingStartDate == false &&
                                    prevEnd != null &&
                                    updated.endDate != null &&
                                    draft.startDate != null &&
                                    updated.startDate != null &&
                                    updated.startDate!
                                        .isAfter(draft.startDate!) &&
                                    !prevEnd.isAfter(updated.startDate!) &&
                                    mounted) {
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'End date adjusted to ${_inputFmt.format(updated.endDate!)} (minimum 1 day).',
                                        ),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                }
                              },
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: _DateInputTile(
                                    label: 'Start Date',
                                    controller: _startCtrl,
                                    isActive: _pickingStartDate ||
                                        draft.startDate == null,
                                    onTap: () => setState(
                                      () => _pickingStartDate = true,
                                    ),
                                    onChanged: (_) =>
                                        _onDateTextChanged(startChanged: true),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _DateInputTile(
                                    label: 'End Date',
                                    controller: _endCtrl,
                                    isActive: !_pickingStartDate &&
                                        draft.startDate != null,
                                    onTap: () => setState(
                                      () => _pickingStartDate = false,
                                    ),
                                    onChanged: (_) =>
                                        _onDateTextChanged(startChanged: false),
                                  ),
                                ),
                              ],
                            ),
                            if (_dateError != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                _dateError!,
                                style: AppTypography.caption(
                                  color: AppColors.danger,
                                ).copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.borderLight),
                              ),
                              child: Column(
                                children: [
                                  _SummaryRow(
                                    label: draft.durationLabel,
                                    value: CurrencyFormatter.format(
                                      draft.subtotal,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  _SummaryRow(
                                    label: 'Security Deposit',
                                    value: CurrencyFormatter.format(
                                      draft.securityDeposit,
                                    ),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 8),
                                    child: Divider(color: AppColors.border),
                                  ),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Total Price (${draft.totalDays} ${draft.totalDays == 1 ? 'Day' : 'Days'})',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.cardTitle()
                                              .copyWith(fontSize: 13.5),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        CurrencyFormatter.format(
                                          draft.totalPayable,
                                        ),
                                        style:
                                            AppTypography.cardTitle().copyWith(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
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
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenHorizontal,
                        8,
                        AppSpacing.screenHorizontal,
                        16,
                      ),
                      child: PrimaryPillButton(
                        label: 'Continue to Checkout',
                        showTrailingArrow: true,
                        onPressed: (!draft.hasDates ||
                                draft.totalDays < 1 ||
                                _dateError != null)
                            ? () {
                                setState(() {
                                  _dateError ??=
                                      'Minimum rental is 1 day. End date must be at least 1 day after start date.';
                                });
                              }
                            : () {
                                if (draft.product == null) {
                                  notifier.initForProduct(activeProduct);
                                }
                                context.push(AppRoutes.checkout);
                              },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, st) => const Scaffold(
        body: Center(child: Text('Unable to load duration planner')),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySmall(
              color: AppColors.textSecondary,
            ).copyWith(fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: AppTypography.cardTitle().copyWith(fontSize: 13.5),
        ),
      ],
    );
  }
}

class _CalendarRangeGrid extends StatelessWidget {
  const _CalendarRangeGrid({
    required this.visibleMonth,
    required this.monthTitle,
    required this.startDate,
    required this.endDate,
    required this.pickingEndDate,
    required this.isPastFn,
    required this.isUnavailableFn,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onSelectDate,
  });

  final DateTime visibleMonth;
  final String monthTitle;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool pickingEndDate;
  final bool Function(DateTime) isPastFn;
  final bool Function(DateTime) isUnavailableFn;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<DateTime> onSelectDate;

  static const _weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  Widget build(BuildContext context) {
    final firstDay = DateTime(visibleMonth.year, visibleMonth.month, 1);
    final daysInMonth =
        DateTime(visibleMonth.year, visibleMonth.month + 1, 0).day;
    final leadingEmpty = firstDay.weekday % 7;
    final totalCells = leadingEmpty + daysInMonth;
    final rows = (totalCells / 7).ceil();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: onPrevMonth,
                icon: const Icon(
                  Icons.chevron_left_rounded,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: EdgeInsets.zero,
              ),
              Expanded(
                child: Text(
                  monthTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTypography.cardTitle().copyWith(fontSize: 15),
                ),
              ),
              IconButton(
                onPressed: onNextMonth,
                icon: const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: _weekdays
              .map(
                (day) => Expanded(
                  child: Center(
                    child: Text(
                      day,
                      style: AppTypography.caption(
                        color: AppColors.textMuted,
                      ).copyWith(fontSize: 11.5),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 8),
        Column(
          children: List.generate(rows, (row) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: List.generate(7, (col) {
                  final index = row * 7 + col;
                  final dayNum = index - leadingEmpty + 1;
                  if (dayNum < 1 || dayNum > daysInMonth) {
                    return const Expanded(child: SizedBox(height: 34));
                  }

                  final date = DateTime(
                    visibleMonth.year,
                    visibleMonth.month,
                    dayNum,
                  );
                  final isPast = isPastFn(date);
                  final isUnavailable = isUnavailableFn(date);
                  final isStart =
                      startDate != null && _sameDay(date, startDate!);
                  final isEnd = endDate != null && _sameDay(date, endDate!);
                  final isDisabledForEnd = pickingEndDate &&
                      endDate == null &&
                      startDate != null &&
                      !date.isAfter(startDate!);
                  final isDisabled = isPast || isUnavailable || isDisabledForEnd;
                  final inRange = startDate != null &&
                      endDate != null &&
                      !date.isBefore(startDate!) &&
                      !date.isAfter(endDate!);

                  final roundLeft = isStart || col == 0 || dayNum == 1;
                  final roundRight =
                      isEnd || col == 6 || dayNum == daysInMonth;

                  final bgColor = inRange
                      ? (isStart || isEnd
                          ? AppColors.primaryDark
                          : AppColors.mintCalendarRange)
                      : (isStart && endDate == null)
                          ? AppColors.primaryDark
                          : (isUnavailable
                              ? AppColors.lavenderSoft
                              : AppColors.transparent);

                  final textColor = (isStart || isEnd)
                      ? AppColors.textOnDark
                      : isDisabled
                          ? AppColors.textMuted
                          : AppColors.textPrimary;

                  return Expanded(
                    child: GestureDetector(
                      onTap: () => onSelectDate(date),
                      child: Container(
                        height: 36,
                        decoration: BoxDecoration(
                          color: bgColor,
                          borderRadius: BorderRadius.horizontal(
                            left: roundLeft
                                ? const Radius.circular(8)
                                : Radius.zero,
                            right: roundRight
                                ? const Radius.circular(8)
                                : Radius.zero,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '$dayNum',
                          style: AppTypography.bodySmall(
                            color: textColor,
                          ).copyWith(
                            fontSize: 13,
                            decoration: isUnavailable
                                ? TextDecoration.lineThrough
                                : null,
                            fontWeight: (inRange || isStart)
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            );
          }),
        ),
      ],
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _DateInputTile extends StatelessWidget {
  const _DateInputTile({
    required this.label,
    required this.controller,
    required this.onChanged,
    this.isActive = false,
    this.onTap,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool isActive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive ? AppColors.primaryBlue : AppColors.borderLight,
          width: isActive ? 1.4 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.caption(color: AppColors.textSecondary)
                .copyWith(fontSize: 11.5),
          ),
          TextField(
            controller: controller,
            onTap: onTap,
            onChanged: onChanged,
            keyboardType: TextInputType.datetime,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9/]')),
              LengthLimitingTextInputFormatter(10),
            ],
            style: AppTypography.cardTitle().copyWith(fontSize: 13.5),
            decoration: InputDecoration(
              hintText: 'DD/MM/YYYY',
              hintStyle: AppTypography.caption(color: AppColors.textMuted),
              border: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
            ),
          ),
        ],
      ),
    );
  }
}
