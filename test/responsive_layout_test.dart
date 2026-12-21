import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/theme/app_theme.dart';
import 'package:rentiq/features/account/presentation/screens/about_rentiq_screen.dart';
import 'package:rentiq/features/account/presentation/screens/help_support_screen.dart';
import 'package:rentiq/features/account/presentation/screens/manage_addresses_screen.dart';
import 'package:rentiq/features/account/presentation/screens/notifications_screen.dart';
import 'package:rentiq/features/account/presentation/screens/profile_settings_screen.dart';
import 'package:rentiq/features/auth/domain/auth_state.dart';
import 'package:rentiq/features/auth/presentation/screens/login_screen.dart';
import 'package:rentiq/features/auth/presentation/screens/otp_screen.dart';
import 'package:rentiq/features/auth/presentation/screens/splash_screen.dart';
import 'package:rentiq/features/onboarding/onboarding_screen.dart';
import 'package:rentiq/features/booking/presentation/providers/booking_provider.dart';
import 'package:rentiq/features/profile/models/provider_profile.dart';
import 'package:rentiq/features/profile/providers/profile_provider.dart';
import 'package:rentiq/features/booking/presentation/screens/booking_checkout_screen.dart';
import 'package:rentiq/features/booking/presentation/screens/invoice_screen.dart';
import 'package:rentiq/features/booking/presentation/screens/my_rentals_screen.dart';
import 'package:rentiq/features/booking/presentation/screens/payment_screen.dart';
import 'package:rentiq/features/booking/presentation/screens/rental_duration_screen.dart';
import 'package:rentiq/features/booking/presentation/screens/rental_history_screen.dart';
import 'package:rentiq/features/catalog/presentation/screens/categories_screen.dart';
import 'package:rentiq/features/catalog/presentation/screens/home_screen.dart';
import 'package:rentiq/features/catalog/presentation/screens/product_details_screen.dart';
import 'package:rentiq/features/catalog/presentation/screens/search_filter_screen.dart';
import 'package:rentiq/features/catalog/presentation/screens/wishlist_screen.dart';
import 'package:rentiq/features/chat/presentation/screens/chat_detail_screen.dart';
import 'package:rentiq/features/chat/presentation/screens/chat_list_screen.dart';
import 'package:rentiq/features/dashboard/presentation/provider_dashboard_screen.dart';
import 'package:rentiq/features/earnings/presentation/analytics_insights_screen.dart';
import 'package:rentiq/features/earnings/presentation/earnings_wallet_screen.dart';
import 'package:rentiq/features/earnings/presentation/withdraw_funds_screen.dart';
import 'package:rentiq/features/listings/presentation/add_product_screen.dart';
import 'package:rentiq/features/listings/presentation/availability_calendar_screen.dart';
import 'package:rentiq/features/listings/presentation/my_listings_screen.dart';
import 'package:rentiq/features/messages/presentation/renter_messages_screen.dart';
import 'package:rentiq/features/notifications/presentation/provider_notifications_screen.dart';
import 'package:rentiq/features/orders/presentation/order_management_screen.dart';
import 'package:rentiq/features/orders/presentation/rental_requests_screen.dart';
import 'package:rentiq/features/profile/presentation/provider_profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final interFile = File('assets/fonts/Inter.ttf');
    if (interFile.existsSync()) {
      final loader = FontLoader('Inter')
        ..addFont(
          Future.value(ByteData.sublistView(interFile.readAsBytesSync())),
        );
      await loader.load();
    }
  });

  final tinyPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );

  testWidgets('Home carousel, wishlist toggle, and Categories filter work cleanly', (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        ...buildTestOverrides(),
        profileProvider.overrideWith(_BankReadyProfileNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Rent Pro Laptops'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 3100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Sony Mirrorless'), findsWidgets);

    // Add to wishlist on ProductDetailsScreen -> red heart + SnackBar
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ProductDetailsScreen(productId: 'prod_macbook'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.favorite_border_rounded));
    await tester.pump();
    expect(find.text('Added to wishlist'), findsOneWidget);

    // Categories left rail + 2-col tinted cards + filter sheet
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const CategoriesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Categories'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Filter Rentals'), findsOneWidget);
  });

  test('Invoice PDF builder generates valid %PDF document from live invoice', () async {
    final container = ProviderContainer(
      overrides: [
        ...buildTestOverrides(),
        profileProvider.overrideWith(_BankReadyProfileNotifier.new),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(bookingsProvider, (_, _) {});
    addTearDown(sub.close);

    final bookings = await container.read(bookingsProvider.future);
    final invoice = await container.read(bookingInvoiceProvider('RLX-8492').future);
    final pdfBytes = await RentalInvoicePdfBuilder.build(
      booking: bookings.first,
      customerName: 'Test Renter',
      serverInvoice: invoice,
    );
    expect(pdfBytes.length, greaterThan(200));
    expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
  });

  testWidgets('WithdrawFundsScreen & AddProductScreen enforce validation with live fakes', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        ...buildTestOverrides(),
        profileProvider.overrideWith(_BankReadyProfileNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const WithdrawFundsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), '250');
    await tester.tap(find.text('Withdraw'));
    await tester.pump();
    expect(find.textContaining('Minimum withdrawal amount'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '2000');
    await tester.tap(find.text('Withdraw'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm Withdrawal'), findsOneWidget);
    await tester.tap(find.text('Confirm Withdraw'));
    await tester.pumpAndSettle();
    expect(find.text('Withdrawal Initiated!'), findsOneWidget);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: AddProductScreen(
            key: const ValueKey('add-with-photos'),
            initialPhotos: <Uint8List>[tinyPng],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cover'), findsOneWidget);
  });

  testWidgets('Empty database state renders graceful empty views with zero crash', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final emptyScreens = [
      const HomeScreen(),
      const MyRentalsScreen(),
      const RentalHistoryScreen(),
      const NotificationsScreen(),
      const ChatListScreen(),
      const ProviderDashboardScreen(),
      const AvailabilityCalendarScreen(),
    ];
    for (final widget in emptyScreens) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(emptyDatabase: true),
          child: MaterialApp(theme: AppTheme.light, home: widget),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'Multi-viewport & 1.3x font scale sweep passes with zero overflow on Phone Small, Normal, and Tablet',
    (tester) async {
      SharedPreferences.setMockInitialValues({'onboarding_completed': true});

      final scenarios = <({String name, Widget widget})>[
        (name: 'SplashScreen', widget: const SplashScreen()),
        (name: 'OnboardingScreen', widget: const OnboardingScreen()),
        (name: 'LoginScreen', widget: const LoginScreen()),
        (
          name: 'OtpScreen',
          widget: const OtpScreen(
            args: OtpRouteArgs(email: 'test@rentiq.in', role: UserRole.user),
          ),
        ),
        (name: 'HomeScreen', widget: const HomeScreen()),
        (name: 'CategoriesScreen', widget: const CategoriesScreen()),
        (name: 'SearchFilterScreen', widget: const SearchFilterScreen()),
        (
          name: 'ProductDetailsScreen',
          widget: const ProductDetailsScreen(productId: 'prod_macbook'),
        ),
        (
          name: 'RentalDurationScreen',
          widget: const RentalDurationScreen(productId: 'prod_macbook'),
        ),
        (name: 'BookingCheckoutScreen', widget: const BookingCheckoutScreen()),
        (name: 'PaymentScreen', widget: const PaymentScreen()),
        (name: 'MyRentalsScreen', widget: const MyRentalsScreen()),
        (name: 'NotificationsScreen', widget: const NotificationsScreen()),
        (name: 'ProfileSettingsScreen', widget: const ProfileSettingsScreen()),
        (name: 'AboutRentiqScreen', widget: const AboutRentiqScreen()),
        (name: 'WishlistScreen', widget: const WishlistScreen()),
        (name: 'ManageAddressesScreen', widget: const ManageAddressesScreen()),
        (name: 'HelpSupportScreen', widget: const HelpSupportScreen()),
        (name: 'ChatListScreen', widget: const ChatListScreen()),
        (
          name: 'ChatDetailScreen',
          widget: const ChatDetailScreen(conversationId: 'chat_1'),
        ),
        (name: 'ProviderDashboardScreen', widget: const ProviderDashboardScreen()),
        (name: 'MyListingsScreen', widget: const MyListingsScreen()),
        (name: 'RentalRequestsScreen', widget: const RentalRequestsScreen()),
        (name: 'OrderManagementScreen', widget: const OrderManagementScreen()),
        (name: 'EarningsWalletScreen', widget: const EarningsWalletScreen()),
        (name: 'RenterMessagesScreen', widget: const RenterMessagesScreen()),
        (name: 'ProviderProfileScreen', widget: const ProviderProfileScreen()),
        (name: 'AddProductScreen', widget: const AddProductScreen()),
        (name: 'WithdrawFundsScreen', widget: const WithdrawFundsScreen()),
        (
          name: 'ProviderNotificationsScreen',
          widget: const ProviderNotificationsScreen(),
        ),
        (name: 'AnalyticsInsightsScreen', widget: const AnalyticsInsightsScreen()),
        (name: 'AvailabilityCalendarScreen', widget: const AvailabilityCalendarScreen()),
      ];

      final viewports = <({Size size, double scale, String label})>[
        (size: const Size(320, 568), scale: 1.3, label: 'SmallPhone_320x568_1.3x'),
        (size: const Size(360, 720), scale: 1.0, label: 'NarrowPhone_360x720'),
        (size: const Size(390, 844), scale: 1.0, label: 'NormalPhone_390x844'),
        (size: const Size(800, 1280), scale: 1.0, label: 'Tablet_800x1280'),
      ];

      for (final vp in viewports) {
        for (final s in scenarios) {
          tester.view.physicalSize =
              Size(vp.size.width * 2, vp.size.height * 2);
          tester.view.devicePixelRatio = 2.0;
          tester.platformDispatcher.textScaleFactorTestValue = vp.scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(
            tester.platformDispatcher.clearTextScaleFactorTestValue,
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: buildTestOverrides(),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: AppTheme.light,
                home: s.widget,
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 50));
          await tester.pump(const Duration(milliseconds: 300));
          expect(
            tester.takeException(),
            isNull,
            reason: '${s.name} failed on ${vp.label}',
          );
        }
      }
    },
  );
}

class _BankReadyProfileNotifier extends ProfileNotifier {
  @override
  ProviderProfile build() => const ProviderProfile(
        id: 'PRV-001',
        businessName: 'Apex Rentals',
        ownerName: 'Aarav Shah',
        bankName: 'HDFC Bank',
        accountHolderName: 'Aarav Shah',
        accountNumberMasked: '•••• 1234',
        ifscCode: 'HDFC0001234',
        upiId: 'aarav@okhdfcbank',
      );
}
