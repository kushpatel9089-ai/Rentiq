import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/admin_strings.dart';
import '../../core/widgets/admin_shell.dart';
import '../../core/widgets/admin_widgets.dart';
import '../../features/activity/activity_screen.dart';
import '../../features/approvals/approvals_screen.dart';
import '../../features/auth/admin_auth_provider.dart';
import '../../features/auth/admin_login_screen.dart';
import '../../features/content/content_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/more/more_screen.dart';
import '../../features/orders/orders_screen.dart';
import '../../features/people/people_screen.dart';
import '../../features/products/products_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/support/support_screen.dart';

final adminRouterProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(adminAuthProvider);

  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      final atLogin = state.matchedLocation == '/login';
      if (auth.loading) return null;
      if (!auth.isAllowed && !atLogin) return '/login';
      if (auth.isAllowed && atLogin) return '/';
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => auth.loading
            ? const Scaffold(body: RentiqAdminLoader(label: 'Checking account...'))
            : const AdminLoginScreen(),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) => _wrap(ref, '/', 'home.help', 'Home', const AdminHomeScreen()),
      ),
      GoRoute(
        path: '/approvals',
        builder: (context, state) => _wrap(
          ref,
          '/approvals',
          'approvals.help',
          'Approvals',
          ApprovalsScreen(initialTab: state.uri.queryParameters['tab']),
        ),
      ),
      GoRoute(
        path: '/orders',
        builder: (context, state) => _wrap(ref, '/orders', 'orders.help', 'Orders', const OrdersScreen()),
      ),
      GoRoute(
        path: '/products',
        builder: (context, state) => _wrap(ref, '/products', 'products.help', 'Products', const ProductsScreen()),
      ),
      GoRoute(
        path: '/people',
        builder: (context, state) => _wrap(ref, '/people', 'people.help', 'People', const PeopleScreen()),
      ),
      GoRoute(
        path: '/support',
        builder: (context, state) => _wrap(ref, '/support', 'support.help', 'Support', const SupportScreen()),
      ),
      GoRoute(
        path: '/content',
        builder: (context, state) => _wrap(ref, '/content', 'content.help', 'Content', const ContentScreen()),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => _wrap(ref, '/settings', 'settings.help', 'Settings', const SettingsScreen()),
      ),
      GoRoute(
        path: '/activity',
        builder: (context, state) => _wrap(ref, '/activity', 'activity.help', 'Activity history', const ActivityScreen()),
      ),
      GoRoute(
        path: '/more',
        builder: (context, state) => _wrap(ref, '/more', 'home.help', 'More', const MoreScreen()),
      ),
    ],
  );
});

Widget _wrap(
  Ref ref,
  String location,
  String helpKey,
  String fallbackTitle,
  Widget child,
) {
  final strings = ref.read(adminStringsProvider).value ?? AdminStrings.empty();
  return AdminShell(
    location: location,
    title: fallbackTitle,
    helpText: strings.t(helpKey, fallbackTitle),
    child: child,
  );
}
