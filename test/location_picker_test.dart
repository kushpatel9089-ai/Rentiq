import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/services/location_service.dart';
import 'package:rentiq/features/catalog/presentation/widgets/location_picker_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('normalizeIndianCityName maps common geocoder aliases', () {
    expect(LocationService.normalizeIndianCityName('Bangalore'), 'Bengaluru');
    expect(LocationService.normalizeIndianCityName('Bombay'), 'Mumbai');
    expect(LocationService.normalizeIndianCityName('Gurgaon'), 'Gurugram');
    expect(LocationService.normalizeIndianCityName('New Delhi'), 'Delhi NCR');
    expect(LocationService.normalizeIndianCityName('Ahmedabad'), 'Ahmedabad');
  });

  testWidgets(
      'LocationPickerSheet renders Popular cities, All cities, search filter, and Use current location',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () async {
                picked = await showRentiqLocationPicker(
                  ctx,
                  currentCity: 'Bengaluru',
                  detectLocationOverride: () async => const DetectedLocation(
                    latitude: 23.0225,
                    longitude: 72.5714,
                    city: 'Ahmedabad',
                    locality: 'Navrangpura',
                    state: 'Gujarat',
                    displayAddress: 'Navrangpura, Ahmedabad, India',
                  ),
                );
              },
              child: const Text('Open Location'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Location'));
    await tester.pumpAndSettle();

    expect(find.text('Location'), findsOneWidget);
    expect(find.text('Use current location'), findsOneWidget);
    expect(find.text('Popular cities'), findsOneWidget);
    expect(find.text('All cities'), findsOneWidget);
    expect(find.text('Delhi NCR'), findsOneWidget);
    expect(find.text('Mumbai'), findsOneWidget);

    // Search filters both lists live
    await tester.enterText(find.byType(TextField), 'ahm');
    await tester.pumpAndSettle();
    expect(find.text('Ahmedabad'), findsWidgets);

    // Tap Use current location returns detected city
    await tester.tap(find.text('Use current location'));
    await tester.pumpAndSettle();
    expect(picked, 'Ahmedabad');
  });
}
