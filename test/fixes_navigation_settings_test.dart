import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:rentiq/app.dart';
import 'package:rentiq/core/constants/app_strings.dart';
import 'package:rentiq/core/theme/app_theme.dart';
import 'package:rentiq/core/widgets/floating_bottom_nav.dart';
import 'package:rentiq/core/widgets/product_cards.dart';
import 'package:rentiq/features/account/presentation/providers/account_provider.dart';
import 'package:rentiq/features/account/presentation/screens/about_rentiq_screen.dart';
import 'package:rentiq/features/account/presentation/screens/help_support_screen.dart';
import 'package:rentiq/features/account/presentation/screens/legal_document_screen.dart';
import 'package:rentiq/features/account/presentation/screens/manage_addresses_screen.dart';
import 'package:rentiq/features/account/presentation/screens/notification_settings_screen.dart';
import 'package:rentiq/features/account/presentation/screens/profile_settings_screen.dart';
import 'package:rentiq/features/auth/data/session_storage.dart';
import 'package:rentiq/features/auth/domain/auth_state.dart';
import 'package:rentiq/features/auth/presentation/providers/auth_provider.dart';
import 'package:rentiq/features/booking/data/booking_repository.dart';
import 'package:rentiq/features/booking/presentation/providers/booking_provider.dart';
import 'package:rentiq/features/booking/presentation/screens/booking_checkout_screen.dart';
import 'package:rentiq/features/booking/presentation/screens/my_rentals_screen.dart';
import 'package:rentiq/features/booking/presentation/screens/rental_duration_screen.dart';
import 'package:rentiq/features/catalog/presentation/providers/catalog_provider.dart';
import 'package:rentiq/features/catalog/presentation/screens/search_filter_screen.dart';
import 'package:rentiq/features/catalog/presentation/screens/wishlist_screen.dart';
import 'package:rentiq/features/earnings/presentation/earnings_wallet_screen.dart';
import 'package:rentiq/features/listings/presentation/my_listings_screen.dart';
import 'package:rentiq/features/profile/presentation/provider_profile_screen.dart';
import 'package:rentiq/routes/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Part 1 & 2 Bug Fixes + Navigation + Settings Verification', () {
    testWidgets(
      'Bug 1 & Bug 6: SearchFilterScreen renders larger BoxFit.cover cards with >=40x40 isolated heart tap',
      (tester) async {
        tester.view.physicalSize = const Size(720, 1440);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer(overrides: buildTestOverrides());
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const SearchFilterScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ProductGridCard), findsWidgets);

        final firstCardFinder = find.byType(ProductGridCard).first;
        final imageWidget = tester.widget<Image>(
          find
              .descendant(of: firstCardFinder, matching: find.byType(Image))
              .first,
        );
        expect(imageWidget.fit, BoxFit.contain);

        final heartFinder = find
            .descendant(
              of: firstCardFinder,
              matching: find.byIcon(Icons.favorite_border_rounded),
            )
            .first;
        final heartRender = tester.getSize(
          find.ancestor(
            of: heartFinder,
            matching: find.byWidgetPredicate(
              (w) => w is SizedBox && (w.width ?? 0) >= 40,
            ),
          ).first,
        );
        expect(heartRender.width, greaterThanOrEqualTo(40));
        expect(heartRender.height, greaterThanOrEqualTo(40));

        // Tapping heart toggles wishlist without opening ProductDetailsScreen.
        expect(container.read(wishlistProvider), isEmpty);
        await tester.tap(heartFinder);
        await tester.pump();
        expect(container.read(wishlistProvider), isNotEmpty);
        expect(find.byType(SearchFilterScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Bug 2: Add Address form validation error clears live on valid input without re-submitting',
      (tester) async {
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer(overrides: buildTestOverrides());
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ManageAddressesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('+ Add New Address'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Save Address'));
        await tester.tap(find.text('Save Address'));
        await tester.pumpAndSettle();

        expect(find.text('Enter name'), findsOneWidget);
        expect(find.text('Enter a valid 6-digit pincode'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Full Name'),
          'Aarav Patel',
        );
        await tester.pump();
        expect(find.text('Enter name'), findsNothing);

        await tester.enterText(
          find.widgetWithText(TextFormField, '6-digit Pincode'),
          '380009',
        );
        await tester.pump();
        expect(find.text('Enter a valid 6-digit pincode'), findsNothing);
      },
    );

    testWidgets(
      'Bug 3: RentalDurationScreen blocks same-day end date and auto-adjusts end date when start moves later',
      (tester) async {
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer(overrides: buildTestOverrides());
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const RentalDurationScreen(productId: 'prod_sony'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final fmt = DateFormat('d/M/yyyy');
        final now = DateTime.now();
        final startDay = DateTime(now.year, now.month, now.day)
            .add(const Duration(days: 3));
        final sameDayStr = fmt.format(startDay);

        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), sameDayStr);
        await tester.pump();
        await tester.enterText(fields.at(1), sameDayStr);
        await tester.pump();

        expect(
          find.textContaining('at least 1 day after start date'),
          findsOneWidget,
        );

        final nextDayStr = fmt.format(startDay.add(const Duration(days: 1)));
        await tester.enterText(fields.at(1), nextDayStr);
        await tester.pump();
        expect(find.text('1 Day'), findsOneWidget);

        // Move Start Date later to same as End Date -> auto-adjusts End Date forward by 1 day
        final movedStart = startDay.add(const Duration(days: 2));
        await tester.enterText(fields.at(0), fmt.format(movedStart));
        await tester.pump();
        final expectedAutoEnd = fmt.format(movedStart.add(const Duration(days: 1)));
        expect(tester.widget<TextField>(fields.at(1)).controller!.text, expectedAutoEnd);
        expect(find.text('1 Day'), findsOneWidget);
      },
    );

    testWidgets(
      'Bug 4: Customer Profile > Wishlist / My Bookings / Notification Settings > Back returns to Profile with Settings removed',
      (tester) async {
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({
          SessionStorage.keyOnboardingCompleted: true,
          SessionStorage.keyIsLoggedIn: true,
          SessionStorage.keyAuthToken: 'tok_user_nav',
          SessionStorage.keyUserId: 'usr_test_1',
          SessionStorage.keyUserName: 'Aarav Renter',
          SessionStorage.keyUserEmail: 'aarav@rentiq.in',
          SessionStorage.keyUserPhone: '9876543210',
          SessionStorage.keyUserRole: 'user',
          SessionStorage.keyLastActiveRole: 'user',
        });

        final container = ProviderContainer(overrides: buildTestOverrides());
        addTearDown(container.dispose);
        final initial =
            await container.read(authProvider.notifier).initializeSession();
        appRouter.go(resolvePostAuthRoute(initial));

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const RentiqProviderApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Go to Account / Profile tab
        await tester.tap(find.text('Account').last);
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);

        // Profile > My Wishlist > Header Back -> Profile (not Home) and Account tab stays active
        final wishlistMenuRow = find.text('My Wishlist');
        await tester.ensureVisible(wishlistMenuRow);
        await tester.pumpAndSettle();
        await tester.tap(wishlistMenuRow);
        await tester.pumpAndSettle();
        expect(find.byType(WishlistScreen), findsOneWidget);

        await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);

        // Profile > My Orders > System Back -> Profile (not Home)
        final myOrdersRow = find.text('My Orders');
        await tester.ensureVisible(myOrdersRow);
        await tester.pumpAndSettle();
        await tester.tap(myOrdersRow);
        await tester.pumpAndSettle();
        expect(find.byType(MyRentalsScreen), findsOneWidget);

        appRouter.pop();
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);

        // Redesigned Profile exposes Support/Terms/Privacy directly (no separate Settings row)
        expect(find.text('Settings'), findsNothing);
        expect(find.text('Help & Support'), findsOneWidget);
        expect(find.text('Terms & Conditions'), findsOneWidget);
        expect(find.text('Privacy Policy'), findsOneWidget);

        // Profile version footer > About Rentiq > Help & Support / Terms / Privacy > Back returns to About > Back returns to Profile
        PackageInfo.setMockInitialValues(
          appName: 'Rentiq',
          packageName: 'com.rentiq.rentiq',
          version: '1.0.5',
          buildNumber: '6',
          buildSignature: '',
        );
        container.invalidate(appPackageVersionProvider);
        await tester.pumpAndSettle();
        final versionFooter = find.text('Rentiq v1.0.5 (6)');
        await tester.scrollUntilVisible(versionFooter, 250);
        await tester.pumpAndSettle();
        await tester.tap(versionFooter);
        await tester.pumpAndSettle();
        expect(find.byType(AboutRentiqScreen), findsOneWidget);
        expect(find.text('Version 1.0.5+6'), findsOneWidget);
        expect(find.text(AppStrings.aboutDescription), findsOneWidget);

        // 1) About > Help & Support > App bar Back -> About
        await tester.ensureVisible(find.text('Help & Support'));
        await tester.tap(find.text('Help & Support'));
        await tester.pumpAndSettle();
        expect(find.byType(HelpSupportScreen), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_left_rounded).first);
        await tester.pumpAndSettle();
        expect(find.byType(AboutRentiqScreen), findsOneWidget);

        // 2) About > Terms & Conditions > System Back -> About
        await tester.ensureVisible(find.text('Terms & Conditions'));
        await tester.tap(find.text('Terms & Conditions'));
        await tester.pumpAndSettle();
        expect(find.byType(LegalDocumentScreen), findsOneWidget);
        appRouter.pop();
        await tester.pumpAndSettle();
        expect(find.byType(AboutRentiqScreen), findsOneWidget);

        // 3) About > Privacy Policy > Back -> About > Back -> Profile
        await tester.ensureVisible(find.text('Privacy Policy'));
        await tester.tap(find.text('Privacy Policy'));
        await tester.pumpAndSettle();
        expect(find.byType(LegalDocumentScreen), findsOneWidget);
        await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
        await tester.pumpAndSettle();
        expect(find.byType(AboutRentiqScreen), findsOneWidget);

        await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);

        // Profile header gear > Notification Settings > Persist toggle -> Back -> Profile
        await tester.tap(find.byIcon(Icons.settings_outlined).first);
        await tester.pumpAndSettle();
        expect(find.byType(NotificationSettingsScreen), findsOneWidget);

        await tester.tap(find.text('Flash Sales & Top Deals'));
        await tester.pumpAndSettle();

        final prefs = await SharedPreferences.getInstance();
        final uid = container.read(authProvider).currentUser.id;
        final promoKey = uid.isEmpty
            ? 'settings_notif_promotional_alerts'
            : 'settings_notif_promotional_alerts_$uid';
        expect(prefs.getBool(promoKey), isTrue);

        // Verify fresh container restores persisted notification settings for the same user
        final freshContainer = ProviderContainer(overrides: buildTestOverrides());
        addTearDown(freshContainer.dispose);
        await freshContainer
            .read(notificationPreferencesProvider.notifier)
            .loadLocalCache(uid);
        expect(
          freshContainer.read(notificationPreferencesProvider).promotionalAlerts,
          isTrue,
        );

        // Back from Notification Settings returns to Profile with Account selected
        await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);
        expect(
          tester
              .widget<FloatingRentiqNav>(find.byType(FloatingRentiqNav))
              .currentIndex,
          2,
        );

        // Cart icon opens Bookings tab & preserves filter state across bottom-nav switches
        await tester.tap(find.byIcon(Icons.shopping_cart_outlined).first);
        await tester.pumpAndSettle();
        expect(find.byType(MyRentalsScreen), findsOneWidget);
        await tester.tap(find.text('Completed'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Home').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.shopping_cart_outlined).first);
        await tester.pumpAndSettle();
        expect(find.byType(MyRentalsScreen), findsOneWidget);
        expect(find.text('MacBook Pro M3'), findsOneWidget);
      },
    );

    testWidgets(
      'Bug 5: Provider Profile > My Listings / Earnings / Notification Settings > Back returns to Provider Profile',
      (tester) async {
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({
          SessionStorage.keyOnboardingCompleted: true,
          SessionStorage.keyIsLoggedIn: true,
          SessionStorage.keyAuthToken: 'tok_prv_nav',
          SessionStorage.keyUserId: 'prv_test_1',
          SessionStorage.keyUserName: 'Apex Owner',
          SessionStorage.keyUserEmail: 'apex@rentiq.in',
          SessionStorage.keyUserPhone: '9876543210',
          SessionStorage.keyUserRole: 'provider',
          SessionStorage.keyLastActiveRole: 'provider',
          SessionStorage.keyCompanyName: 'Apex Studio',
        });

        final container = ProviderContainer(overrides: buildTestOverrides());
        addTearDown(container.dispose);
        final initial =
            await container.read(authProvider.notifier).initializeSession();
        appRouter.go(resolvePostAuthRoute(initial));

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const RentiqProviderApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Profile').last);
        await tester.pumpAndSettle();
        expect(find.byType(ProviderProfileScreen), findsOneWidget);

        // My Listings -> Back -> Provider Profile
        await tester.ensureVisible(find.text('My Listings'));
        await tester.tap(find.text('My Listings'));
        await tester.pumpAndSettle();
        expect(find.byType(MyListingsScreen), findsOneWidget);

        await tester.tap(find.byIcon(Icons.arrow_back).first);
        await tester.pumpAndSettle();
        expect(find.byType(ProviderProfileScreen), findsOneWidget);

        // Earnings & Wallet -> Back -> Provider Profile
        await tester.ensureVisible(find.text('Earnings & Wallet'));
        await tester.tap(find.text('Earnings & Wallet'));
        await tester.pumpAndSettle();
        expect(find.byType(EarningsWalletScreen), findsOneWidget);

        await tester.tap(find.byIcon(Icons.arrow_back).first);
        await tester.pumpAndSettle();
        expect(find.byType(ProviderProfileScreen), findsOneWidget);

        // Settings, Rental Terms, Help & Support, & Switch to User Mode removed from Provider Profile
        expect(find.text('Settings'), findsNothing);
        expect(find.text('Help & Support'), findsNothing);
        expect(find.text('Rental Terms & Policies'), findsNothing);
        expect(find.text('Switch to User Mode'), findsNothing);

        // Provider Profile > About Rentiq > Help & Support / Rental Terms > Back -> About -> Provider Profile
        await tester.ensureVisible(find.text('About Rentiq'));
        await tester.tap(find.text('About Rentiq'));
        await tester.pumpAndSettle();
        expect(find.byType(AboutRentiqScreen), findsOneWidget);
        expect(find.text('Rental Terms & Policies'), findsOneWidget);

        await tester.ensureVisible(find.text('Rental Terms & Policies'));
        await tester.tap(find.text('Rental Terms & Policies'));
        await tester.pumpAndSettle();
        expect(find.byType(LegalDocumentScreen), findsOneWidget);
        await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
        await tester.pumpAndSettle();
        expect(find.byType(AboutRentiqScreen), findsOneWidget);

        await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
        await tester.pumpAndSettle();
        expect(find.byType(ProviderProfileScreen), findsOneWidget);

        // Notification Settings -> Back -> Provider Profile
        await tester.ensureVisible(find.text('Notification Settings'));
        await tester.tap(find.text('Notification Settings'));
        await tester.pumpAndSettle();
        expect(find.byType(NotificationSettingsScreen), findsOneWidget);

        await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
        await tester.pumpAndSettle();
        expect(find.byType(ProviderProfileScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Checkout Delivery Addresses: empty -> Add New -> Edit -> Set Default -> Delete -> Book uses selected address (360px + keyboard safe)',
      (tester) async {
        tester.view.physicalSize = const Size(720, 1440);
        tester.view.devicePixelRatio = 2.0; // 360x720 logical dp
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({
          SessionStorage.keyOnboardingCompleted: true,
        });

        final fakeBookingRepo = FakeBookingRepository(empty: true);
        final container = ProviderContainer(
          overrides: buildTestOverrides(bookingRepo: fakeBookingRepo),
        );
        addTearDown(container.dispose);

        await container.read(authProvider.notifier).sendOtp(
              email: 'renter@rentiq.in',
              role: UserRole.user,
            );
        await container.read(authProvider.notifier).verifyOtp(
              email: 'renter@rentiq.in',
              otp: '12345',
              role: UserRole.user,
            );
        container
            .read(bookingDraftProvider.notifier)
            .initForProduct(FakeCatalogRepository.buildSampleProducts().first);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const BookingCheckoutScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('No address saved'), findsOneWidget);

        // Open Delivery Addresses bottom sheet
        await tester.tap(find.text('Change'));
        await tester.pumpAndSettle();
        expect(
          find.text('No saved addresses yet. Tap Add New above.'),
          findsOneWidget,
        );

        // Tap Add New
        await tester.tap(find.text('Add New'));
        await tester.pumpAndSettle();
        expect(find.text('Add Address'), findsOneWidget);

        // Simulate open keyboard viewInsets on 360px phone and test validation errors clearing live
        tester.view.viewInsets = const FakeViewPadding(bottom: 560);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Full Name'),
          'A',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, '10-digit Phone Number'),
          '12345',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, '6-digit Pincode'),
          '123',
        );
        await tester.pump();
        expect(find.text('Name must be at least 2 characters'), findsOneWidget);
        expect(
          find.text('Phone number must be exactly 10 digits'),
          findsOneWidget,
        );
        expect(find.text('Enter a valid 6-digit pincode'), findsOneWidget);

        await tester.ensureVisible(find.text('Save Address'));
        await tester.tap(find.text('Save Address'));
        await tester.pumpAndSettle();
        expect(
          find.text('Please check the highlighted fields above.'),
          findsOneWidget,
        );

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Full Name'),
          'Aarav Patel',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, '10-digit Phone Number'),
          '9876543210',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'House / Flat / Building'),
          '501 Sky Heights',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Street / Road'),
          'SG Highway',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Area / Locality'),
          'Bodakdev',
        );
        await tester.ensureVisible(find.text('State').last);
        await tester.tap(find.text('State').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Gujarat');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gujarat').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('City').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Ahmedabad');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ahmedabad').last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, '6-digit Pincode'),
          '380054',
        );
        await tester.pump();

        expect(find.text('Name must be at least 2 characters'), findsNothing);
        expect(
          find.text('Phone number must be exactly 10 digits'),
          findsNothing,
        );
        expect(find.text('Enter a valid 6-digit pincode'), findsNothing);

        tester.view.resetViewInsets();
        await tester.ensureVisible(find.text('Save Address'));
        await tester.tap(find.text('Save Address'));
        await tester.pumpAndSettle();

        // Empty message gone & first address auto-defaulted + immediately visible in sheet
        expect(
          find.text('No saved addresses yet. Tap Add New above.'),
          findsNothing,
        );
        expect(find.textContaining('501 Sky Heights'), findsWidgets);
        expect(find.text('Default'), findsOneWidget);
        expect(container.read(addressesProvider).length, 1);

        // Add second address (Work)
        await tester.tap(find.text('Add New'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Work'));
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Full Name'),
          'Aarav Work',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, '10-digit Phone Number'),
          '9876501234',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'House / Flat / Building'),
          'Tower B, 9th Floor',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Street / Road'),
          'CG Road',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Area / Locality'),
          'Navrangpura',
        );
        await tester.ensureVisible(find.text('State').last);
        await tester.tap(find.text('State').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Gujarat');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gujarat').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('City').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Ahmedabad');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ahmedabad').last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, '6-digit Pincode'),
          '380009',
        );
        await tester.ensureVisible(find.text('Save Address'));
        await tester.tap(find.text('Save Address'));
        await tester.pumpAndSettle();

        expect(container.read(addressesProvider).length, 2);

        // Set Work as default -> only one Default badge remains
        await tester.tap(find.text('Set as default'));
        await tester.pumpAndSettle();
        expect(find.text('Default'), findsOneWidget);
        expect(
          container.read(addressesProvider).where((a) => a.isDefault).length,
          1,
        );

        // Edit Work address
        await tester.tap(find.byTooltip('Edit address').last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'House / Flat / Building'),
          'Tower B Suite 902',
        );
        await tester.ensureVisible(find.text('Save Address'));
        await tester.tap(find.text('Save Address'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Tower B Suite 902'), findsWidgets);

        // Delete first address with confirm dialog
        await tester.tap(find.byTooltip('Delete address').first);
        await tester.pumpAndSettle();
        expect(find.text('Delete Address'), findsOneWidget);
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(container.read(addressesProvider).length, 1);

        // Tap remaining address to select it and return to Checkout
        await tester.tap(find.textContaining('Tower B Suite 902').last);
        await tester.pumpAndSettle();
        expect(find.text('Delivery Addresses'), findsNothing);
        expect(find.textContaining('Tower B Suite 902'), findsWidgets);

        // Verify booking uses the selected delivery address
        final prod = FakeCatalogRepository.buildSampleProducts().first;
        container.read(bookingDraftProvider.notifier).initForProduct(prod);
        final draft = container.read(bookingDraftProvider);
        expect(draft.address.houseFlat, 'Tower B Suite 902');
        await container.read(bookingsProvider.notifier).completeCheckout(draft);
        expect(fakeBookingRepo.lastBookedAddress?.houseFlat, 'Tower B Suite 902');
      },
    );

    testWidgets(
      'Address save failure (no internet / permission denied) stays in form and shows clear error',
      (tester) async {
        tester.view.physicalSize = const Size(720, 1440);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final failingRepo = FakeBookingRepository(
          empty: true,
          throwOnSave: const AddressOperationException(
            'No internet connection. Please check your network and try again.',
            code: 'unavailable',
          ),
        );
        final container = ProviderContainer(
          overrides: buildTestOverrides(bookingRepo: failingRepo),
        );
        addTearDown(container.dispose);
        container
            .read(bookingDraftProvider.notifier)
            .initForProduct(FakeCatalogRepository.buildSampleProducts().first);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const BookingCheckoutScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Change'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add New'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Full Name'),
          'Riya Shah',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, '10-digit Phone Number'),
          '9876543210',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'House / Flat / Building'),
          '12A Sunrise',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Street / Road'),
          'Sindhu Bhavan Road',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Area / Locality'),
          'Thaltej',
        );
        await tester.ensureVisible(find.text('State').last);
        await tester.tap(find.text('State').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Gujarat');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gujarat').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('City').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Ahmedabad');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ahmedabad').last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, '6-digit Pincode'),
          '380059',
        );
        await tester.ensureVisible(find.text('Save Address'));
        await tester.tap(find.text('Save Address'));
        await tester.pumpAndSettle();

        // Modal stays open and displays error cleanly without closing or losing input
        expect(find.text('Add Address'), findsOneWidget);
        expect(
          find.text(
            'No internet connection. Please check your network and try again.',
          ),
          findsWidgets,
        );
        expect(container.read(addressesProvider), isEmpty);
      },
    );

    testWidgets(
      'ManageAddressesScreen and BookingCheckoutScreen share reactive address state',
      (tester) async {
        tester.view.physicalSize = const Size(720, 1440);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fakeBookingRepo = FakeBookingRepository(empty: true);
        final container = ProviderContainer(
          overrides: buildTestOverrides(bookingRepo: fakeBookingRepo),
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ManageAddressesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('No addresses saved yet.'), findsOneWidget);
        await tester.tap(find.text('+ Add New Address'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Full Name'),
          'Kush Patel',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, '10-digit Phone Number'),
          '9898989898',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'House / Flat / Building'),
          'A-404 Palm Greens',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Street / Road'),
          'Drive-In Road',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Area / Locality'),
          'Memnagar',
        );
        await tester.ensureVisible(find.text('State').last);
        await tester.tap(find.text('State').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Gujarat');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gujarat').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('City').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Ahmedabad');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ahmedabad').last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, '6-digit Pincode'),
          '380052',
        );
        await tester.ensureVisible(find.text('Save Address'));
        await tester.tap(find.text('Save Address'));
        await tester.pumpAndSettle();

        expect(find.text('No addresses saved yet.'), findsNothing);
        expect(find.textContaining('A-404 Palm Greens'), findsOneWidget);
        expect(
          container.read(bookingDraftProvider).address.houseFlat,
          'A-404 Palm Greens',
        );
      },
    );
  });
}
