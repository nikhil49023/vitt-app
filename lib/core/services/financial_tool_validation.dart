/// Bounded input contract shared by the agent and deterministic calculators.
/// Returns a recoverable error instead of silently substituting zero/defaults.
class FinancialToolValidation {
  static String? validate(String tool, Map<String, dynamic> args) {
    const requiredNumbers = {
      'calculate_sip': [
        'monthly_investment',
        'expected_rate',
        'duration_months',
      ],
      'calculate_emi': ['principal', 'annual_rate', 'tenure_months'],
      'calculate_compound_interest': ['principal', 'rate', 'years'],
      'calculate_fire_number': ['annual_expenses'],
      'calculate_emergency_fund': ['monthly_expenses', 'current_savings'],
      'calculate_savings_rate': ['income', 'expenses'],
      'project_net_worth': [
        'current_net_worth',
        'monthly_savings',
        'expected_return_rate',
        'years',
      ],
      'calculate_debt_payoff': ['extra_payment'],
      'calculate_dscr': [
        'net_operating_income',
        'annual_interest',
        'annual_principal',
      ],
    };
    const aliases = {
      'monthly_investment': 'principal',
      'expected_rate': 'rate',
      'duration_months': 'tenure_months',
      'annual_rate': 'rate',
    };
    for (final key in requiredNumbers[tool] ?? <String>[]) {
      final value = args[key] ?? args[aliases[key]];
      final number = num.tryParse(value?.toString() ?? '');
      if (number == null || !number.isFinite || number.abs() > 1e12) {
        return 'Provide a finite numeric $key before calculating.';
      }
    }
    for (final entry in args.entries) {
      final key = entry.key;
      final value = entry.value;
      if (value is String && value.length > 1000) return '$key is too long.';
      if (value is List && value.length > 100) {
        return '$key exceeds the 100-item limit.';
      }
      final number = num.tryParse(value.toString());
      if (number == null) continue;
      if (!number.isFinite || number.abs() > 1e12) {
        return '$key is outside the supported range.';
      }
      if (key.contains('rate') && (number < 0 || number > 100)) {
        return '$key must be between 0 and 100 percent.';
      }
      if (key.contains('months') ||
          key == 'years' ||
          key == 'times_compounded') {
        if (number <= 0 ||
            (key != 'years' && number != number.roundToDouble()) ||
            number > (key == 'years' ? 100 : 1200)) {
          return '$key must be a positive supported duration.';
        }
      }
      if (!{'current_net_worth', 'monthly_savings'}.contains(key) &&
          number < 0) {
        return '$key cannot be negative.';
      }
    }
    if (tool == 'calculate_compound_interest' &&
        args.containsKey('times_compounded') &&
        ![4, 12].contains(num.tryParse(args['times_compounded'].toString()))) {
      return 'Use 4 (quarterly) or 12 (monthly) compounding periods.';
    }
    if (tool == 'calculate_savings_rate' &&
        (num.tryParse(args['income'].toString()) ?? 0) <= 0) {
      return 'Income must be greater than zero.';
    }
    if (tool == 'calculate_fire_number' &&
        (num.tryParse((args['withdrawal_rate'] ?? 4).toString()) ?? 0) <= 0) {
      return 'Withdrawal rate must be greater than zero.';
    }
    if (tool == 'query_local_transactions') {
      final limit = num.tryParse((args['limit'] ?? 50).toString());
      final offset = num.tryParse((args['offset'] ?? 0).toString());
      if (limit == null ||
          limit < 1 ||
          limit > 100 ||
          limit != limit.roundToDouble() ||
          offset == null ||
          offset < 0 ||
          offset != offset.roundToDouble()) {
        return 'Use an integer limit of 1–100 and a nonnegative offset.';
      }
    }
    if (tool == 'calculate_debt_payoff') {
      if (args['debts'] is! List || (args['debts'] as List).isEmpty) {
        return 'Provide a list of debts.';
      }
      for (final debt in args['debts'] as List) {
        if (debt is! Map) {
          return 'Each debt must include balance, rate, and min_payment.';
        }
        for (final field in ['balance', 'rate', 'min_payment']) {
          final number = num.tryParse(debt[field]?.toString() ?? '');
          if (number == null ||
              !number.isFinite ||
              number < 0 ||
              number > 1e12) {
            return 'Debt $field must be a finite nonnegative number.';
          }
        }
        if ((num.tryParse(debt['min_payment'].toString()) ?? 0) <= 0) {
          return 'Debt minimum payments must be positive.';
        }
        if ((num.tryParse(debt['rate'].toString()) ?? 0) > 100) {
          return 'Debt rates must be between 0 and 100 percent.';
        }
      }
    }
    if (tool == 'calculate_tax_savings') {
      return 'Tax comparisons are unavailable until the tax-year rules are verified. Use a current official tax calculator.';
    }
    return null;
  }
}
