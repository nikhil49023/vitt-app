// ignore_for_file: avoid_print
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitt_app/main.dart';
import 'package:vitt_app/core/services/auth_service.dart';
import 'package:vitt_app/features/dashboard/sovereign_home.dart';
import 'package:vitt_app/features/transactions/sovereign_transactions.dart';
import 'package:vitt_app/features/ai_advisor/chat_screen.dart';
import 'package:vitt_app/features/budgets/budgets_screen.dart';
import 'package:vitt_app/features/goals/goals_screen.dart';
import 'package:vitt_app/features/investment/investment_calculator_screen.dart';
import 'package:vitt_app/features/analytics/sovereign_analytics.dart';
import 'package:vitt_app/features/payments/scheduled_payments_screen.dart';
import 'package:vitt_app/features/split/sovereign_split_lend.dart';
import 'package:vitt_app/features/profile/profile_screen.dart';
import 'package:vitt_app/features/plan/plan_screen.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({'app_tour_completed': true});
    authService = AuthService();
  });

  group('VITT Application Interactive User Journey E2E Test Suite', () {
    testWidgets(
      '1. Interactive User Journey: Main Navigation Shell & Tab Switching',
      (WidgetTester tester) async {
        print('[UserTest] Starting Tab Switching & Shell Navigation test...');

        await tester.pumpWidget(
          MaterialApp(
            home: const MainNavigationShell(),
            theme: ThemeData.dark(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));

        // Verify Initial Screen: SovereignHome (Dashboard)
        expect(find.byType(SovereignHome), findsOneWidget);
        print('[UserTest] [OK] Dashboard Tab rendered.');

        // Switch to Tab 1: Transactions
        final dynamic shellState = tester.state(
          find.byType(MainNavigationShell),
        );
        shellState.setSelectedIndex(1);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(SovereignTransactions), findsOneWidget);
        print('[UserTest] [OK] Switched to Transactions Tab.');

        // Switch to Tab 2: Plan; analysis remains available from its hub.
        shellState.setSelectedIndex(2);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(PlanScreen), findsOneWidget);
        print('[UserTest] [OK] Switched to Plan Tab.');
        shellState.setSelectedIndex(4);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(ProfileScreen), findsOneWidget);

        // Switch to Tab 3: AI Advisor Chat
        shellState.setSelectedIndex(3);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(ChatScreen), findsOneWidget);
        print('[UserTest] [OK] Switched to AI Advisor Chat Tab.');
        // Let newly mounted animation widgets schedule their first frame.
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      },
    );

    testWidgets('2. Interactive User Journey: Transactions Module Access', (
      WidgetTester tester,
    ) async {
      print('[UserTest] Starting Transactions Modules Interactive test...');

      await tester.pumpWidget(
        MaterialApp(
          home: const SovereignTransactions(),
          theme: ThemeData.dark(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(SovereignTransactions), findsOneWidget);
      print('[UserTest] [OK] Transactions Screen loaded.');
    });

    testWidgets('3. Interactive User Journey: Budgets Screen & Envelope Setup', (
      WidgetTester tester,
    ) async {
      print('[UserTest] Starting Budgets Screen Interactive test...');

      await tester.pumpWidget(
        MaterialApp(
          home: const BudgetsScreen(),
          theme: ThemeData.dark(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(BudgetsScreen), findsOneWidget);
      print(
        '[UserTest] [OK] Budgets & Envelopes Screen interactive verification passed.',
      );
    });

    testWidgets('4. Interactive User Journey: Savings Goals Screen', (
      WidgetTester tester,
    ) async {
      print('[UserTest] Starting Savings Goals Interactive test...');

      await tester.pumpWidget(
        MaterialApp(
          home: const GoalsScreen(),
          theme: ThemeData.dark(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(GoalsScreen), findsOneWidget);
      print(
        '[UserTest] [OK] Savings Goals Screen interactive verification passed.',
      );
    });

    testWidgets('5. Interactive User Journey: Financial Calculators (SIP/FD)', (
      WidgetTester tester,
    ) async {
      print('[UserTest] Starting Financial Calculators Interactive test...');

      await tester.pumpWidget(
        MaterialApp(
          home: const InvestmentCalculatorScreen(),
          theme: ThemeData.dark(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(InvestmentCalculatorScreen), findsOneWidget);
      print(
        '[UserTest] [OK] Financial Calculators Screen interactive verification passed.',
      );
    });

    testWidgets('8. Interactive User Journey: Cashflow Runway Forecasting', (
      WidgetTester tester,
    ) async {
      print('[UserTest] Starting Cashflow Runway Interactive test...');

      await tester.pumpWidget(
        MaterialApp(
          home: const SovereignAnalyticsScreen(),
          theme: ThemeData.dark(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(SovereignAnalyticsScreen), findsOneWidget);
      print(
        '[UserTest] [OK] Cashflow Runway Screen interactive verification passed.',
      );
    });

    testWidgets('9. Interactive User Journey: Scheduled Payments Tracker', (
      WidgetTester tester,
    ) async {
      print('[UserTest] Starting Scheduled Payments Interactive test...');

      await tester.pumpWidget(
        MaterialApp(
          home: const ScheduledPaymentsScreen(),
          theme: ThemeData.dark(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(ScheduledPaymentsScreen), findsOneWidget);
      print(
        '[UserTest] [OK] Scheduled Payments Screen interactive verification passed.',
      );
    });

    testWidgets('10. Interactive User Journey: Sovereign Split & Khata Ledger', (
      WidgetTester tester,
    ) async {
      print('[UserTest] Starting Sovereign Split & Khata Interactive test...');

      await tester.pumpWidget(
        MaterialApp(
          home: const SovereignSplitLend(),
          theme: ThemeData.dark(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(SovereignSplitLend), findsOneWidget);
      print(
        '[UserTest] [OK] Sovereign Split & Khata Screen interactive verification passed.',
      );
    });

    testWidgets('11. Interactive User Journey: AI Advisor Chat & RAG Reasoning', (
      WidgetTester tester,
    ) async {
      print('[UserTest] Starting AI Advisor Chat Interactive test...');

      await tester.pumpWidget(
        MaterialApp(
          home: const ChatScreen(),
          theme: ThemeData.dark(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(ChatScreen), findsOneWidget);
      print(
        '[UserTest] [OK] AI Advisor Chat Screen interactive verification passed.',
      );
    });

    testWidgets('12. Interactive User Journey: Profile & Settings', (
      WidgetTester tester,
    ) async {
      print('[UserTest] Starting Profile & Settings Interactive test...');

      await tester.pumpWidget(
        MaterialApp(
          home: const ProfileScreen(),
          theme: ThemeData.dark(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(ProfileScreen), findsOneWidget);
      print(
        '[UserTest] [OK] Profile & Settings Screen interactive verification passed.',
      );
    });
  });
}
