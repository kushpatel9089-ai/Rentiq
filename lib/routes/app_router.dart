import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../features/account/presentation/screens/about_rentiq_screen.dart';
import '../features/account/presentation/screens/edit_profile_screen.dart';
import '../features/account/presentation/screens/help_support_screen.dart';
import '../features/account/presentation/screens/kyc_verification_screen.dart';
import '../features/account/presentation/screens/legal_document_screen.dart';
import '../features/account/presentation/screens/manage_addresses_screen.dart';
import '../features/account/presentation/screens/my_tickets_screen.dart';
import '../features/account/presentation/screens/notification_settings_screen.dart';
import '../features/account/presentation/screens/notifications_screen.dart';
import '../features/account/presentation/screens/payment_methods_screen.dart';
import '../features/account/presentation/screens/profile_settings_screen.dart';
import '../features/ai/presentation/screens/ai_chat_screen.dart';
import '../features/auth/domain/auth_state.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../features/auth/presentation/screens/login_screen.dart';
import '../features/auth/presentation/screens/otp_screen.dart';
import '../features/auth/presentation/screens/registration_screen.dart';
import '../features/auth/presentation/screens/splash_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/booking/presentation/screens/booking_checkout_screen.dart';
import '../features/booking/presentation/screens/booking_confirmation_screen.dart';
import '../features/booking/presentation/screens/delivery_tracking_screen.dart';
import '../features/booking/presentation/screens/invoice_screen.dart';
import '../features/booking/presentation/screens/my_rentals_screen.dart';
import '../features/booking/presentation/screens/rental_details_screen.dart';
import '../features/booking/presentation/screens/return_request_screen.dart';
import '../features/booking/presentation/screens/payment_screen.dart';
import '../features/booking/presentation/screens/rental_duration_screen.dart';
import '../features/booking/presentation/screens/rental_history_screen.dart';
import '../features/booking/presentation/screens/review_rating_screen.dart';
import '../features/chat/presentation/screens/chat_detail_screen.dart';
import '../features/chat/presentation/screens/chat_list_screen.dart';
import '../features/catalog/domain/product.dart';
import '../features/catalog/presentation/screens/categories_screen.dart';
import '../features/catalog/presentation/screens/deals_list_screen.dart';
import '../features/catalog/presentation/screens/home_screen.dart';
import '../features/catalog/presentation/screens/product_details_screen.dart';
import '../features/catalog/presentation/screens/product_not_available_screen.dart';
import '../features/catalog/presentation/screens/search_filter_screen.dart';
import '../features/catalog/presentation/screens/wishlist_screen.dart';
import '../features/dashboard/presentation/provider_dashboard_screen.dart';
import '../features/earnings/presentation/analytics_insights_screen.dart';
import '../features/earnings/presentation/earnings_wallet_screen.dart';
import '../features/earnings/presentation/withdraw_funds_screen.dart';
import '../features/listings/presentation/add_product_screen.dart';
import '../features/listings/presentation/availability_calendar_screen.dart';
import '../features/listings/presentation/my_listings_screen.dart';
import '../features/messages/presentation/renter_messages_screen.dart';
import '../features/notifications/presentation/provider_notifications_screen.dart';
import '../features/orders/presentation/handover_verify_screen.dart';
import '../features/orders/presentation/order_management_screen.dart';
import '../features/orders/presentation/rental_requests_screen.dart';
import '../features/orders/presentation/return_inspection_screen.dart';
import '../features/profile/presentation/bank_account_screen.dart';
import '../features/profile/presentation/business_details_screen.dart';
import '../features/profile/presentation/pickup_zones_screen.dart';
import '../features/profile/presentation/provider_profile_screen.dart';
import '../features/profile/presentation/provider_reviews_screen.dart';

/// Unified route paths across Auth, Customer, and Provider flows.
abstract final class AppRoutes {
  // Startup & Auth flow
  static const String splash = '/splash';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String register = '/register';
  static const String otp = '/otp';

