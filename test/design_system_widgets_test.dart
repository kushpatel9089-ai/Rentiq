import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/theme/app_colors.dart';
import 'package:rentiq/core/theme/app_theme.dart';
import 'package:rentiq/core/widgets/accent_gradient_background.dart';
import 'package:rentiq/core/widgets/dashed_empty_card.dart';
import 'package:rentiq/core/widgets/floating_bottom_nav.dart';
import 'package:rentiq/core/widgets/product_cards.dart';
import 'package:rentiq/core/widgets/section_header_two_tone.dart';
import 'package:rentiq/features/catalog/domain/product.dart';

void main() {
  testWidgets('FloatingRentiqNav renders 3 tabs + Search button and handles taps', (tester) async {
    int tappedIndex = -1;
    bool searchTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          bottomNavigationBar: FloatingRentiqNav(
            currentIndex: 0,
            onTap: (i) => tappedIndex = i,
            onSearchTap: () => searchTapped = true,
            items: const [
              FloatingNavItem(
                label: 'Home',
                icon: Icons.home_outlined,
                activeIcon: Icons.home_rounded,
              ),
              FloatingNavItem(
                label: 'Category',
                icon: Icons.grid_view_outlined,
                activeIcon: Icons.grid_view_rounded,
              ),
              FloatingNavItem(
                label: 'Account',
                icon: Icons.person_outline_rounded,
                activeIcon: Icons.person_rounded,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Account'), findsOneWidget);
    expect(find.bySemanticsLabel('Rentiq AI assistant'), findsOneWidget);

    await tester.tap(find.text('Category'));
    expect(tappedIndex, 1);

    await tester.tap(find.bySemanticsLabel('Rentiq AI assistant'));
    expect(searchTapped, isTrue);
  });

  testWidgets('SectionHeaderTwoTone, DashedEmptyCard, and AccentGradientBackground render cleanly', (tester) async {
    bool viewAllTapped = false;
    bool loginTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: AccentGradientBackground(
            tintColor: AppColors.accentPurpleTint,
            child: Column(
              children: [
                SectionHeaderTwoTone(
                  leadingText: 'Top',
                  accentText: 'Categories',
                  accentColor: AppColors.accentGreen,
                  actionLabel: 'View All',
                  onActionTap: () => viewAllTapped = true,
                ),
                DashedEmptyCard(
                  message: 'Login to view your tickets and orders.',
                  actionLabel: 'Login',
                  onAction: () => loginTapped = true,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('View All'));
    expect(viewAllTapped, isTrue);

    await tester.tap(find.text('Login'));
    expect(loginTapped, isTrue);
  });

  test('AppColors.fromHex and categoryAccentAt resolve expected colors', () {
    expect(AppColors.fromHex('#8A2BE1', AppColors.primaryBlue), const Color(0xFF8A2BE1));
    expect(AppColors.fromHex('invalid', AppColors.primaryBlue), AppColors.primaryBlue);
    expect(AppColors.categoryAccentAt(0, name: 'Gaming'), AppColors.accentPurple);
    expect(AppColors.categoryAccentAt(1, name: 'Outdoor Gear'), AppColors.accentGreen);
    expect(AppColors.categoryAccentAt(2, name: 'Photography'), AppColors.accentOrange);
    expect(AppColors.categoryAccentAt(3, name: 'Entertainment'), AppColors.accentPink);
  });

  testWidgets('AiImageLabel renders only when Product.isAiGenerated is true', (tester) async {
    final aiProduct = Product.fromFirestore('seed_cam_01', {
      'title': 'Mirrorless Camera',
      'pricePerDay': 899,
      'imageSource': 'ai-generated',
    });
    final realProduct = Product.fromFirestore('real_cam_01', {
      'title': 'Real Camera',
      'pricePerDay': 799,
    });

    expect(aiProduct.isAiGenerated, isTrue);
    expect(realProduct.isAiGenerated, isFalse);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: 170,
                height: 220,
                child: ProductGridCard(
                  product: aiProduct,
                  isWishlisted: false,
                  onTap: () {},
                  onToggleWishlist: () {},
                ),
              ),
              SizedBox(
                width: 170,
                height: 220,
                child: ProductGridCard(
                  product: realProduct,
                  isWishlisted: false,
                  onTap: () {},
                  onToggleWishlist: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Illustrative'), findsOneWidget);
    expect(find.byType(AiImageLabel), findsOneWidget);
  });
}
