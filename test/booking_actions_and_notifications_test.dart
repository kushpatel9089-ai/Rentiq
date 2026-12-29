import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/widgets/notification_tile.dart';
import 'package:rentiq/features/account/domain/account_models.dart';
import 'package:rentiq/features/booking/domain/booking_actions.dart';

void main() {
  group('resolveBookingActions status matrix', () {
    test('confirmed & quality_check show map, Track, Cancel, and provider phone', () {
      for (final stage in ['confirmed', 'qr_verified', 'pending_handover']) {
        final a = resolveBookingActions(rawStage: stage);
        expect(a.showMap, isTrue);
        expect(a.showMovingMarker, isFalse);
        expect(a.showTrack, isTrue);
        expect(a.showCancel, isTrue);
        expect(a.showReturn, isFalse);
        expect(a.showProviderPhone, isTrue);
        expect(a.showRenterPhone, isTrue);
      }
    });

    test('requested hides renter phone from provider until confirmed', () {
      final a = resolveBookingActions(rawStage: 'requested');
      expect(a.showMap, isTrue);
      expect(a.showCancel, isTrue);
      expect(a.showProviderPhone, isTrue);
      expect(a.showRenterPhone, isFalse);
    });

    test('out_for_delivery respects cancel cutoff toggle', () {
      final allowed = resolveBookingActions(rawStage: 'out_for_delivery', allowCancelAtOutForDelivery: true);
      expect(allowed.showMap, isTrue);
      expect(allowed.showCancel, isTrue);

      final blocked = resolveBookingActions(rawStage: 'out_for_delivery', allowCancelAtOutForDelivery: false);
      expect(blocked.showCancel, isFalse);
    });

    test('delivered/in_use/overdue hide map and show Return + Extend + Track (no Cancel)', () {
      for (final stage in ['in_use', 'delivered', 'overdue']) {
        final a = resolveBookingActions(rawStage: stage);
        expect(a.showMap, isFalse);
        expect(a.showTrack, isTrue);
        expect(a.showCancel, isFalse);
        expect(a.showReturn, isTrue);
        expect(a.showExtend, isTrue);
      }
    });

    test('return_requested/pickup_scheduled/picked_up hide map; pickup_started shows only for provider_pickup', () {
      for (final stage in ['return_requested', 'pickup_scheduled', 'picked_up', 'return_inspection']) {
        final a = resolveBookingActions(rawStage: stage);
        expect(a.showMap, isFalse);
        expect(a.showMovingMarker, isFalse);
        expect(a.showTrackReturn, isTrue);
      }

      final providerPickup = resolveBookingActions(rawStage: 'pickup_started', returnMode: 'provider_pickup');
      expect(providerPickup.showMap, isTrue);
      expect(providerPickup.showMovingMarker, isTrue);

      final selfHandover = resolveBookingActions(rawStage: 'pickup_started', returnMode: 'self_handover');
      expect(selfHandover.showMap, isFalse);
      expect(selfHandover.showMovingMarker, isFalse);
    });

    test('returned/completed hide map and phone numbers, show invoice/rate/rent again', () {
      final a = resolveBookingActions(rawStage: 'completed', hasReviewed: false);
      expect(a.showMap, isFalse);
      expect(a.showProviderPhone, isFalse);
      expect(a.showRenterPhone, isFalse);
      expect(a.showInvoice, isTrue);
      expect(a.showRate, isTrue);
      expect(a.showRentAgain, isTrue);
    });

    test('cancelled hides map, phones, and all order action buttons', () {
      final a = resolveBookingActions(rawStage: 'cancelled');
      expect(a.showMap, isFalse);
      expect(a.showTrack, isFalse);
      expect(a.showCancel, isFalse);
      expect(a.showReturn, isFalse);
      expect(a.showProviderPhone, isFalse);
      expect(a.showRenterPhone, isFalse);
    });
  });

  group('computeReturnAdjustmentClient', () {
    test('calculates 50% daily-rate late fee with zero early-return refund', () {
      final early = computeReturnAdjustmentClient(
        rentalEndDate: DateTime(2026, 1, 8),
        returnDate: DateTime(2026, 1, 5),
        dailyRate: 200,
      );
      expect(early.isEarly, isTrue);
      expect(early.lateDays, 0);
      expect(early.earlyRefundAmount, 0);
      expect(early.lateFeeAmount, 0);

      final onTime = computeReturnAdjustmentClient(
        rentalEndDate: DateTime(2026, 1, 8),
        returnDate: DateTime(2026, 1, 8),
        dailyRate: 200,
      );
      expect(onTime.lateDays, 0);
      expect(onTime.lateFeeAmount, 0);

      final late = computeReturnAdjustmentClient(
        rentalEndDate: DateTime(2026, 1, 8),
        returnDate: DateTime(2026, 1, 10),
        dailyRate: 200,
      );
      expect(late.isLate, isTrue);
      expect(late.lateDays, 2);
      expect(late.lateFeeAmount, 200);
      expect(late.earlyRefundAmount, 0);
    });
  });

  testWidgets('NotificationTile renders strictly read-only with no InkWell when onTap is null',
      (tester) async {
    const notif = AppNotification(
      id: 'n1',
      title: 'Order Confirmed',
      subtitle: 'Your order is being prepared.',
      timeLabel: '2m ago',
      category: NotificationCategory.booking,
      isRead: false,
      isToday: true,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: NotificationTile(notification: notif),
        ),
      ),
    );
    expect(find.text('Order Confirmed'), findsOneWidget);
    expect(find.byType(InkWell), findsNothing);
  });
}