  // Customer (User) routes
  static const String home = '/home';
  static const String aiChat = '/ai-chat';
  static const String categories = '/categories';
  static const String deals = '/deals/:type';
  static const String search = '/search';
  static const String productDetails = '/product/:id';
  static const String productNotAvailable = '/product-not-available';
  static const String rentalDuration = '/rental-duration/:id';
  static const String checkout = '/checkout';
  static const String payment = '/payment';
  static const String confirmation = '/confirmation/:orderId';
  static const String bookings = '/bookings';
  static const String notifications = '/notifications';
  static const String profile = '/profile';
  static const String editProfile = '/edit-profile';
  static const String manageAddresses = '/manage-addresses';
  static const String paymentMethods = '/payment-methods';
  static const String notificationSettings = '/notification-settings';
  static const String profileBookings = '/profile/bookings';
  static const String profileWishlist = '/profile/wishlist';
  static const String legal = '/legal/:docType';
  static const String about = '/about';
  static const String aboutSupport = '/about/support';
  static const String aboutTerms = '/about/legal/terms';
  static const String aboutPrivacy = '/about/legal/privacy';
  static const String aboutRentalTerms = '/about/legal/rentalTerms';
  static const String kycVerification = '/kyc-verification';
  static const String wishlist = '/wishlist';
  static const String tracking = '/tracking/:orderId';
  static const String rentalDetails = '/rental-details/:orderId';
  static const String returnRequest = '/return/:orderId';
  static const String review = '/review/:orderId';
  static const String support = '/support';
  static const String myTickets = '/my-tickets';
  static const String chats = '/chats';
  static const String chatDetail = '/chat/:id';
  static const String rentalHistory = '/rental-history';
  static const String invoice = '/invoice/:orderId';

  // Provider routes
  static const String providerDashboard = '/dashboard';
  static const String providerListings = '/listings';
  static const String providerProfileListings = '/provider-profile/listings';
  static const String providerAddProduct = '/add-product';
  static const String providerRequests = '/requests';
  static const String providerOrders = '/orders';
  static const String providerHandover = '/handover/:orderId';
  static const String providerInspection = '/inspection/:orderId';
  static const String providerCalendar = '/calendar';
  static const String providerEarnings = '/earnings';
  static const String providerProfileEarnings = '/provider-profile/earnings';
  static const String providerWithdraw = '/withdraw-funds';
  static const String providerAnalytics = '/analytics';
  static const String providerMessages = '/messages';
  static const String providerProfile = '/provider-profile';
  static const String providerNotifications = '/provider-notifications';
  static const String providerBusinessDetails = '/provider-business-details';
  static const String providerBankAccount = '/provider-bank-account';
  static const String providerZones = '/provider-zones';
  static const String providerReviews = '/provider-reviews';

  /// Centralized list of routes that intentionally hide the persistent bottom nav bar.
  static const List<String> routesHidingBottomNav = [
    profileBookings,
    profileWishlist,
    checkout,
    payment,
    confirmation,
    tracking,
    rentalDetails,
    returnRequest,
    chatDetail,
    productDetails,
    productNotAvailable,
    rentalDuration,
    invoice,
    myTickets,
    aiChat,
  ];
}

/// Exposes the Customer [StatefulNavigationShell] to child tab screens.
class CustomerShellScope extends InheritedWidget {
  const CustomerShellScope({
    super.key,
    required this.navigationShell,
    required super.child,
  });

  final StatefulNavigationShell navigationShell;

  static StatefulNavigationShell? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<CustomerShellScope>()
      ?.navigationShell;

  @override
  bool updateShouldNotify(CustomerShellScope oldWidget) =>
      oldWidget.navigationShell != navigationShell;
}

/// Exposes the Provider [StatefulNavigationShell] to child tab screens.
class ProviderShellScope extends InheritedWidget {
  const ProviderShellScope({
    super.key,
    required this.navigationShell,
    required super.child,
  });

