import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
}
