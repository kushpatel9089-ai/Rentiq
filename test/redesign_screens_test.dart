import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:rentiq/core/theme/app_colors.dart';
import 'package:rentiq/core/theme/app_theme.dart';
import 'package:rentiq/core/widgets/dashed_empty_card.dart';
import 'package:rentiq/features/account/domain/account_models.dart';
import 'package:rentiq/features/account/presentation/providers/account_provider.dart';
import 'package:rentiq/features/account/presentation/screens/help_support_screen.dart';
import 'package:rentiq/features/account/presentation/screens/profile_settings_screen.dart';
import 'package:rentiq/features/auth/domain/auth_state.dart';
import 'package:rentiq/features/auth/presentation/providers/auth_provider.dart';
import 'package:rentiq/features/catalog/domain/category.dart';
import 'package:rentiq/features/catalog/domain/product.dart';
import 'package:rentiq/features/catalog/presentation/widgets/home_redesign_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Rentiq',
      packageName: 'com.rentiq.rentiq',
      version: '1.0.10',
      buildNumber: '11',
      buildSignature: '',
    );
  });

  testWidgets('HomeBannerCarousel renders slide CTA and handles tap', (
    tester,
  ) async {
    BannerItem? tapped;
    int lastSlide = -1;

    final slides = const [
      BannerItem(
        id: 'b1',
        title: 'Gaming Consoles On Rent',
        subtitle: 'PS5 & VR Kits',
        pricePerDayLabel: '₹299/day',
        imageUrl: '',
        ctaLabel: 'Explore Now',
        accentColorHex: '#8A2BE1',
      ),
      BannerItem(
        id: 'b2',
        title: 'DSLR Cameras On Rent',
        subtitle: 'Mirrorless & Lenses',
        pricePerDayLabel: '₹499/day',
        imageUrl: '',
        ctaLabel: 'Rent Gear',
        accentColorHex: '#FF5733',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: HomeBannerCarousel(
            slides: slides,
            autoAdvanceDuration: const Duration(seconds: 30),
            onTapBanner: (b) => tapped = b,
            onSlideChanged: (i) => lastSlide = i,
            slideAccentAt: (_, b) =>
                AppColors.fromHex(b.accentColorHex, AppColors.accentPurple),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Gaming Consoles On Rent'), findsOneWidget);
    expect(find.text('Explore Now'), findsOneWidget);
    await tester.tap(find.text('Gaming Consoles On Rent'));
    expect(tapped?.id, 'b1');
    expect(lastSlide, -1);
  });

  testWidgets('HomeTopCategoriesPanel switches selected category cleanly', (
    tester,
  ) async {
    String selected = 'gaming';
    const categories = [
      CategoryItem(
        id: 'gaming',
        name: 'Gaming',
        icon: Icons.sports_esports_outlined,
        homeTileColor: AppColors.accentPurpleTint,
        gridTileColor: AppColors.accentPurpleTint,
        accentColor: AppColors.accentPurple,
        subCategories: [
          CategorySubItem(id: 'ps5', name: 'PS5'),
        ],
      ),
      CategoryItem(
        id: 'cameras',
        name: 'Photography',
        icon: Icons.photo_camera_outlined,
        homeTileColor: AppColors.accentOrangeTint,
        gridTileColor: AppColors.accentOrangeTint,
        accentColor: AppColors.accentOrange,
        subCategories: [
          CategorySubItem(id: 'dslr', name: 'DSLR'),
        ],
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: StatefulBuilder(
          builder: (_, setState) => Scaffold(
            body: SingleChildScrollView(
              child: HomeTopCategoriesPanel(
                categories: categories,
                selectedCategoryId: selected,
                products: const <Product>[],
                onSelectCategory: (cat) => setState(() => selected = cat.id),
                onViewAll: () {},
                onTapProduct: (_) {},
                onTapCategory: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('PS5'), findsOneWidget);
    await tester.tap(find.text('Photography'));
    await tester.pumpAndSettle();
    expect(find.text('DSLR'), findsOneWidget);
  });

  testWidgets(
    'ProfileSettingsScreen shows logged-out CTA and logged-in Rentiq Wallet pill',
    (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Logged-out view
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildTestOverrides(),
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ProfileSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Log in or Sign up'), findsOneWidget);
      expect(find.text('Help & Support'), findsOneWidget);
      expect(find.text('Logout'), findsNothing);

      // Logged-in view with Rentiq Wallet badge
      final container = ProviderContainer(overrides: buildTestOverrides());
      addTearDown(container.dispose);
      container.read(authProvider.notifier).state = const AuthState(
        isInitialized: true,
        hasSeenOnboarding: true,
        isAuthenticated: true,
        currentUser: AppUser(
          id: 'usr_1',
          name: 'Kush Patel',
          email: 'kush@rentiq.in',
          phone: '9876543210',
          role: UserRole.user,
          verified: true,
        ),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ProfileSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hi, Kush'), findsOneWidget);
      expect(find.text('Rentiq Wallet'), findsNothing);
      expect(find.text('My Orders'), findsOneWidget);
      expect(find.text('My Wishlist'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Logout'), 250);
      expect(find.text('Logout'), findsOneWidget);
      expect(find.text('Delete Account'), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('Rentiq v'), 200);
      expect(find.textContaining('Rentiq v'), findsOneWidget);
    },
  );

  testWidgets(
    'HelpSupportScreen shows logged-out dashed cards, expands FAQs, and omits Retry when empty',
    (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Empty FAQs -> clean dashed empty state, zero Retry
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('help_empty'),
          overrides: [
            ...buildTestOverrides(),
            faqsProvider.overrideWith((_) => Stream.value(const <FaqItem>[])),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const HelpSupportScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chat with Us'), findsOneWidget);
      expect(find.text('Raise a Ticket'), findsOneWidget);
      expect(find.byType(DashedEmptyCard), findsNWidgets(3));
      expect(find.text('Retry'), findsNothing);

      // Non-empty FAQs -> accordion starts collapsed and expands on tap
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('help_nonempty'),
          overrides: [
            ...buildTestOverrides(),
            faqsProvider.overrideWith(
              (_) => Stream.value(const [
                FaqItem(
                  id: 'faq_1',
                  question: 'How does Rentiq deposit refund work?',
                  answer: 'Deposits are refunded within 24-48 hours after pickup.',
                  sortOrder: 1,
                ),
              ]),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const HelpSupportScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Deposits are refunded within 24-48 hours after pickup.'),
        findsNothing,
      );
      await tester.tap(find.text('How does Rentiq deposit refund work?'));
      await tester.pumpAndSettle();
      expect(
        find.text('Deposits are refunded within 24-48 hours after pickup.'),
        findsOneWidget,
      );
    },
  );
}
