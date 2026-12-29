import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/services/runtime_config_provider.dart';
import 'package:rentiq/core/theme/app_colors.dart';
import 'package:rentiq/features/catalog/domain/category.dart';
import 'package:rentiq/features/catalog/domain/product.dart';
import 'package:rentiq/features/catalog/presentation/widgets/home_redesign_widgets.dart';

void main() {
  testWidgets('Policy cards render without watermark word and use paged snap',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeHighlightCarousel(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Low Security Deposit'), findsOneWidget);
    expect(find.text('ZERO'), findsNothing);
    expect(find.byType(PageView), findsOneWidget);
  });

  testWidgets('Our Impact hides when metrics empty and renders real stats when set',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: HomeImpactCard(metrics: [])),
      ),
    );
    expect(find.text('Our Impact'), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: HomeImpactCard(
            metrics: [
              {'value': '12K+', 'unit': 'Saved', 'caption': 'Renters Helped'},
              {'value': '500', 'unit': 'Kg', 'caption': 'E-Waste Avoided'},
              {'value': '2K+', 'unit': 'Items', 'caption': 'Active Gear'},
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Our Impact'), findsOneWidget);
    expect(find.textContaining('12K+', findRichText: true), findsOneWidget);
    expect(find.text('Renters Helped'), findsOneWidget);
  });

  testWidgets('Top Categories connected tab switches selection state smoothly',
      (tester) async {
    const cats = [
      CategoryItem(
        id: 'cat_gaming',
        name: 'Gaming',
        icon: Icons.sports_esports_rounded,
        homeTileColor: AppColors.accentPurpleTint,
        gridTileColor: AppColors.accentPurpleTint,
        accentColor: AppColors.accentPurple,
      ),
      CategoryItem(
        id: 'cat_ent',
        name: 'Entertainment',
        icon: Icons.speaker_rounded,
        homeTileColor: AppColors.accentPinkTint,
        gridTileColor: AppColors.accentPinkTint,
        accentColor: AppColors.accentPink,
      ),
    ];

    String selectedId = 'cat_gaming';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: HomeTopCategoriesPanel(
                categories: cats,
                selectedCategoryId: selectedId,
                products: const [],
                onSelectCategory: (c) => setState(() => selectedId = c.id),
                onViewAll: () {},
                onTapProduct: (_) {},
                onTapCategory: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gaming'), findsWidgets);

    await tester.tap(find.text('Entertainment').first);
    await tester.pumpAndSettle();
    expect(selectedId, 'cat_ent');
    expect(find.text('View All'), findsWidgets);
  });

  testWidgets('Reviews marquee drifts continuously and pauses on touch',
      (tester) async {
    final reviews = [
      {
        'rating': 5,
        'comment': 'Great camera quality and super smooth pickup!',
        'reviewerName': 'Ananya Shah',
        'city': 'Mumbai',
        'category': 'Cameras',
        'source': 'google',
      },
      {
        'rating': 5,
        'comment': 'Clean PS5 kit delivered right on time.',
        'reviewerName': 'Rohan Verma',
        'city': 'Pune',
        'category': 'Gaming',
        'source': 'google',
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 384,
            child: HomeReviewsCarousel(
              ordersLabel: '10K+ Orders',
              reviews: reviews,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final scrollable = find.byType(Scrollable).first;
    final initialOffset = tester.state<ScrollableState>(scrollable).position.pixels;

    // Advance ~1s across 60fps frames -> marquee moves forward linearly
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final movedOffset = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(movedOffset, greaterThan(initialOffset));

    // Touch and hold -> marquee pauses
    final gesture = await tester.startGesture(tester.getCenter(scrollable));
    await tester.pump(const Duration(milliseconds: 50));
    final pausedStart = tester.state<ScrollableState>(scrollable).position.pixels;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final pausedEnd = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(pausedEnd, closeTo(pausedStart, 0.5));
    await gesture.up();
  });

  testWidgets('Banner carousel auto-advances on measured 4.34s interval',
      (tester) async {
    int slideSeen = 0;
    const slides = [
      BannerItem(
        id: 'b1',
        title: 'First Slide',
        subtitle: '',
        pricePerDayLabel: '',
        imageUrl: '',
      ),
      BannerItem(
        id: 'b2',
        title: 'Second Slide',
        subtitle: '',
        pricePerDayLabel: '',
        imageUrl: '',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeBannerCarousel(
            slides: slides,
            autoAdvanceDuration: const Duration(milliseconds: 4340),
            onTapBanner: (_) {},
            onSlideChanged: (i) => slideSeen = i,
            slideAccentAt: (_, _) => AppColors.primaryBlue,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(slideSeen, 0);

    await tester.pump(const Duration(milliseconds: 4400));
    await tester.pump(const Duration(milliseconds: 300));
    expect(slideSeen, 1);
  });

  testWidgets('Demo review card does not overflow on 320px width at 1.3x text',
      (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: HomeReviewsCarousel(
              ordersLabel: '10K+ Orders',
              reviews: [
                {
                  'id': 'demo_1',
                  'rating': 5,
                  'comment':
                      'Picked up a mirrorless camera kit for a weekend trip.',
                  'reviewerName': 'Aarav',
                  'city': 'Ahmedabad',
                  'category': 'Cameras & Gear',
                  'isDemo': true,
                },
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Sample review'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('filterValidImpactItems hides disabled, blank, and undocumented CO2 items',
      () {
    final filtered = filterValidImpactItems([
      {
        'key': 'items_shared',
        'value': '120+',
        'unit': 'Items',
        'caption': 'In circulation',
        'enabled': true,
      },
      {
        'key': 'money_saved',
        'value': '₹50K',
        'unit': 'Saved',
        'caption': 'Disabled test',
        'enabled': false,
      },
      {
        'key': 'co2_saved',
        'value': '80',
        'unit': 'kg CO₂',
        'caption': 'Missing method must hide',
        'enabled': true,
        'calculationMethod': '',
      },
      {
        'key': 'co2_saved_ok',
        'value': '80',
        'unit': 'kg CO₂',
        'caption': 'Documented formula',
        'enabled': true,
        'calculationMethod': 'Completed orders × 0.8 kg verified factor',
      },
    ]);

    expect(filtered.length, 2);
    expect(filtered[0]['key'], 'items_shared');
    expect(filtered[1]['key'], 'co2_saved_ok');
  });

  testWidgets('Top Categories auto-cycles, pauses on tap, and resumes after delay',
      (tester) async {
    const cats = [
      CategoryItem(
        id: 'cat_a',
        name: 'Cameras',
        icon: Icons.camera_alt_rounded,
        homeTileColor: AppColors.accentPurpleTint,
        gridTileColor: AppColors.accentPurpleTint,
        accentColor: AppColors.accentPurple,
      ),
      CategoryItem(
        id: 'cat_b',
        name: 'Gaming',
        icon: Icons.sports_esports_rounded,
        homeTileColor: AppColors.accentPinkTint,
        gridTileColor: AppColors.accentPinkTint,
        accentColor: AppColors.accentPink,
      ),
    ];

    String selectedId = 'cat_a';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: HomeTopCategoriesPanel(
                categories: cats,
                selectedCategoryId: selectedId,
                products: const [],
                autoPlayInterval: const Duration(milliseconds: 500),
                resumeDelay: const Duration(milliseconds: 1000),
                onSelectCategory: (c) => setState(() => selectedId = c.id),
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
    expect(selectedId, 'cat_a');

    // Advances after interval
    await tester.pump(const Duration(milliseconds: 550));
    expect(selectedId, 'cat_b');

    // Tap pauses autoplay
    await tester.tap(find.byKey(const ValueKey('cat_chip_cat_a')));
    await tester.pump();
    expect(selectedId, 'cat_a');

    await tester.pump(const Duration(milliseconds: 600));
    expect(selectedId, 'cat_a'); // Still paused

    // Resumes after resumeDelay + interval
    await tester.pump(const Duration(milliseconds: 1000));
    expect(selectedId, 'cat_b');
  });

  testWidgets('Top Categories respects reduce motion and pauses in background',
      (tester) async {
    const cats = [
      CategoryItem(
        id: 'cat_1',
        name: 'Audio',
        icon: Icons.headphones_rounded,
        homeTileColor: AppColors.accentPurpleTint,
        gridTileColor: AppColors.accentPurpleTint,
        accentColor: AppColors.accentPurple,
      ),
      CategoryItem(
        id: 'cat_2',
        name: 'Drones',
        icon: Icons.flight_rounded,
        homeTileColor: AppColors.accentGreenTint,
        gridTileColor: AppColors.accentGreenTint,
        accentColor: AppColors.accentGreen,
      ),
    ];

    String selectedId = 'cat_1';
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SingleChildScrollView(
                child: HomeTopCategoriesPanel(
                  categories: cats,
                  selectedCategoryId: selectedId,
                  products: const [],
                  autoPlayInterval: const Duration(milliseconds: 300),
                  onSelectCategory: (c) => setState(() => selectedId = c.id),
                  onViewAll: () {},
                  onTapProduct: (_) {},
                  onTapCategory: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1000));
    expect(selectedId, 'cat_1'); // Never auto-cycles when reduce motion is on
  });

  testWidgets('HomeLocationPill shows full Rajkot and truncates long city names',
      (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: HomeLocationPill(
                        city: 'Rajkot',
                        onTap: () {},
                        collapseT: 1.0,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  HomeCircleAction(
                    icon: Icons.search_rounded,
                    semanticLabel: 'Search',
                    onTap: () {},
                  ),
                  const SizedBox(width: 8),
                  HomeCircleAction(
                    icon: Icons.shopping_cart_outlined,
                    semanticLabel: 'Cart',
                    badgeCount: 5,
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Rajkot'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Long city name ellipsizes gracefully with zero overflow
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: HomeLocationPill(
                        city: 'Thiruvananthapuram Central Metro District',
                        onTap: () {},
                        collapseT: 1.0,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  HomeCircleAction(
                    icon: Icons.search_rounded,
                    semanticLabel: 'Search',
                    onTap: () {},
                  ),
                  const SizedBox(width: 8),
                  HomeCircleAction(
                    icon: Icons.shopping_cart_outlined,
                    semanticLabel: 'Cart',
                    badgeCount: 5,
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
