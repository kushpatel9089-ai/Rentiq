import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/app.dart';
import 'package:rentiq/core/theme/app_theme.dart';
import 'package:rentiq/core/widgets/app_bottom_nav.dart';
import 'package:rentiq/core/widgets/product_cards.dart';
import 'package:rentiq/core/widgets/settings_menu_group.dart';
import 'package:rentiq/features/account/domain/account_models.dart';
import 'package:rentiq/features/account/presentation/providers/account_provider.dart';
import 'package:rentiq/features/account/presentation/screens/manage_addresses_screen.dart';
import 'package:rentiq/features/account/presentation/screens/profile_settings_screen.dart';
import 'package:rentiq/features/account/presentation/screens/settings_screen.dart';
import 'package:rentiq/features/auth/data/session_storage.dart';
import 'package:rentiq/features/auth/presentation/providers/auth_provider.dart';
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
        expect(imageWidget.fit, BoxFit.cover);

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

        final fmt = DateFormat('dd/MM/yyyy');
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
      'Bug 4 & Part 2: Customer Profile > Wishlist / My Bookings / Settings > Back returns to Profile with Settings persistence',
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

        // Go to Profile tab
        await tester.tap(find.text('Profile').last);
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);

        // Profile > Wishlist > Header Back -> Profile (not Home) and Profile tab stays active
        final wishlistMenuRow = find.descendant(
          of: find.byType(SettingsMenuGroup),
          matching: find.text('Wishlist'),
        );
        await tester.ensureVisible(wishlistMenuRow);
        await tester.tap(wishlistMenuRow);
        await tester.pumpAndSettle();
        expect(find.byType(WishlistScreen), findsOneWidget);

        await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);

        // Profile > My Bookings > System Back -> Profile (not Home)
        await tester.ensureVisible(find.text('My Bookings'));
        await tester.tap(find.text('My Bookings'));
        await tester.pumpAndSettle();
        expect(find.byType(MyRentalsScreen), findsOneWidget);

        appRouter.pop();
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);

        // Profile > Settings > Persist language & notification toggle -> Back -> Profile
        await tester.ensureVisible(find.text('Settings'));
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsOneWidget);

        await tester.tap(find.text('Flash Sales & Top Deals'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Language'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hindi'));
        await tester.pumpAndSettle();

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('settings_notif_promotional_alerts'), isTrue);
        expect(prefs.getString('settings_preferred_language'), 'Hindi');

        // Verify fresh container restores persisted settings on app start
        final freshContainer = ProviderContainer(overrides: buildTestOverrides());
        addTearDown(freshContainer.dispose);
        await freshContainer
            .read(notificationPreferencesProvider.notifier)
            .loadLocalCache();
        await freshContainer.read(appLanguageProvider.notifier).loadLocalCache();
        expect(
          freshContainer.read(notificationPreferencesProvider).promotionalAlerts,
          isTrue,
        );
        expect(
          freshContainer.read(appLanguageProvider),
          AppLanguageOption.hindi,
        );

        // Back from Settings returns to Profile
        await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);
        expect(
          tester.widget<AppBottomNav>(find.byType(AppBottomNav)).currentIndex,
          3,
        );

        // Bookings tab preserves filter state across bottom-nav switches
        await tester.tap(find.text('Bookings').last);
        await tester.pumpAndSettle();
        expect(find.byType(MyRentalsScreen), findsOneWidget);
        await tester.tap(find.text('Completed'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Home').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bookings').last);
        await tester.pumpAndSettle();
        expect(find.byType(MyRentalsScreen), findsOneWidget);
        expect(find.text('MacBook Pro M3'), findsOneWidget);
      },
    );

    testWidgets(
      'Part 2: Settings Delete Account requires identity verification and clears session to Login',
      (tester) async {
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({
          SessionStorage.keyOnboardingCompleted: true,
          SessionStorage.keyIsLoggedIn: true,
          SessionStorage.keyAuthToken: 'tok_del_usr',
          SessionStorage.keyUserId: 'usr_test_1',
          SessionStorage.keyUserName: 'Delete Tester',
          SessionStorage.keyUserEmail: 'del@rentiq.in',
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

        await tester.tap(find.text('Profile').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Settings'));
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();

        await tester.drag(find.byType(ListView).last, const Offset(0, -320));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Delete Account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete Account'));
        await tester.pumpAndSettle();

        expect(find.text('Delete Account'), findsWidgets);
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Send 5-Digit OTP'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, '5-digit OTP'),
          '12345',
        );
        await tester.pump();
        await tester.tap(find.text('Delete Permanently'));
        await tester.pumpAndSettle();

        expect(
          (container.read(authRepositoryProvider) as FakeAuthRepository)
              .didDeleteAccount,
          isTrue,
        );
        expect(find.text('Send OTP'), findsOneWidget);
        expect(appRouter.canPop(), isFalse);
      },
    );

    testWidgets(
      'Bug 5: Provider Profile > My Listings / Earnings / Settings > Back returns to Provider Profile',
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

        // Settings -> Change Password validation clears live -> Back -> Provider Profile
        await tester.ensureVisible(find.text('Settings'));
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsOneWidget);

        await tester.tap(find.text('Change Password'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save Password'));
        await tester.pump();
        expect(
          find.text('Password must be at least 8 characters'),
          findsOneWidget,
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'New Password (min 8 chars)'),
          'Rentiq123',
        );
        await tester.pump();
        expect(
          find.text('Password must be at least 8 characters'),
          findsNothing,
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Confirm New Password'),
          'Rentiq123',
        );
        await tester.pump();
        await tester.tap(find.text('Save Password'));
        await tester.pumpAndSettle();
        expect(
          (container.read(authRepositoryProvider) as FakeAuthRepository)
              .lastChangedPassword,
          'Rentiq123',
        );

        await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
        await tester.pumpAndSettle();
        expect(find.byType(ProviderProfileScreen), findsOneWidget);
      },
    );
  });
}
