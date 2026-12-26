import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/widgets/state_views.dart';

void main() {
  testWidgets('Skeleton widgets render cleanly without overflow on small phone',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final widget in const <Widget>[
      ListSkeletonView(itemCount: 3),
      ProductGridSkeletonView(itemCount: 4),
      CategoryGridSkeletonView(),
      ProductDetailSkeletonView(),
      TrackingSkeletonView(),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: widget),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('SkeletonBox disables animation when reduce-motion is enabled',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: SkeletonBox(height: 24, width: 120),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SkeletonBox), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
