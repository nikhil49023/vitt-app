/// Validate proposed financial writes again at the user-confirmation boundary.
class FinancialActionValidator {
  static const writes = {
    'add_transaction',
    'create_budget',
    'create_savings_goal',
    'create_scheduled_payment',
  };
  static String? validate(String action, Map<String, dynamic> args) {
    if (action == 'checklist') {
      final items = args['approved_items'];
      if (items is! List || items.isEmpty || items.length > 20) {
        return 'Choose 1 to 20 actions.';
      }
      for (final item in items) {
        if (item is! Map ||
            item['type'] is! String ||
            item['data'] is! Map ||
            !writes.contains(item['type'])) {
          return 'Unsupported checklist action.';
        }
        final error = validate(
          item['type'] as String,
          Map<String, dynamic>.from(item['data'] as Map),
        );
        if (error != null) return error;
      }
      return null;
    }
    if (!writes.contains(action)) return 'Unsupported financial action.';
    final amount =
        args[action == 'create_savings_goal' ? 'target_amount' : 'amount'];
    final value = amount is num
        ? amount.toDouble()
        : double.tryParse(amount?.toString() ?? '');
    if (value == null || !value.isFinite || value <= 0 || value > 1e12) {
      return 'Enter a valid positive amount.';
    }
    final name = args[action == 'add_transaction' ? 'description' : 'name'];
    if (name is! String || name.trim().isEmpty || name.length > 300) {
      return 'A short description or name is required.';
    }
    if (action == 'add_transaction' &&
        !{'income', 'expense'}.contains(args['type'])) {
      return 'Choose income or expense.';
    }
    for (final key in ['date', 'deadline', 'due_date']) {
      final value = args[key];
      if (value != null) {
        final text = value.toString();
        final parsed = DateTime.tryParse(text);
        if (!RegExp(r'^\d{4}-\d{2}-\d{2}(?:T.*)?$').hasMatch(text) ||
            parsed == null ||
            parsed.toIso8601String().substring(0, 10) !=
                text.substring(0, 10)) {
          return 'Use a valid calendar date.';
        }
      }
    }
    if (action == 'create_scheduled_payment' && args['due_date'] == null) {
      return 'A payment due date is required.';
    }
    if (args['period'] != null &&
        !{'monthly', 'weekly', 'yearly'}.contains(args['period'])) {
      return 'Unsupported budget period.';
    }
    if (args['frequency'] != null &&
        !{
          'once',
          'daily',
          'weekly',
          'biweekly',
          'monthly',
          'quarterly',
          'yearly',
        }.contains(args['frequency'])) {
      return 'Unsupported payment frequency.';
    }
    return null;
  }
}