  final StatefulNavigationShell navigationShell;

  static StatefulNavigationShell? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<ProviderShellScope>()
      ?.navigationShell;

  @override
  bool updateShouldNotify(ProviderShellScope oldWidget) =>
      oldWidget.navigationShell != navigationShell;
}

/// Guards Android back button so app exits ONLY from root tabs, never pushed routes.
class RootTabPopScope extends StatelessWidget {
  const RootTabPopScope({
    super.key,
    required this.isRootTab,
    required this.child,
  });

  final bool isRootTab;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isRootTab) return child;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          SystemNavigator.pop();
        }
      },
      child: child,
    );
  }
}

/// Safely pops via GoRouter when available (or goes to [fallbackRoute]),
/// falling back to [Navigator] when mounted without GoRouter in tests.
void popOrGo(BuildContext context, String fallbackRoute) {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    if (router.canPop()) {
      router.pop();
    } else {
      router.go(fallbackRoute);
    }
    return;
  }
  Navigator.of(context).maybePop();
}

/// Pops back or falls back to the caller role's Profile route.
void popOrGoRoleProfile(BuildContext context, UserRole role) {
  popOrGo(
    context,
    role == UserRole.provider ? AppRoutes.providerProfile : AppRoutes.profile,
  );
}

/// Switches tabs inside the Customer shell while preserving branch stacks.
void navigateCustomerTab(BuildContext context, int index) {
  final shell = CustomerShellScope.maybeOf(context);
  if (shell != null) {
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
    return;
  }
  final target = switch (index) {
    0 => AppRoutes.home,
    1 => AppRoutes.bookings,
    2 => AppRoutes.wishlist,
    _ => AppRoutes.profile,
  };
  GoRouter.maybeOf(context)?.go(target);
}

/// Switches tabs inside the Provider shell while preserving branch stacks.
void navigateProviderTab(BuildContext context, String route) {
  final shell = ProviderShellScope.maybeOf(context);
  final branchIndex = switch (route) {
    AppRoutes.providerDashboard => 0,
    AppRoutes.providerListings => 1,
    AppRoutes.providerOrders => 2,
    AppRoutes.providerEarnings => 3,
    AppRoutes.providerMessages => 4,
    AppRoutes.providerProfile => 5,
    _ => null,
  };
  if (shell != null && branchIndex != null) {
    shell.goBranch(
      branchIndex,
      initialLocation: branchIndex == shell.currentIndex,
    );
    return;
  }
  GoRouter.maybeOf(context)?.go(route);
}

CustomTransitionPage<void> _noAnimPage(GoRouterState state, Widget child) {
  return NoTransitionPage<void>(key: state.pageKey, child: child);
}

StatefulShellBranch _isolatedBranch({
  required String restorationScopeId,
  required String path,
  required Widget Function() builder,
  List<RouteBase> nestedRoutes = const [],
}) {
  return StatefulShellBranch(
    restorationScopeId: restorationScopeId,
    routes: [
      GoRoute(
        path: path,
        pageBuilder: (context, state) => _noAnimPage(
          state,
          ScaffoldMessenger(child: builder()),
        ),
        routes: nestedRoutes,
      ),
    ],
  );
}

