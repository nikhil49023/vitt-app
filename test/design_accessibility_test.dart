import 'package:flutter/material.dart';
import 'package:vitt_app/core/widgets/liquid_glass_container.dart';
import 'package:vitt_app/core/widgets/artha_loading_indicator.dart';
import 'package:vitt_app/core/widgets/rangoli_background.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:vitt_app/core/widgets/vitt_animate.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitt_app/core/services/interaction_preferences.dart';
import 'package:vitt_app/core/theme/app_theme.dart';
import 'package:vitt_app/core/widgets/fade_indexed_stack.dart';
import 'package:vitt_app/core/widgets/interactive_haptic_widgets.dart';
import 'package:vitt_app/core/widgets/sovereign_app_logo.dart';
import 'package:vitt_app/core/widgets/vitt_splash_screen.dart';
import 'package:vitt_app/features/plan/plan_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
    await InteractionPreferences.instance.initialize();
  });

  testWidgets('tabs initialize only when visited; offscreen tickers pause', (
    tester,
  ) async {
    var secondBuilds = 0;
    Widget tabs(int index) => MaterialApp(
      home: FadeIndexedStack(
        index: index,
        children: [
          const Text('Home'),
          Builder(
            builder: (context) {
              secondBuilds++;
              return Text(
                'Advisor ticker ${TickerMode.valuesOf(context).enabled}',
              );
            },
          ),
        ],
      ),
    );
    await tester.pumpWidget(tabs(0));
    expect(secondBuilds, 0);
    await tester.pumpWidget(tabs(1));
    await tester.pumpAndSettle();
    expect(find.text('Advisor ticker true'), findsOneWidget);
    await tester.pumpWidget(tabs(0));
    await tester.pumpAndSettle();
    expect(
      find.text('Advisor ticker false', skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets(
    'reduced motion shows content immediately without freezing active tickers',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: FadeIndexedStack(
              index: 0,
              children: [
                Builder(
                  builder: (context) => SlideFadeItem(
                    child: Text(
                      'Visible ${TickerMode.valuesOf(context).enabled}',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Visible true'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(FadeIndexedStack),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'reduced motion renders delayed effects at their final value and never loops',
    (tester) async {
      var started = false;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Builder(
              builder: (context) => const Text('Ready now')
                  .vittAnimate(
                    context,
                    onPlay: (controller) {
                      started = true;
                      controller.repeat();
                    },
                  )
                  .fadeIn(delay: const Duration(seconds: 1)),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));
      final animation = tester.widget<Animate>(find.byType(Animate));
      expect(animation.value, 1);
      expect(animation.autoPlay, false);
      expect(started, false);
      expect(tester.hasRunningAnimations, false);
    },
  );

  testWidgets('decorative and loading loops stop under reduced motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Column(
            children: [
              PulseGlowContainer(
                glowColor: Colors.green,
                child: Text('Capture ready'),
              ),
              LiquidGlassContainer(
                borderRadius: 12,
                isDark: false,
                child: Text('Plan'),
              ),
              VittLoadingIndicator(),
              AnimatedRangoliBackground(child: Text('Background')),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1));
    expect(tester.hasRunningAnimations, false);
    expect(find.text('Capture ready'), findsOneWidget);
  });

  testWidgets('amount uses exact new financial value during transitions', (
    tester,
  ) async {
    Widget amount(int value) => MaterialApp(
      home: AnimatedNumberText(value: value, prefix: '₹'),
    );
    await tester.pumpWidget(amount(100));
    await tester.pumpWidget(amount(250));
    expect(find.text('₹250'), findsOneWidget);
    expect(find.text('₹100'), findsNothing);
  });

  testWidgets('disabled haptics emit no platform vibration', (tester) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    await InteractionPreferences.instance.setHapticsEnabled(false);
    HapticHelper.selection();
    await HapticHelper.success();
    await HapticHelper.error();
    expect(
      calls.where((call) => call.method == 'HapticFeedback.vibrate'),
      isEmpty,
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
  });

  testWidgets('brand reveal reaches its final mark and stops after 300 ms', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: VittBrandReveal())),
    );
    await tester.pump(const Duration(milliseconds: 350));
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(VittBrandReveal),
        matching: find.byType(CustomPaint),
      ),
    );
    expect((paint.painter as VittMarkPainter).progress, 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('brand reveal is immediate with system or app reduced motion', (
    tester,
  ) async {
    for (final system in [true, false]) {
      await InteractionPreferences.instance.setReduceMotion(!system);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: system),
            child: const Scaffold(body: VittBrandReveal()),
          ),
        ),
      );
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(VittBrandReveal),
          matching: find.byType(CustomPaint),
        ),
      );
      expect((paint.painter as VittMarkPainter).progress, 1);
      expect(tester.hasRunningAnimations, isFalse);
    }
  });

  testWidgets('splash completes on its first frame', (tester) async {
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: VittSplashScreen(
          onInitializationComplete: () => completed = true,
        ),
      ),
    );
    expect(completed, isTrue);
  });

  for (final dark in [false, true]) {
    testWidgets(
      'Plan at 200% type has no layout overflow, ${dark ? 'dark' : 'light'}',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: const PlanScreen(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Budgets'),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Budgets'), findsOneWidget);
        await expectLater(
          find.byType(PlanScreen),
          matchesGoldenFile(
            'goldens/plan_${dark ? 'dark' : 'light'}_large.png',
          ),
        );
      },
    );
  }

  testWidgets('brand mark stays readable at launcher sizes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: const ValueKey('brand'),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final size in [24.0, 48.0, 96.0])
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: SovereignAppLogo(size: size),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await expectLater(
      find.byKey(const ValueKey('brand')),
      matchesGoldenFile('goldens/brand_sizes.png'),
    );
  });
}
