import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitt_app/core/services/auth_service.dart';
import 'package:vitt_app/core/services/interaction_preferences.dart';
import 'package:vitt_app/core/theme/app_theme.dart';
import 'package:vitt_app/core/theme/sovereign_theme.dart';
import 'package:vitt_app/core/widgets/interactive_haptic_widgets.dart';
import 'package:vitt_app/core/widgets/vitt_design.dart';
import 'package:vitt_app/core/widgets/vitt_motion.dart';
import 'package:vitt_app/features/dashboard/sovereign_home.dart';
import 'package:vitt_app/features/ai_advisor/chat_screen.dart';
import 'package:vitt_app/features/transactions/sovereign_transactions.dart';
import 'package:vitt_app/features/plan/plan_screen.dart';
import 'package:vitt_app/features/budgets/budgets_screen.dart';
import 'package:vitt_app/features/goals/goals_screen.dart';
import 'package:vitt_app/features/payments/scheduled_payments_screen.dart';
import 'package:vitt_app/features/investment/investment_calculator_screen.dart';
import 'package:vitt_app/features/analytics/sovereign_analytics.dart';
import 'package:vitt_app/features/profile/profile_screen.dart';
import 'package:vitt_app/features/split/sovereign_split_lend.dart';
import 'package:vitt_app/features/auth/login_screen.dart';
import 'package:vitt_app/features/onboarding/onboarding_screen.dart';
import 'package:vitt_app/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({'app_tour_completed': true});
    authService = AuthService();
    await InteractionPreferences.instance.initialize();
    // Only platform boundaries are simulated. Production screens render their
    // actual empty records; no invented balances or transaction rows.
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.davidmartos96.sqflite_sqlcipher'),
      (call) async {
        switch (call.method) {
          case 'getDatabasesPath':
            return '/vitt-ui-test';
          case 'databaseExists':
            return false;
          case 'openDatabase':
            return {'id': 1};
          case 'query':
            final sql = (call.arguments as Map)['sql'] as String? ?? '';
            // Configuration reads represent the platform's effective connection
            // settings. Real SQLite durability is tested separately.
            const pragmas = {
              'journal_mode': 'wal',
              'synchronous': 2,
              'foreign_keys': 1,
              'busy_timeout': 5000,
            };
            final pragma = sql.replaceFirst('PRAGMA ', '').trim();
            if (pragmas.containsKey(pragma)) {
              return [
                {pragma: pragmas[pragma]},
              ];
            }
            if (sql.contains('user_version')) {
              return [
                {'user_version': 18},
              ];
            }
            if (sql.contains('as total_income')) {
              return [
                {'total_income': 0.0, 'total_expenses': 0.0},
              ];
            }
            return <Map<String, Object?>>[];
          case 'batch':
            return <Object>[];
          case 'insert':
            return 1;
          case 'update':
            return 0;
          default:
            return null;
        }
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => call.method == 'read' ? null : true,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.vitt/app_widget'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('vitt/notification_listener'),
      (_) async => false,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/local_auth'),
      (call) async =>
          call.method == 'getAvailableBiometrics' ? <String>[] : false,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.vitt/download_progress'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.vitt/aicore'),
      (_) async => null,
    );
    for (final (family, path) in [
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
      ('Lora_regular', 'assets/fonts/Lora-Regular.ttf'),
      ('Lora_500', 'assets/fonts/Lora-Medium.ttf'),
      ('Lora_600', 'assets/fonts/Lora-SemiBold.ttf'),
      ('Lora_700', 'assets/fonts/Lora-Bold.ttf'),
      ('PlusJakartaSans_regular', 'assets/fonts/PlusJakartaSans-Regular.ttf'),
      ('PlusJakartaSans_500', 'assets/fonts/PlusJakartaSans-Medium.ttf'),
      ('PlusJakartaSans_600', 'assets/fonts/PlusJakartaSans-SemiBold.ttf'),
      ('PlusJakartaSans_700', 'assets/fonts/PlusJakartaSans-Bold.ttf'),
      ('JetBrainsMono_regular', 'assets/fonts/JetBrainsMono-Regular.ttf'),
      ('JetBrainsMono_500', 'assets/fonts/JetBrainsMono-Medium.ttf'),
      ('JetBrainsMono_600', 'assets/fonts/JetBrainsMono-SemiBold.ttf'),
      ('JetBrainsMono_700', 'assets/fonts/JetBrainsMono-Bold.ttf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
  });

  Widget app(
    Widget screen, {
    bool dark = false,
    double scale = 1,
    bool motion = false,
    bool shell = false,
    int index = 0,
  }) => MaterialApp(
    theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        disableAnimations: !motion,
      ),
      child: child!,
    ),
    home: RepaintBoundary(
      key: const ValueKey('screen'),
      child: shell
          ? Scaffold(
              body: screen,
              bottomNavigationBar: VittNavigationBar(
                selectedIndex: index,
                onSelected: (_) {},
                labels: const [
                  'Home',
                  'Transactions',
                  'Plan',
                  'Advisor',
                  'Settings',
                ],
                icons: const [
                  Icons.home_outlined,
                  Icons.receipt_long_outlined,
                  Icons.pie_chart_outline,
                  Icons.chat_bubble_outline,
                  Icons.settings_outlined,
                ],
              ),
            )
          : screen,
    ),
  );

  Future<void> capture(WidgetTester tester, String name) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('screen')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('docs/design/screens/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  final screens = <(String, Widget, int)>[
    ('home', const SovereignHome(), 0),
    ('ledger', const SovereignTransactions(), 1),
    ('plan', const PlanScreen(), 2),
    ('advisor', const ChatScreen(), 3),
    ('budgets', const BudgetsScreen(), -1),
    ('goals', const GoalsScreen(), -1),
    ('payments', const ScheduledPaymentsScreen(), -1),
    ('calculators', const InvestmentCalculatorScreen(), -1),
    ('insights', const SovereignAnalyticsScreen(), -1),
    ('settings', const ProfileScreen(), 4),
    ('shared', const SovereignSplitLend(), -1),
    ('login', LoginScreen(onLoginSuccess: () {}), -1),
    ('welcome', OnboardingScreen(onComplete: () {}), -1),
  ];
  for (final dark in [false, true]) {
    for (final (name, screen, index) in screens) {
      testWidgets(
        '$name ${dark ? 'dark' : 'light'} renders without layout errors',
        (tester) async {
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            app(screen, dark: dark, shell: index >= 0, index: index),
          );
          await tester.pumpAndSettle(const Duration(milliseconds: 50));
          expect(tester.takeException(), isNull);
          await capture(tester, '$name-${dark ? 'dark' : 'light'}');
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }

  for (final (name, screen, index) in screens) {
    testWidgets('$name fits 320 px at 150% text', (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(screen, dark: true, scale: 1.5, shell: index >= 0, index: index),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final (tab, button, result) in [
    ('SIP', 'Calculate SIP Returns', 'SIP Projection'),
    ('FD', 'Calculate FD Maturity', 'FD Maturity'),
    ('EMI', 'Calculate EMI', 'EMI Breakdown'),
    ('RD', 'Calculate RD Maturity', 'RD Maturity'),
  ]) {
    testWidgets('$tab projection fits compact dark screens with large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(const InvestmentCalculatorScreen(), dark: true, scale: 1.5),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      final scroll = find
          .descendant(
            of: find.byType(SingleChildScrollView).first,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text(button),
        180,
        scrollable: scroll,
      );
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(result),
        180,
        scrollable: scroll,
      );
      await tester.drag(scroll, const Offset(0, -420));
      await tester.pumpAndSettle();
      expect(find.text(result), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'viewport reveals wait for visibility and complete after scrolling',
    (tester) async {
      await tester.pumpWidget(
        app(
          Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: const [
                  SizedBox(height: 900),
                  VittReveal(child: Text('Scroll reveals this')),
                ],
              ),
            ),
          ),
          motion: true,
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      var fade = tester.widget<FadeTransition>(
        find.descendant(
          of: find.byType(VittReveal),
          matching: find.byType(FadeTransition),
        ),
      );
      expect(fade.opacity.value, 0);
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      fade = tester.widget<FadeTransition>(
        find.descendant(
          of: find.byType(VittReveal),
          matching: find.byType(FadeTransition),
        ),
      );
      expect(fade.opacity.value, 1);
    },
  );

  testWidgets(
    'reduced motion reveals immediately and keeps tap actions usable',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: VittReveal(
              child: InteractiveBounce(
                onTap: () => taps++,
                child: const SizedBox(
                  width: 160,
                  height: 80,
                  child: Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(FadeTransition), findsNothing);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(tester.hasRunningAnimations, false);
    },
  );

  testWidgets('hover response settles and tap dispatches once', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      app(
        Scaffold(
          body: Center(
            child: InteractiveBounce(
              onTap: () => taps++,
              child: const SizedBox(
                width: 160,
                height: 80,
                child: Text('Hover me'),
              ),
            ),
          ),
        ),
        motion: true,
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(10, 10));
    await mouse.moveTo(tester.getCenter(find.text('Hover me')));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, false);
    await tester.tap(find.text('Hover me'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    await mouse.removePointer();
  });

  test('brand primary button pairs have readable contrast', () {
    double contrast(Color a, Color b) {
      final first = a.computeLuminance(), second = b.computeLuminance();
      return (first > second ? first + .05 : second + .05) /
          (first > second ? second + .05 : first + .05);
    }

    expect(
      contrast(SovereignTheme.citron, SovereignTheme.ink),
      greaterThan(4.5),
    );
    expect(
      contrast(SovereignTheme.deepForest, SovereignTheme.onInk),
      greaterThan(4.5),
    );
  });
}
