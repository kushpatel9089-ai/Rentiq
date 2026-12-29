import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentiq_admin/core/i18n/admin_strings.dart';
import 'package:rentiq_admin/core/services/admin_security.dart';
import 'package:rentiq_admin/core/theme/admin_theme.dart';
import 'package:rentiq_admin/core/utils/csv_export.dart';
import 'package:rentiq_admin/core/widgets/admin_shell.dart';
import 'package:rentiq_admin/core/widgets/admin_widgets.dart';
import 'package:rentiq_admin/features/auth/admin_auth_provider.dart';

class _FakeAdminAuthNotifier extends AdminAuthNotifier {
  @override
  AdminAuthState build() => const AdminAuthState(
        loading: false,
        isAllowed: true,
        roleLabel: 'Owner / Main Admin',
      );
}

void main() {
  group('Admin security & plain-language helpers', () {
    test('isAllowedAdminClaims blocks renters/providers and allows admin roles', () {
      expect(isAllowedAdminClaims(null), isFalse);
      expect(isAllowedAdminClaims({'role': 'user'}), isFalse);
      expect(isAllowedAdminClaims({'role': 'provider'}), isFalse);
      expect(isAllowedAdminClaims({'admin': true}), isTrue);
      expect(isAllowedAdminClaims({'role': 'super_admin'}), isTrue);
      expect(isAllowedAdminClaims({'role': 'kyc_officer'}), isTrue);
      expect(isAllowedAdminClaims({'role': 'finance_ops'}), isTrue);
      expect(isAllowedAdminClaims({'role': 'support_lead'}), isTrue);
    });

    test('AdminStrings formats rupees and masks sensitive numbers cleanly', () {
      expect(AdminStrings.formatRupees(1299), '₹1,299');
      expect(AdminStrings.maskNumber('123456789012'), '•••• 9012');
      expect(AdminStrings.maskNumber(''), 'Not added');
    });

    test('buildCsvContent escapes commas, quotes, and newlines safely', () {
      final csv = buildCsvContent(
        ['Order', 'Note'],
        [
          ['#RQ-101', 'Camera, "lens" kit\nurgent'],
        ],
      );
      expect(csv, contains('"#RQ-101"'.replaceAll('"', '')));
      expect(csv, contains('"Camera, ""lens"" kit\nurgent"'));
    });
  });

  testWidgets('PlainStatusChip displays plain label and icon', (tester) async {
    final s = AdminStrings({
      'status': {'pending': 'Waiting for approval'},
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AdminTheme.light,
        home: Scaffold(body: PlainStatusChip(rawStatus: 'pending', strings: s)),
      ),
    );
    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
  });

  testWidgets('confirmAction requires a reason when requireReason is true', (tester) async {
    ({bool confirmed, String reason})? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AdminTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () async {
                result = await AdminSecurity.confirmAction(
                  ctx,
                  title: 'Reject ID check?',
                  message: 'Write a reason.',
                  confirmLabel: 'Reject',
                  dangerous: true,
                  requireReason: true,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reject'));
    await tester.pump();
    expect(find.text('Please write a short reason first.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Blurry photo');
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    expect(result?.confirmed, isTrue);
    expect(result?.reason, 'Blurry photo');
  });

  testWidgets('AdminShell shows 4-tab bottom nav on phone and side menu on wide screens',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1440);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminAuthProvider.overrideWith(_FakeAdminAuthNotifier.new),
        ],
        child: const MaterialApp(
          home: AdminShell(
            location: '/',
            title: 'Home',
            helpText: 'Daily summary.',
            child: Center(child: Text('Body')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Wide desktop layout
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Approvals'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
