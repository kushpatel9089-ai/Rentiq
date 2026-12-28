import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rentiq/core/services/maintenance_provider.dart';
import 'package:rentiq/core/services/runtime_config_provider.dart';
import 'package:rentiq/features/maintenance/presentation/screens/maintenance_screen.dart';

void main() {
  test('RuntimeAppConfig parses maintenanceMessage and falls back safely', () {
    final custom = RuntimeAppConfig.fromMap({
      'emergencyMaintenance': true,
      'maintenanceMessage': 'Planned upgrade in progress.',
    });
    expect(custom.emergencyMaintenance, isTrue);
    expect(custom.maintenanceMessage, 'Planned upgrade in progress.');

    final blank = RuntimeAppConfig.fromMap({'emergencyMaintenance': false});
    expect(blank.emergencyMaintenance, isFalse);
    expect(blank.maintenanceMessage, kDefaultMaintenanceMessage);
  });

  testWidgets('MaintenanceScreen blocks back button, displays custom text, and triggers Retry',
      (tester) async {
    var retries = 0;
    const state = MaintenanceState(
      enabled: true,
      message: 'We are upgrading servers. Back shortly.',
      offlineError: true,
      feedbackMessage: 'No internet connection. Please check your connection and try again.',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MaintenanceScreen(
          state: state,
          onRetry: () => retries++,
        ),
      ),
    );

    expect(find.text('Under Maintenance'), findsOneWidget);
    expect(find.text('We are upgrading servers. Back shortly.'), findsOneWidget);
    expect(
      find.text('No internet connection. Please check your connection and try again.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);

    final popScope = tester.widget<PopScope>(find.byType(PopScope));
    expect(popScope.canPop, isFalse);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(retries, 1);
  });

  testWidgets('MaintenanceNotifier switches ON and OFF dynamically and tracks global flag',
      (tester) async {
    final container = ProviderContainer(
      overrides: [
        maintenanceProvider.overrideWith(
          () => MaintenanceNotifier(attachFirebase: false),
        ),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(maintenanceProvider.notifier);
    expect(container.read(maintenanceProvider).enabled, isFalse);
    expect(MaintenanceStateHolder.isActive, isFalse);

    notifier.applyForTest(enabled: true, message: 'Server upgrade');
    expect(container.read(maintenanceProvider).enabled, isTrue);
    expect(container.read(maintenanceProvider).message, 'Server upgrade');
    expect(MaintenanceStateHolder.isActive, isTrue);

    notifier.applyForTest(enabled: false);
    expect(container.read(maintenanceProvider).enabled, isFalse);
    expect(MaintenanceStateHolder.isActive, isFalse);

    // Offline error must never turn Maintenance Mode on.
    notifier.applyForTest(
      enabled: false,
      offlineError: true,
      feedbackMessage: 'No internet connection.',
    );
    expect(container.read(maintenanceProvider).enabled, isFalse);
    expect(container.read(maintenanceProvider).offlineError, isTrue);
  });
}
