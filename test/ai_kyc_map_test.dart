import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/widgets/floating_bottom_nav.dart';
import 'package:rentiq/core/widgets/rentiq_free_map.dart';
import 'package:rentiq/features/ai/presentation/screens/ai_chat_screen.dart';
import 'package:rentiq/features/catalog/domain/product.dart';

void main() {
  test('SSE data line parser extracts typed payloads safely', () {
    final delta = parseSseDataLine('data: {"type":"delta","text":"Hello "}');
    expect(delta?['type'], 'delta');
    expect(delta?['text'], 'Hello ');
    final err = parseSseDataLine('data: {"type":"error","text":"Busy"}');
    expect(err?['type'], 'error');
    expect(err?['text'], 'Busy');
    expect(parseSseDataLine(': keepalive'), isNull);
    expect(parseSseDataLine('data: {bad json'), isNull);
  });

  test('buildRecentAiHistory keeps the LAST 8 non-empty messages', () {
    final msgs = List.generate(
      12,
      (i) => {'role': i.isEven ? 'user' : 'assistant', 'text': 'msg $i'},
    );
    msgs.add({'role': 'assistant', 'text': '   '});
    final recent = buildRecentAiHistory(msgs, maxCount: 8);
    expect(recent.length, 8);
    expect(recent.first['text'], 'msg 4');
    expect(recent.last['text'], 'msg 11');
  });

  test('parseAiMarkdownSpans strips raw markdown tokens cleanly', () {
    final spans = parseAiMarkdownSpans(
      '## Late Fee\n- **50%** of daily rate\n*Check invoice*',
      const TextStyle(fontSize: 14),
    );
    final rendered = spans
        .whereType<TextSpan>()
        .map((s) => s.text ?? '')
        .join();
    expect(rendered, contains('Late Fee'));
    expect(rendered, contains('• 50% of daily rate'));
    expect(rendered, isNot(contains('**')));
    expect(rendered, isNot(contains('##')));
  });

  test('Estimated route progress handles active, complete, and cancelled states', () {
    final start = DateTime.utc(2026, 12, 25, 10, 0);
    final eta = DateTime.utc(2026, 12, 25, 14, 0);

    expect(
      computeEstimatedRouteProgress(
        confirmedAt: start,
        etaAt: eta,
        now: DateTime.utc(2026, 12, 25, 12, 0),
      ),
      closeTo(0.5, 0.01),
    );
    expect(
      computeEstimatedRouteProgress(
        confirmedAt: start,
        etaAt: eta,
        now: DateTime.utc(2026, 12, 25, 12, 0),
        isCancelled: true,
      ),
      0.0,
    );
  });

  test('BannerItem parses hideTextOverlay from Firestore map', () {
    final banner = BannerItem.fromFirestore('BNR-01', {
      'title': 'Mega Sale: iPhone',
      'imageUrl': 'https://example.com/b1.jpg',
      'hideTextOverlay': true,
      'targetType': 'sale',
      'targetId': 'flashSale',
    });
    expect(banner.hideTextOverlay, isTrue);
    expect(banner.resolveNavigationTarget().type, BannerNavType.sale);
  });

  testWidgets('FloatingRentiqNav exposes Rentiq AI assistant button', (tester) async {
    bool aiTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: FloatingRentiqNav(
              currentIndex: 0,
              onTap: (_) {},
              onSearchTap: () => aiTapped = true,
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
      ),
    );
    await tester.pump();
    final aiFinder = find.bySemanticsLabel('Rentiq AI assistant');
    expect(aiFinder, findsOneWidget);
    await tester.tap(aiFinder);
    expect(aiTapped, isTrue);
  });
}
