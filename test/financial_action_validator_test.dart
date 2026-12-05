import 'package:flutter_test/flutter_test.dart';
import 'package:vitt_app/core/services/financial_action_validator.dart';
void main() {
  final valid = {'amount': 125.50, 'description': 'Groceries', 'type': 'expense', 'date': '2026-09-12'};
  test('valid proposed transaction may be presented for confirmation', () => expect(FinancialActionValidator.validate('add_transaction', valid), isNull));
  test('nonfinite negative and malformed amounts never pass', () {
    for (final value in [double.nan, double.infinity, -1, 0, '₹1,000', 'NaN', 1e15]) {
      expect(FinancialActionValidator.validate('add_transaction', {...valid, 'amount': value}), isNotNull);
    }
  });
  test('invalid directions and impossible dates fail', () {
    expect(FinancialActionValidator.validate('add_transaction', {...valid, 'type': 'transfer'}), isNotNull);
    expect(FinancialActionValidator.validate('add_transaction', {...valid, 'date': '2026-02-31'}), isNotNull);
  });
  test('unrecognized and nested checklist actions are denied', () {
    expect(FinancialActionValidator.validate('execute_sql', valid), isNotNull);
    expect(FinancialActionValidator.validate('checklist', {'approved_items': [{'type': 'checklist', 'data': {}}]}), isNotNull);
  });
  test('category alone cannot stand in for a required description or name', () {
    final noDescription = {...valid}..remove('description');
    expect(FinancialActionValidator.validate('add_transaction', {...noDescription, 'category': 'Food'}), isNotNull);
    expect(FinancialActionValidator.validate('create_savings_goal', {'target_amount': 1000, 'category': 'Trip'}), isNotNull);
  });
}