/// Single source of truth for post-authentication target route.
String resolvePostAuthRoute(AuthState auth) {
  if (!auth.isInitialized) return AppRoutes.splash;
  if (!auth.hasSeenOnboarding) return AppRoutes.onboarding;
  if (!auth.isAuthenticated) return AppRoutes.home;
  if (auth.currentUser.needsProfileSetup) {
    return auth.currentUser.role == UserRole.provider && auth.currentUser.hasRole
        ? AppRoutes.providerBusinessDetails
        : AppRoutes.editProfile;
  }
  final pending = AuthNotifier.consumePendingRedirect();
  if (pending != null && pending.isNotEmpty) {
    const providerExact = {
      AppRoutes.providerDashboard,
      AppRoutes.providerListings,
      AppRoutes.providerOrders,
      AppRoutes.providerRequests,
      AppRoutes.providerCalendar,
      AppRoutes.providerEarnings,
      AppRoutes.providerWithdraw,
      AppRoutes.providerAnalytics,
      AppRoutes.providerMessages,
      AppRoutes.providerAddProduct,
    };
    final isProviderRoute = pending.startsWith('/provider-') ||
        pending.startsWith('/handover/') ||
        pending.startsWith('/inspection/') ||
        providerExact.contains(pending);
    if ((auth.currentUser.role == UserRole.provider && isProviderRoute) ||
        (auth.currentUser.role != UserRole.provider && !isProviderRoute)) {
      return pending;
    }
  }
  return auth.currentUser.role == UserRole.provider
      ? AppRoutes.providerDashboard
      : AppRoutes.home;
}

bool isGuestAllowedLocation(String matchedLocation) {
  const exactAllowed = {
    AppRoutes.login,
    AppRoutes.register,
    AppRoutes.otp,
    AppRoutes.home,
    AppRoutes.categories,
    AppRoutes.search,
    AppRoutes.deals,
    AppRoutes.productNotAvailable,
    AppRoutes.support,
    AppRoutes.about,
  };
  if (exactAllowed.contains(matchedLocation)) return true;
  if (matchedLocation.startsWith('/product/') ||
      matchedLocation.startsWith('/deals/') ||
      matchedLocation.startsWith('/rental-duration/') ||
      matchedLocation.startsWith('/legal/') ||
      matchedLocation.startsWith('/about/')) {
    return true;
  }
  return false;
}

/// Centralized AuthGate redirect covering Splash hold, Onboarding, Guest browsing,
/// Login/OTP return redirect, User/Provider dashboards, and profile setup routes.
String? resolveAuthRedirect({
  required AuthState auth,
  required String matchedLocation,
  bool capturePendingRedirect = false,
}) {
  if (!auth.isInitialized) {
    return matchedLocation == AppRoutes.splash ? null : AppRoutes.splash;
  }

  if (!auth.hasSeenOnboarding) {
    if (matchedLocation == AppRoutes.splash ||
        matchedLocation == AppRoutes.onboarding) {
      return null;
    }
    return AppRoutes.onboarding;
  }

  if (!auth.isAuthenticated) {
    if (isGuestAllowedLocation(matchedLocation)) return null;
    if (capturePendingRedirect &&
        matchedLocation != AppRoutes.splash &&
        matchedLocation != AppRoutes.onboarding) {
      AuthNotifier.pendingRedirectRoute = matchedLocation;
    }
    return AppRoutes.login;
  }

  if (auth.currentUser.needsProfileSetup) {
    final setupRoute =
        auth.currentUser.role == UserRole.provider && auth.currentUser.hasRole
            ? AppRoutes.providerBusinessDetails
            : AppRoutes.editProfile;
    const setupAllowed = {
      AppRoutes.editProfile,
      AppRoutes.providerBusinessDetails,
      AppRoutes.kycVerification,
      AppRoutes.support,
      AppRoutes.about,
    };
    if (setupAllowed.contains(matchedLocation) ||
        matchedLocation.startsWith('/legal/') ||
        matchedLocation.startsWith('/about/')) {
      return null;
    }
    return setupRoute;
  }

  const guestOnlyRoutes = {
    AppRoutes.onboarding,
    AppRoutes.login,
    AppRoutes.register,
    AppRoutes.otp,
  };
  if (guestOnlyRoutes.contains(matchedLocation)) {
    return resolvePostAuthRoute(auth);
  }
  return null;
}

final GlobalKey<NavigatorState> _rootNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'root');

