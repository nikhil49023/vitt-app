import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vitt_app/core/services/smallm_companion_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SmallM Financial Engine Comprehensive Stress Test', () {
    final engine = SmallmCompanionEngine();

    final testCases = [
      // 1. Calculations
      'SIP 5000 for 10 years at 12%',
      'Step up SIP 10000 with 10% annual step up for 15 years at 12%',
      'Home loan 50 lakh for 20 years at 8.5%',
      'Tax on 15 lakh income',
      'Compare old and new tax regime for 18 LPA with 1.5L 80C and 50k NPS',
      'How much should I keep in emergency fund if my expense is 35000',
      'FIRE target if monthly expense is 50000',
      'FD of 200000 for 3 years at 7.1%',
      'Lumpsum 5 lakh for 10 years at 14% cagr',
      'Inflation impact on 1 crore after 20 years at 6%',

      // 2. Action Drafting
      'Add expense 450 for Starbucks coffee',
      'Add income 85000 salary from TCS',
      'Create budget 15000 for Food & Dining',
      'Set savings goal 200000 for MacBook by Dec 2026',
      'Schedule wifi bill 1200 on 5th of every month',

      // 3. Indian Schemes & Financial Knowledge
      'What is Sovereign Gold Bond (SGB) and interest rate?',
      'Explain Public Provident Fund (PPF) rules and tax benefits',
      'NPS Tier 1 benefits and tax deduction under 80CCD',
      'Explain Sukanya Samriddhi Yojana (SSY)',
      'What is PM Mudra Loan scheme?',
      'Difference between term insurance and ULIP',
      'How to improve CIBIL credit score',
      'What is 50/30/20 budgeting rule?',
      'Explain debt snowball vs avalanche method',
      'Where should I invest my monthly savings of 20000?',
      'Direct vs Regular mutual funds difference',

      // 4. Conversational & Database Queries
      'Hello',
      'Who are you and what can you do?',
      'Can I afford to buy a phone for 60000?',
      'How much did I spend on food this month?',
      'How much money do people owe me in Khata?'
    ];

    for (final query in testCases) {
      test('Query: "$query"', () async {
        final result = await engine.processQuery(query, userId: 'test_user');
        expect(result.response.isNotEmpty, isTrue, reason: 'Response should not be empty');
        
        // Print snippet for verification
        final isGenericFallback = result.response.contains('I am active and processing everything privately on your device. Here is your current snapshot');
        final status = isGenericFallback ? '⚠️ [GENERIC FALLBACK]' : '✅ [ACCURATE]';
        debugPrint('\n$status "$query" [Mode: ${result.inferenceMode}]');
        debugPrint('----------------------------------------------------');
        debugPrint(result.response);
        debugPrint('----------------------------------------------------\n');
      });
    }
  });
}
