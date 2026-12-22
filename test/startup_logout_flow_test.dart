import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/app.dart';
import 'package:rentiq/core/constants/app_strings.dart';
import 'package:rentiq/core/widgets/floating_bottom_nav.dart';
import 'package:rentiq/core/widgets/rent_brand_logo.dart';
import 'package:rentiq/features/auth/data/session_storage.dart';
import 'package:rentiq/features/auth/domain/auth_state.dart';
import 'package:rentiq/features/auth/presentation/providers/auth_provider.dart';
import 'package:rentiq/features/auth/presentation/screens/otp_screen.dart';
import 'package:rentiq/features/catalog/presentation/screens/home_screen.dart';
import 'package:rentiq/features/onboarding/onboarding_screen.dart';
import 'package:rentiq/routes/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Fresh launch runs Splash -> Onboarding -> Login (Email+OTP, Google) -> OTP -> Provider Dashboard -> Logout',
    (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'rentiq_selected_city': 'Bengaluru',
      });
      appRouter.go(AppRoutes.splash);

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(),
          child: const RentiqProviderApp(),
        ),
      );
      await tester.pump();

      expect(find.byType(RentBrandLogo), findsOneWidget);
      expect(find.text('Total Earnings'), findsNothing);

      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();
      expect(find.textContaining('Rent Premium'), findsOneWidget);
      expect(find.text('Skip'), findsNothing);
      expect(find.text('Get Started'), findsOneWidget);

      final sliderHandle = find.byIcon(Icons.arrow_forward_rounded).first;
      await tester.drag(sliderHandle, const Offset(360, 0));
      await tester.pumpAndSettle();

      final prefsAfterOnboarding = await SharedPreferences.getInstance();
      expect(
        prefsAfterOnboarding.getBool(SessionStorage.keyOnboardingCompleted),
        isTrue,
      );
      // Guest Mode: lands on Home, then opening Account redirects to Login.
      await tester.tap(find.text('Account').last);
      await tester.pumpAndSettle();
      expect(
        prefsAfterOnboarding.getBool(SessionStorage.keyOnboardingSeen),
        isTrue,
      );

      expect(find.text('Send OTP'), findsOneWidget);
      expect(find.text('Password'), findsNothing);
      expect(find.text('Continue with Google'), findsOneWidget);

      await tester.tap(find.text('Provider'));
      await tester.pumpAndSettle();
      expect(find.text('Continue with Google'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email Address'),
        'partner@rentiq.in',
      );
      await tester.tap(find.text('Send OTP'));
      await tester.pumpAndSettle();

      expect(find.byType(OtpScreen), findsOneWidget);
      expect(find.text('Resend OTP in 00:30'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(5));

      await tester.tap(find.text('Verify'));
      await tester.pump();
      expect(find.text('Please enter all 5 OTP digits.'), findsOneWidget);

      final otpFields = find.byType(TextField);
      await tester.enterText(otpFields.at(0), '1');
      await tester.enterText(otpFields.at(1), '2');
      await tester.enterText(otpFields.at(2), '3');
      await tester.enterText(otpFields.at(3), '4');
      await tester.enterText(otpFields.at(4), '5');
      await tester.pumpAndSettle();

      expect(find.text('Total Earnings'), findsOneWidget);
      expect(find.text('Apex Rental Studio'), findsOneWidget);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Log Out'), 120);
      await tester.tap(find.text('Log Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Logout'));
      await tester.pumpAndSettle();

      expect(find.text('Send OTP'), findsOneWidget);
      expect(appRouter.canPop(), isFalse);
    },
  );

  testWidgets(
    'OTP enforces wrong-code error, backspace navigation, and 30s resend timer',
    (tester) async {
      tester.view.physicalSize = const Size(640, 1136);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(),
          child: const MaterialApp(
            home: OtpScreen(
              args: OtpRouteArgs(
                email: 'user@rentiq.in',
                role: UserRole.user,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final boxes = find.byType(TextField);
      expect(boxes, findsNWidgets(5));

      await tester.enterText(boxes.at(0), '9');
      await tester.pump();
      await tester.tap(boxes.at(1));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(tester.widget<TextField>(boxes.at(0)).controller!.text, isEmpty);

      await tester.enterText(boxes.at(0), '99999');
      await tester.pumpAndSettle();
      expect(find.textContaining('Incorrect OTP'), findsOneWidget);

      await tester.pump(const Duration(seconds: 31));
      expect(find.text('Resend OTP'), findsOneWidget);
    },
  );

  testWidgets(
    'Provider Registration loads Firestore category dropdown and validates before OTP',
    (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        SessionStorage.keyOnboardingCompleted: true,
      });
      final regContainer = ProviderContainer(overrides: buildTestOverrides());
      addTearDown(regContainer.dispose);
      await regContainer.read(authProvider.notifier).initializeSession();
      appRouter.go('${AppRoutes.register}?mode=provider');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: regContainer,
          child: const RentiqProviderApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Continue with Google'), findsNothing);
      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Company / Business Name'),
        'Apex Rental Studio',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contact Person (Full Name)'),
        'Partner Name',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email Address'),
        'partner@rentiq.in',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone Number'),
        '9876543210',
      );

      await tester.ensureVisible(find.text('Send OTP'));
      await tester.tap(find.text('Send OTP'));
      await tester.pumpAndSettle();
      expect(find.text('Please select a rental category'), findsOneWidget);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cameras').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Send OTP'));
      await tester.tap(find.text('Send OTP'));
      await tester.pumpAndSettle();
      expect(find.byType(OtpScreen), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), '12345');
      await tester.pumpAndSettle();
      expect(find.text('Total Earnings'), findsOneWidget);
    },
  );

  testWidgets(
    'Splash auto-routes existing User session to Customer Home',
    (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        SessionStorage.keyOnboardingCompleted: true,
        SessionStorage.keyIsLoggedIn: true,
        SessionStorage.keyAuthToken: 'tok_usr_test',
        SessionStorage.keyUserId: 'usr_test_1',
        SessionStorage.keyUserName: 'Test Renter',
        SessionStorage.keyUserEmail: 'renter@rentiq.in',
        SessionStorage.keyUserPhone: '+91 98765 43210',
        SessionStorage.keyUserRole: 'user',
      });
      appRouter.go(AppRoutes.splash);

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(),
          child: const RentiqProviderApp(),
        ),
      );
      await tester.pump();
      expect(find.byType(RentBrandLogo), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(FloatingRentiqNav), findsOneWidget);
      expect(find.text('Select rental dates'), findsOneWidget);
      expect(find.textContaining('Hello,'), findsNothing);
    },
  );

  testWidgets(
    'Onboarding shows centered Rentiq brand header and auto-advances every 3 seconds',
    (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(),
          child: const MaterialApp(home: OnboardingScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.appTitle), findsOneWidget);
      expect(find.text('Rent Premium Products'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Flexible Rental Plans'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Safe Doorstep Delivery'), findsOneWidget);

      // Wraps smoothly forward back to the first product slide
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Rent Premium Products'), findsOneWidget);
    },
  );
}