/// Application router starting on [AppRoutes.splash] and driven reactively by [authRouterRefreshNotifier].
final GoRouter appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: AppRoutes.splash,
  refreshListenable: authRouterRefreshNotifier,
  redirect: (context, state) {
    final container = ProviderScope.containerOf(context, listen: false);
    final auth = container.read(authProvider);
    return resolveAuthRedirect(
      auth: auth,
      matchedLocation: state.matchedLocation,
      capturePendingRedirect: true,
    );
  },
  routes: [
    // Auth & Startup
    GoRoute(
      path: AppRoutes.splash,
      pageBuilder: (context, state) =>
          _noAnimPage(state, const SplashScreen()),
    ),
    GoRoute(
      path: AppRoutes.onboarding,
      pageBuilder: (context, state) =>
          _noAnimPage(state, const OnboardingScreen()),
    ),
    GoRoute(
      path: AppRoutes.login,
      pageBuilder: (context, state) =>
          _noAnimPage(state, const LoginScreen()),
    ),
    GoRoute(
      path: AppRoutes.register,
      builder: (context, state) {
        final mode = state.uri.queryParameters['mode'];
        return RegistrationScreen(isProvider: mode != 'user');
      },
    ),
    GoRoute(
      path: AppRoutes.otp,
      builder: (context, state) {
        final args = state.extra as OtpRouteArgs? ??
            const OtpRouteArgs(
              email: '',
              role: UserRole.user,
            );
        return OtpScreen(args: args);
      },
    ),

    // Customer bottom-navigation shell preserving tab state & Profile stacks
    StatefulShellRoute.indexedStack(
      restorationScopeId: 'customerShell',
      builder: (context, state, navigationShell) => CustomerShellScope(
        navigationShell: navigationShell,
        child: navigationShell,
      ),
      branches: [
        _isolatedBranch(
          restorationScopeId: 'custHome',
          path: AppRoutes.home,
          builder: () => const HomeScreen(),
        ),
        _isolatedBranch(
          restorationScopeId: 'custBookings',
          path: AppRoutes.bookings,
          builder: () => const MyRentalsScreen(),
        ),
        _isolatedBranch(
          restorationScopeId: 'custWishlist',
          path: AppRoutes.wishlist,
          builder: () => const WishlistScreen(),
        ),
        _isolatedBranch(
          restorationScopeId: 'custProfile',
          path: AppRoutes.profile,
          builder: () => const ProfileSettingsScreen(),
          nestedRoutes: [
            GoRoute(
              parentNavigatorKey: _rootNavigatorKey,
              path: 'bookings',
              builder: (context, state) =>
                  const MyRentalsScreen(openedFromProfile: true),
            ),
            GoRoute(
              parentNavigatorKey: _rootNavigatorKey,
              path: 'wishlist',
              builder: (context, state) =>
                  const WishlistScreen(openedFromProfile: true),
            ),
          ],
        ),
      ],
    ),

    // Customer secondary routes
    GoRoute(
      path: AppRoutes.categories,
      builder: (context, state) => const CategoriesScreen(),
    ),
    GoRoute(
      path: AppRoutes.aiChat,
      builder: (context, state) => const AiChatScreen(),
    ),
    GoRoute(
      path: AppRoutes.deals,
      builder: (context, state) {
        final rawType = state.pathParameters['type'];
        final type = rawType == 'topValue'
            ? DealsSectionType.topValue
            : DealsSectionType.flashSale;
        return DealsListScreen(type: type);
      },
    ),
    GoRoute(
      path: AppRoutes.search,
      builder: (context, state) => const SearchFilterScreen(),
    ),
    GoRoute(
      path: AppRoutes.productDetails,
      builder: (context, state) {
        final rawId = state.pathParameters['id']?.trim() ?? '';
        if (rawId.isEmpty) {
          return const ProductNotAvailableScreen();
        }
        return ProductDetailsScreen(productId: rawId);
      },
    ),
    GoRoute(
      path: AppRoutes.productNotAvailable,
      builder: (context, state) => const ProductNotAvailableScreen(),
    ),
    GoRoute(
      path: AppRoutes.rentalDuration,
      builder: (context, state) {
        final planStr = state.uri.queryParameters['plan'];
        RentalPlanType? plan;
        if (planStr == 'week') plan = RentalPlanType.week;
        if (planStr == 'month') plan = RentalPlanType.month;
        return RentalDurationScreen(
          productId: state.pathParameters['id'] ?? 'macbook-pro-m3',
          initialPlan: plan,
        );
      },
    ),
    GoRoute(
      path: AppRoutes.checkout,
      builder: (context, state) => const BookingCheckoutScreen(),
    ),
    GoRoute(
      path: AppRoutes.payment,
      builder: (context, state) => const PaymentScreen(),
    ),
    GoRoute(
      path: AppRoutes.confirmation,
      builder: (context, state) => BookingConfirmationScreen(
        orderId: state.pathParameters['orderId'] ?? '%23RLX-8492',
      ),
    ),
    GoRoute(
      path: AppRoutes.bookings,
      pageBuilder: (context, state) =>
          _noAnimPage(state, const MyRentalsScreen()),
    ),
    GoRoute(
      path: AppRoutes.notifications,
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: AppRoutes.editProfile,
      builder: (context, state) => const EditProfileScreen(),
    ),
    GoRoute(
      path: AppRoutes.manageAddresses,
      builder: (context, state) => const ManageAddressesScreen(),
    ),
    GoRoute(
      path: AppRoutes.paymentMethods,
      builder: (context, state) => const PaymentMethodsScreen(),
    ),
    GoRoute(
      path: AppRoutes.notificationSettings,
      builder: (context, state) => const NotificationSettingsScreen(),
    ),
    GoRoute(
      path: AppRoutes.legal,
      builder: (context, state) => LegalDocumentScreen(
        docType: LegalDocumentScreen.parseDocType(
          state.pathParameters['docType'],
        ),
      ),
    ),
    GoRoute(
      path: AppRoutes.about,
      builder: (context, state) => const AboutRentiqScreen(),
      routes: [
        GoRoute(
          path: 'support',
          builder: (context, state) => const HelpSupportScreen(),
        ),
        GoRoute(
          path: 'legal/:docType',
          builder: (context, state) => LegalDocumentScreen(
            docType: LegalDocumentScreen.parseDocType(
              state.pathParameters['docType'],
            ),
          ),
        ),
      ],
    ),
    GoRoute(
      path: AppRoutes.kycVerification,
      builder: (context, state) => const KycVerificationScreen(),
    ),
    GoRoute(
      path: AppRoutes.tracking,
      builder: (context, state) => DeliveryTrackingScreen(
        orderId: state.pathParameters['orderId'] ?? '%23RLX-8492',
      ),
    ),
    GoRoute(
      path: AppRoutes.rentalDetails,
      builder: (context, state) => RentalDetailsScreen(
        orderId: state.pathParameters['orderId'] ?? '',
      ),
    ),
    GoRoute(
      path: AppRoutes.returnRequest,
      builder: (context, state) => ReturnRequestScreen(
        orderId: state.pathParameters['orderId'] ?? '',
      ),
    ),
    GoRoute(
      path: AppRoutes.review,
      builder: (context, state) => ReviewRatingScreen(
        orderId: state.pathParameters['orderId'] ?? '%23RLX-8410',
      ),
    ),
    GoRoute(
      path: AppRoutes.support,
      builder: (context, state) => const HelpSupportScreen(),
    ),
    GoRoute(
      path: AppRoutes.myTickets,
      builder: (context, state) => const MyTicketsScreen(),
    ),
    GoRoute(
      path: AppRoutes.chats,
      builder: (context, state) => const ChatListScreen(),
    ),
    GoRoute(
      path: AppRoutes.chatDetail,
      builder: (context, state) => ChatDetailScreen(
        conversationId: Uri.decodeComponent(state.pathParameters['id'] ?? ''),
      ),
    ),
    GoRoute(
      path: AppRoutes.rentalHistory,
      builder: (context, state) => const RentalHistoryScreen(),
    ),
    GoRoute(
      path: AppRoutes.invoice,
      builder: (context, state) => InvoiceScreen(
        orderId: state.pathParameters['orderId'] ?? '%23RLX-8492',
      ),
    ),

    // Provider bottom-navigation shell preserving tab state & Profile stacks
    StatefulShellRoute.indexedStack(
      restorationScopeId: 'providerShell',
      builder: (context, state, navigationShell) => ProviderShellScope(
        navigationShell: navigationShell,
        child: navigationShell,
      ),
      branches: [
        _isolatedBranch(
          restorationScopeId: 'prvDash',
          path: AppRoutes.providerDashboard,
          builder: () => const ProviderDashboardScreen(),
        ),
        _isolatedBranch(
          restorationScopeId: 'prvListings',
          path: AppRoutes.providerListings,
          builder: () => const MyListingsScreen(),
        ),
        _isolatedBranch(
          restorationScopeId: 'prvOrders',
          path: AppRoutes.providerOrders,
          builder: () => const OrderManagementScreen(),
        ),
        _isolatedBranch(
          restorationScopeId: 'prvEarnings',
          path: AppRoutes.providerEarnings,
          builder: () => const EarningsWalletScreen(),
        ),
        _isolatedBranch(
          restorationScopeId: 'prvMsgs',
          path: AppRoutes.providerMessages,
          builder: () => const RenterMessagesScreen(),
        ),
        _isolatedBranch(
          restorationScopeId: 'prvProfile',
          path: AppRoutes.providerProfile,
          builder: () => const ProviderProfileScreen(),
          nestedRoutes: [
            GoRoute(
              path: 'listings',
              builder: (context, state) =>
                  const MyListingsScreen(openedFromProfile: true),
            ),
            GoRoute(
              path: 'earnings',
              builder: (context, state) =>
                  const EarningsWalletScreen(openedFromProfile: true),
            ),
          ],
        ),
      ],
    ),

    // Provider pushed routes
    GoRoute(
      path: AppRoutes.providerAddProduct,
      builder: (context, state) => const AddProductScreen(),
    ),
    GoRoute(
      path: AppRoutes.providerRequests,
      builder: (context, state) => const RentalRequestsScreen(),
    ),
    GoRoute(
      path: AppRoutes.providerHandover,
      builder: (context, state) => HandoverVerifyScreen(
        orderId: state.pathParameters['orderId'] ?? 'ord_8492',
      ),
    ),
    GoRoute(
      path: AppRoutes.providerInspection,
      builder: (context, state) => ReturnInspectionScreen(
        orderId: state.pathParameters['orderId'] ?? 'ord_8471',
      ),
    ),
    GoRoute(
      path: AppRoutes.providerCalendar,
      builder: (context, state) => const AvailabilityCalendarScreen(),
    ),
    GoRoute(
      path: AppRoutes.providerWithdraw,
      builder: (context, state) => const WithdrawFundsScreen(),
    ),
    GoRoute(
      path: AppRoutes.providerAnalytics,
      builder: (context, state) => const AnalyticsInsightsScreen(),
    ),
    GoRoute(
      path: AppRoutes.providerNotifications,
      builder: (context, state) => const ProviderNotificationsScreen(),
    ),
    GoRoute(
      path: AppRoutes.providerBusinessDetails,
      builder: (context, state) => const BusinessDetailsScreen(),
    ),
    GoRoute(
      path: AppRoutes.providerBankAccount,
      builder: (context, state) => const BankAccountScreen(),
    ),
    GoRoute(
      path: AppRoutes.providerZones,
      builder: (context, state) => const PickupZonesScreen(),
    ),
    GoRoute(
      path: AppRoutes.providerReviews,
      builder: (context, state) => const ProviderReviewsScreen(),
    ),
  ],
);
