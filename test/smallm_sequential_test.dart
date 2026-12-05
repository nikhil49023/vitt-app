// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:vitt_app/core/services/smallm_companion_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Smallm Multi-Turn Sequential Questions Test Suite', () {
    final engine = SmallmCompanionEngine();
    const testUserId = 'test_user_sequential';

    test('Sequence 1: Multi-Turn SIP Exploration', () async {
      print('\n================ SEQUENCE 1: MULTI-TURN SIP ================');

      // Turn 1
      final turn1 = await engine.processQuery(
        'Calculate SIP of ₹5000 for 5 years at 12%',
        userId: testUserId,
      );
      expect(turn1.response, contains('₹5,000'));
      expect(turn1.response, contains('5 years'));
      expect(turn1.response, contains('12.0%'));
      print('\nTurn 1: "Calculate SIP of ₹5000 for 5 years at 12%"');
      print(turn1.response);

      // Turn 2: Follow-up changing only tenure
      final turn2 = await engine.processQuery(
        'What if I increase it to 10 years?',
        userId: testUserId,
      );
      expect(turn2.response, contains('₹5,000')); // Preserved
      expect(turn2.response, contains('10 years')); // Updated
      expect(turn2.response, contains('12.0%')); // Preserved
      expect(turn2.response, contains('6,00,000')); // Invested: 5k * 120
      print('\nTurn 2: "What if I increase it to 10 years?"');
      print(turn2.response);

      // Turn 3: Follow-up changing only monthly investment
      final turn3 = await engine.processQuery(
        'And what if I invest ₹10,000 monthly?',
        userId: testUserId,
      );
      expect(turn3.response, contains('₹10,000')); // Updated
      expect(turn3.response, contains('10 years')); // Preserved
      expect(turn3.response, contains('12.0%')); // Preserved
      expect(turn3.response, contains('12,00,000')); // Invested: 10k * 120
      print('\nTurn 3: "And what if I invest ₹10,000 monthly?"');
      print(turn3.response);

      // Turn 4: Follow-up changing only expected rate
      final turn4 = await engine.processQuery(
        'What if expected return is 14%?',
        userId: testUserId,
      );
      expect(turn4.response, contains('₹10,000')); // Preserved
      expect(turn4.response, contains('10 years')); // Preserved
      expect(turn4.response, contains('14.0%')); // Updated
      print('\nTurn 4: "What if expected return is 14%?"');
      print(turn4.response);
    });

    test('Sequence 2: Multi-Turn Loan EMI Exploration', () async {
      print('\n================ SEQUENCE 2: MULTI-TURN EMI ================');

      // Turn 1
      final turn1 = await engine.processQuery(
        'What is my EMI for ₹20 lakh loan at 8.5% for 20 years?',
        userId: testUserId,
      );
      expect(turn1.response, contains('₹20,00,000'));
      expect(turn1.response, contains('8.50%'));
      expect(turn1.response, contains('20 years'));
      print('\nTurn 1: "What is my EMI for ₹20 lakh loan at 8.5% for 20 years?"');
      print(turn1.response);

      // Turn 2: Follow-up changing only interest rate
      final turn2 = await engine.processQuery(
        'What if the rate is 9.5%?',
        userId: testUserId,
      );
      expect(turn2.response, contains('₹20,00,000')); // Preserved
      expect(turn2.response, contains('9.50%')); // Updated
      expect(turn2.response, contains('20 years')); // Preserved
      print('\nTurn 2: "What if the rate is 9.5%?"');
      print(turn2.response);

      // Turn 3: Follow-up changing tenure to 15 years
      final turn3 = await engine.processQuery(
        'And if tenure is 15 years?',
        userId: testUserId,
      );
      expect(turn3.response, contains('₹20,00,000')); // Preserved
      expect(turn3.response, contains('9.50%')); // Preserved
      expect(turn3.response, contains('15 years')); // Updated
      print('\nTurn 3: "And if tenure is 15 years?"');
      print(turn3.response);
    });

    test('Sequence 3: Multi-Turn Tax Slabs & Regime Comparison', () async {
      print('\n================ SEQUENCE 3: MULTI-TURN TAX ================');

      // Turn 1
      final turn1 = await engine.processQuery(
        'Compare old vs new tax regime for 15 lakh income',
        userId: testUserId,
      );
      expect(turn1.response, contains('tax-year rules are verified'));
      print('\nTurn 1: "Compare old vs new tax regime for 15 lakh income"');
      print(turn1.response);

      // Turn 2: Follow-up with specific 80C and 80D deductions
      final turn2 = await engine.processQuery(
        'What if I have 80C deduction of 1.5 lakh and 80D of 50k?',
        userId: testUserId,
      );
      expect(turn2.response, contains('tax-year rules are verified'));  // Preserved
      expect(turn2.actionTaken, false);
      print('\nTurn 2: "What if I have 80C deduction of 1.5 lakh and 80D of 50k?"');
      print(turn2.response);
    });
  });
}
