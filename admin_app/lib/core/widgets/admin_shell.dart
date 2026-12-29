import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/admin_strings.dart';
import '../../core/services/admin_security.dart';
import '../../core/theme/admin_theme.dart';
import '../../features/auth/admin_auth_provider.dart';

class _NavDest {
  const _NavDest({
    required this.route,
    required this.keyPath,
    required this.fallback,
    required this.icon,
  });

  final String route;
  final String keyPath;
  final String fallback;
  final IconData icon;
}

const _allDestinations = [
  _NavDest(route: '/', keyPath: 'nav.home', fallback: 'Home', icon: Icons.home_rounded),
  _NavDest(route: '/approvals', keyPath: 'nav.approvals', fallback: 'Approvals', icon: Icons.fact_check_rounded),
  _NavDest(route: '/orders', keyPath: 'nav.orders', fallback: 'Orders', icon: Icons.shopping_bag_rounded),
  _NavDest(route: '/products', keyPath: 'nav.products', fallback: 'Products', icon: Icons.inventory_2_rounded),
  _NavDest(route: '/people', keyPath: 'nav.people', fallback: 'People', icon: Icons.people_rounded),
  _NavDest(route: '/support', keyPath: 'nav.support', fallback: 'Support', icon: Icons.chat_bubble_rounded),
  _NavDest(route: '/content', keyPath: 'nav.content', fallback: 'Content', icon: Icons.view_quilt_rounded),
  _NavDest(route: '/settings', keyPath: 'nav.settings', fallback: 'Settings', icon: Icons.settings_rounded),
];

/// Responsive Admin Shell:
/// - Phones (`< 840px`): 4-tab bottom navigation (`Home`, `Approvals`, `Orders`, `More`)
/// - Tablets / Web (`>= 840px`): persistent Rentiq navy side menu with all 8 items
/// Includes automatic inactivity logout timer (15 min default).
class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({
    super.key,
    required this.title,
    required this.helpText,
    required this.location,
    required this.child,
    this.actions = const [],
  });

  final String title;
  final String helpText;
  final String location;
  final Widget child;
  final List<Widget> actions;

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    _resetIdle();
  }

  void _resetIdle() {
    _idleTimer?.cancel();
    _idleTimer = Timer(AdminSecurity.defaultIdleTimeout, () {
      if (!mounted) return;
      ref.read(adminAuthProvider.notifier).signOut(
            reason:
                'You were signed out after 15 minutes of inactivity to keep your account safe.',
          );
    });
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }

  int _mobileIndex() {
    if (widget.location == '/') return 0;
    if (widget.location.startsWith('/approvals')) return 1;
    if (widget.location.startsWith('/orders')) return 2;
    return 3;
  }

  void _showHelpDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.title),
        content: Text(widget.helpText, style: const TextStyle(fontSize: 15.5)),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings =
        ref.watch(adminStringsProvider).value ?? AdminStrings.empty();
    final lang = ref.watch(adminLangProvider);
    final auth = ref.watch(adminAuthProvider);
    final isWide = MediaQuery.sizeOf(context).width >= 840;

    final topBar = AppBar(
      backgroundColor: AdminColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
      title: Text(
        widget.title,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: AdminColors.textPrimary,
        ),
      ),
      actions: [
        ...widget.actions,
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Container(
            height: 36,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: AdminColors.pageBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AdminColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in const [('en', 'EN'), ('hi', 'हिं')])
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => ref
                        .read(adminLangProvider.notifier)
                        .setLang(entry.$1),
                    child: Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: lang == entry.$1
                            ? AdminColors.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        entry.$2,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.0,
                          fontWeight: FontWeight.w700,
                          color: lang == entry.$1
                              ? Colors.white
                              : AdminColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: strings.t('helpLabel', 'How this page works'),
          icon: const Icon(Icons.help_outline_rounded),
          onPressed: _showHelpDialog,
        ),
        const SizedBox(width: 4),
      ],
    );

    final body = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetIdle(),
      child: widget.child,
    );

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            Container(
              width: 248,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [AdminColors.navyTop, AdminColors.navyBottom],
                ),
              ),
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset(
                              'assets/images/rentiq_logo.png',
                              width: 38,
                              height: 38,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  strings.t('appTitle', 'Rentiq Admin'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  auth.roleLabel,
                                  style: const TextStyle(
                                    color: Color(0xFFB9C4E4),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        children: _allDestinations.map((d) {
                          final active = d.route == '/'
                              ? widget.location == '/'
                              : widget.location.startsWith(d.route);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              tileColor: active
                                  ? Colors.white.withValues(alpha: 0.16)
                                  : Colors.transparent,
                              leading: Icon(
                                d.icon,
                                color: active
                                    ? Colors.white
                                    : const Color(0xFFB9C4E4),
                              ),
                              title: Text(
                                strings.t(d.keyPath, d.fallback),
                                style: TextStyle(
                                  color: active
                                      ? Colors.white
                                      : const Color(0xFFDCE3F6),
                                  fontWeight: active
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                              onTap: () => context.go(d.route),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Color(0x44FFFFFF)),
                          minimumSize: const Size.fromHeight(46),
                        ),
                        onPressed: () =>
                            ref.read(adminAuthProvider.notifier).signOut(),
                        icon: const Icon(Icons.logout_rounded),
                        label: Text(strings.t('nav.logout', 'Sign out')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Scaffold(
                appBar: topBar,
                body: body,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: topBar,
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _mobileIndex(),
        onDestinationSelected: (i) {
          switch (i) {
            case 0:
              context.go('/');
            case 1:
              context.go('/approvals');
            case 2:
              context.go('/orders');
            default:
              context.go('/more');
          }
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: strings.t('nav.home', 'Home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.fact_check_outlined),
            selectedIcon: const Icon(Icons.fact_check_rounded),
            label: strings.t('nav.approvals', 'Approvals'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.shopping_bag_outlined),
            selectedIcon: const Icon(Icons.shopping_bag_rounded),
            label: strings.t('nav.orders', 'Orders'),
          ),
          const NavigationDestination(
            icon: Icon(Icons.menu_rounded),
            selectedIcon: Icon(Icons.menu_open_rounded),
            label: 'More',
          ),
        ],
      ),
    );
  }
}
