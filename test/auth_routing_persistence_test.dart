import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/app.dart';
import 'package:rentiq/features/auth/data/session_storage.dart';
import 'package:rentiq/features/auth/domain/auth_state.dart';
import 'package:rentiq/features/auth/presentation/providers/auth_provider.dart';
import 'package:rentiq/features/catalog/presentation/screens/home_screen.dart';
import 'package:rentiq/features/dashboard/presentation/provider_dashboard_screen.dart';
import 'package:rentiq/routes/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Centralized AuthGate routing logic', () {
    test('holds on Splash while auth is loading (no Login flash)', () {
      const loading = AuthState(isInitialized: false);
      expect(resolvePostAuthRoute(loading), AppRoutes.splash);
      expect(
        resolveAuthRedirect(auth: loading, matchedLocation: AppRoutes.splash),
        isNull,
      );
      expect(
        resolveAuthRedirect(auth: loading, matchedLocation: AppRoutes.login),
        AppRoutes.splash,
      );
      expect(
        resolveAuthRedirect(auth: loading, matchedLocation: AppRoutes.home),
        AppRoutes.splash,
      );
    });

    test('first launch routes to Onboarding', () {
      const firstLaunch = AuthState(
        isInitialized: true,
        hasSeenOnboarding: false,
        isAuthenticated: false,
      );
      expect(resolvePostAuthRoute(firstLaunch), AppRoutes.onboarding);
      expect(
        resolveAuthRedirect(
          auth: firstLaunch,
          matchedLocation: AppRoutes.onboarding,
        ),
        isNull,
      );
      expect(
        resolveAuthRedirect(auth: firstLaunch, matchedLocation: AppRoutes.login),
        AppRoutes.onboarding,
      );
      expect(
        resolveAuthRedirect(auth: firstLaunch, matchedLocation: AppRoutes.home),
        AppRoutes.onboarding,
      );
    });

    test('logged-out returning user routes to Login and blocks dashboards', () {
      const loggedOut = AuthState(
        isInitialized: true,
        hasSeenOnboarding: true,
        isAuthenticated: false,
      );
      expect(resolvePostAuthRoute(loggedOut), AppRoutes.login);
      expect(
        resolveAuthRedirect(auth: loggedOut, matchedLocation: AppRoutes.login),
        isNull,
      );
      expect(
        resolveAuthRedirect(auth: loggedOut, matchedLocation: AppRoutes.register),
        isNull,
      );
      expect(
        resolveAuthRedirect(auth: loggedOut, matchedLocation: AppRoutes.otp),
        isNull,
      );
      expect(
        resolveAuthRedirect(auth: loggedOut, matchedLocation: AppRoutes.home),
        AppRoutes.login,
      );
      expect(
        resolveAuthRedirect(
          auth: loggedOut,
          matchedLocation: AppRoutes.providerDashboard,
        ),
        AppRoutes.login,
      );
    });

    test('authenticated renter and provider route straight to their dashboards', () {
      const renterAuth = AuthState(
        isInitialized: true,
        hasSeenOnboarding: true,
        isAuthenticated: true,
        currentUser: AppUser(
          id: 'u1',
          name: 'Kush',
          email: 'u1@rentiq.in',
          phone: '9876543210',
          role: UserRole.user,
        ),
      );
      expect(resolvePostAuthRoute(renterAuth), AppRoutes.home);
      expect(
        resolveAuthRedirect(auth: renterAuth, matchedLocation: AppRoutes.login),
        AppRoutes.home,
      );
      expect(
        resolveAuthRedirect(auth: renterAuth, matchedLocation: AppRoutes.home),
        isNull,
      );

      const providerAuth = AuthState(
        isInitialized: true,
        hasSeenOnboarding: true,
        isAuthenticated: true,
        currentUser: AppUser(
          id: 'p1',
          name: 'Apex Owner',
          email: 'p1@rentiq.in',
          phone: '9876543210',
          role: UserRole.provider,
          companyName: 'Apex Rentals',
        ),
      );
      expect(resolvePostAuthRoute(providerAuth), AppRoutes.providerDashboard);
      expect(
        resolveAuthRedirect(auth: providerAuth, matchedLocation: AppRoutes.login),
        AppRoutes.providerDashboard,
      );
      expect(
        resolveAuthRedirect(
          auth: providerAuth,
          matchedLocation: AppRoutes.providerDashboard,
        ),
        isNull,
      );
    });

    test('missing role or incomplete profile routes to matching setup screen', () {
      const missingRole = AuthState(
        isInitialized: true,
        hasSeenOnboarding: true,
        isAuthenticated: true,
        currentUser: AppUser(
          id: 'u2',
          name: 'Sam',
          email: 'sam@rentiq.in',
          phone: '',
          role: UserRole.user,
          hasRole: false,
        ),
      );
      expect(resolvePostAuthRoute(missingRole), AppRoutes.editProfile);
      expect(
        resolveAuthRedirect(auth: missingRole, matchedLocation: AppRoutes.home),
        AppRoutes.editProfile,
      );
      expect(
        resolveAuthRedirect(
          auth: missingRole,
          matchedLocation: AppRoutes.editProfile,
        ),
        isNull,
      );

      const incompleteProvider = AuthState(
        isInitialized: true,
        hasSeenOnboarding: true,
        isAuthenticated: true,
        currentUser: AppUser(
          id: 'p2',
          name: 'Partner',
          email: 'p2@rentiq.in',
          phone: '9999999999',
          role: UserRole.provider,
          companyName: '',
        ),
      );
      expect(
        resolvePostAuthRoute(incompleteProvider),
        AppRoutes.providerBusinessDetails,
      );
      expect(
        resolveAuthRedirect(
          auth: incompleteProvider,
          matchedLocation: AppRoutes.providerDashboard,
        ),
        AppRoutes.providerBusinessDetails,
      );
      expect(
        resolveAuthRedirect(
          auth: incompleteProvider,
          matchedLocation: AppRoutes.providerBusinessDetails,
        ),
        isNull,
      );
    });
  });

  group('Session persistence, multi-role, offline banner, & back exit', () {
    test('multi-role last active panel and session end cleanup persist cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final container1 = ProviderContainer(overrides: buildTestOverrides());
      addTearDown(container1.dispose);

      // Simulate provider OTP login, then switching to User panel.
      await container1.read(authProvider.notifier).verifyOtp(
            email: 'dual@rentiq.in',
            otp: '12345',
            role: UserRole.provider,
          );
      await container1.read(authProvider.notifier).switchRole(UserRole.user);

      // Reopen app in fresh ProviderContainer -> remembers last used User panel.
      final container2 = ProviderContainer(overrides: buildTestOverrides());
      addTearDown(container2.dispose);
      final restoredUser =
          await container2.read(authProvider.notifier).initializeSession();
      expect(restoredUser.isAuthenticated, isTrue);
      expect(restoredUser.currentUser.role, UserRole.user);
      expect(resolvePostAuthRoute(restoredUser), AppRoutes.home);

      // Switch back to Provider -> fresh container opens Provider Dashboard.
      await container2.read(authProvider.notifier).switchRole(UserRole.provider);
      final container3 = ProviderContainer(overrides: buildTestOverrides());
      addTearDown(container3.dispose);
      final restoredProvider =
          await container3.read(authProvider.notifier).initializeSession();
      expect(restoredProvider.currentUser.role, UserRole.provider);
      expect(resolvePostAuthRoute(restoredProvider), AppRoutes.providerDashboard);

      // Forced session end (disabled/revoked) clears session, preserves onboarding.
      await container3
          .read(authProvider.notifier)
          .handleSessionInvalidated('Session expired.');
      final afterInvalid = container3.read(authProvider);
      expect(afterInvalid.isAuthenticated, isFalse);
      expect(afterInvalid.hasSeenOnboarding, isTrue);
      expect(afterInvalid.sessionEndedMessage, 'Session expired.');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(SessionStorage.keyOnboardingCompleted), isTrue);
      expect(prefs.getString(SessionStorage.keyUserId), isNull);
      expect(prefs.getString(SessionStorage.keyLastActiveRole), isNull);
    });

    testWidgets(
      'offline cached session lands on Dashboard immediately with offline banner',
      (tester) async {
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({
          SessionStorage.keyOnboardingCompleted: true,
          SessionStorage.keyIsLoggedIn: true,
          SessionStorage.keyAuthToken: 'tok_offline_prv',
          SessionStorage.keyUserId: 'prv_1',
          SessionStorage.keyUserName: 'Offline Partner',
          SessionStorage.keyUserEmail: 'partner@rentiq.in',
          SessionStorage.keyUserPhone: '9876543210',
          SessionStorage.keyUserRole: 'provider',
          SessionStorage.keyLastActiveRole: 'provider',
          SessionStorage.keyCompanyName: 'Offline Rentals Studio',
        });

        final container = ProviderContainer(overrides: buildTestOverrides());
        addTearDown(container.dispose);
        final initial =
            await container.read(authProvider.notifier).initializeSession();
        container.read(authProvider.notifier).state =
            initial.copyWith(isOffline: true);
        appRouter.go(resolvePostAuthRoute(initial));

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const RentiqProviderApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Offline mode — showing cached data'), findsOneWidget);
        expect(find.text('Total Earnings'), findsOneWidget);
        expect(find.byType(ProviderDashboardScreen), findsOneWidget);
      },
    );

    testWidgets(
      'dashboards guard Android back button with PopScope(canPop: false)',
      (tester) async {
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final c1 = ProviderContainer(overrides: buildTestOverrides());
        addTearDown(c1.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: c1,
            child: const MaterialApp(home: HomeScreen()),
          ),
        );
        await tester.pumpAndSettle();
        final homePopScope = tester.widget<PopScope>(
          find
              .descendant(
                of: find.byType(HomeScreen),
                matching: find.byWidgetPredicate((w) => w is PopScope),
              )
              .first,
        );
        expect(homePopScope.canPop, isFalse);

        final c2 = ProviderContainer(overrides: buildTestOverrides());
        addTearDown(c2.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: c2,
            child: const MaterialApp(home: ProviderDashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();
        final provPopScope = tester.widget<PopScope>(
          find
              .descendant(
                of: find.byType(ProviderDashboardScreen),
                matching: find.byWidgetPredicate((w) => w is PopScope),
              )
              .first,
        );
        expect(provPopScope.canPop, isFalse);
      },
    );
  });
}
