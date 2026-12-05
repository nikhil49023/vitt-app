import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitt_app/core/legal/legal_content.dart';
import 'package:vitt_app/core/services/ocr_privacy_service.dart';
import 'package:vitt_app/core/services/consent_service.dart';
import 'package:vitt_app/core/services/notification_transaction_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('vitt/privacy'),
          (call) async {
            calls.add(call);
            return null;
          },
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('vitt/notification_listener'),
          (call) async {
            calls.add(call);
            return true;
          },
        );
  });
  test(
    'OCR never initializes without separate current consent, including after revocation',
    () async {
      await ConsentService().record('terms', true);
      await expectLater(
        OcrPrivacyService.initializeIfConsented(),
        throwsStateError,
      );
      expect(calls, isEmpty);
      await ConsentService().record('ocr_diagnostics', true);
      await OcrPrivacyService.initializeIfConsented();
      expect(calls.single.method, 'initializeOcr');
      await OcrPrivacyService.disable();
      expect(calls.last.arguments['allowed'], false);
      await expectLater(
        OcrPrivacyService.initializeIfConsented(),
        throwsStateError,
      );
      expect(calls.where((c) => c.method == 'initializeOcr'), hasLength(1));
    },
  );
  testWidgets('declining OCR does not initialize an optional SDK', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => OcrPrivacyService.request(context),
              child: const Text('Receipt'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Receipt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(await ConsentService().isCurrent('ocr_diagnostics'), false);
  });
  test('consent is purpose-specific and versioned', () async {
    final consent = ConsentService();
    expect(await consent.isCurrent('notification_access'), isFalse);
    await consent.record('terms', true);
    expect(await consent.isCurrent('terms'), isTrue);
    expect(await consent.isCurrent('notification_access'), isFalse);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('consent_terms_version', 'old');
    expect(await consent.isCurrent('terms'), isFalse);
    expect(
      prefs.getStringList('consent_history')!.single,
      contains(LegalContent.version),
    );
  });
  Future<void> openDisclosure(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  NotificationTransactionService().requestAccess(context),
              child: const Text('Set up capture'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Set up capture'));
    await tester.pumpAndSettle();
    expect(find.text(LegalContent.notificationDisclosure), findsOneWidget);
  }

  testWidgets('Not now never enables capture or opens Android settings', (
    tester,
  ) async {
    await openDisclosure(tester);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(await ConsentService().isCurrent('notification_access'), isFalse);
  });
  testWidgets('explicit consent is saved before Android settings opens', (
    tester,
  ) async {
    await openDisclosure(tester);
    await tester.tap(find.text('Agree and continue'));
    await tester.pumpAndSettle();
    expect(await ConsentService().isCurrent('notification_access'), isTrue);
    expect(calls.map((c) => c.method), [
      'setCaptureConsent',
      'openListenerSettings',
    ]);
    expect(calls.first.arguments['version'], LegalContent.version);
    expect(await ConsentService().isCurrent('terms'), isFalse);
  });
}
