import 'dart:convert';
import 'financial_tool_validation.dart';
import 'financial_action_validator.dart';

/// The advisor's public tool allowlist, independent of inference backend.
class AgentToolContract {
  static const Map<String, Map<String, dynamic>> schemas = {
    // === Financial Calculators ===
    'calculate_sip': {
      'description':
          'Calculate SIP (Systematic Investment Plan) returns with compound interest',
      'args': {
        'monthly_investment': 'number',
        'expected_rate': 'number (annual %)',
        'duration_months': 'integer',
      },
    },
    'calculate_emi': {
      'description': 'Calculate EMI (Equated Monthly Installment) for a loan',
      'args': {
        'principal': 'number',
        'annual_rate': 'number (annual %)',
        'tenure_months': 'integer',
      },
    },
    'calculate_compound_interest': {
      'description': 'Calculate compound interest / Fixed Deposit maturity',
      'args': {
        'principal': 'number',
        'rate': 'number (annual %)',
        'years': 'number',
        'times_compounded': 'integer (12=monthly, 4=quarterly)',
      },
    },
    'calculate_fire_number': {
      'description':
          'Calculate FIRE (Financial Independence Retire Early) number',
      'args': {
        'annual_expenses': 'number',
        'withdrawal_rate': 'number (default 4.0)',
      },
    },
    'calculate_emergency_fund': {
      'description':
          'Check emergency fund status against target months of expenses',
      'args': {
        'monthly_expenses': 'number',
        'current_savings': 'number',
        'target_months': 'integer (default 6)',
      },
    },
    'calculate_savings_rate': {
      'description': 'Calculate savings rate from income and expenses',
      'args': {'income': 'number', 'expenses': 'number'},
    },
    'calculate_debt_payoff': {
      'description':
          'Calculate debt payoff timeline with avalanche and snowball strategies',
      'args': {
        'debts': 'list of {name, balance, rate, min_payment}',
        'extra_payment': 'number',
      },
    },
    'project_net_worth': {
      'description': 'Project net worth growth over time with monthly savings',
      'args': {
        'current_net_worth': 'number',
        'monthly_savings': 'number',
        'expected_return_rate': 'number (annual %)',
        'years': 'integer',
      },
    },

    // === Scenario Analysis ===

    // === Data & Search ===
    'query_local_transactions': {
      'description': 'Query local SQLite transactions with filters',
      'args': {
        'limit': 'integer',
        'offset': 'integer',
        'category': 'string (optional)',
        'type': 'string (expense/income, optional)',
        'start_date': 'YYYY-MM-DD (optional)',
        'end_date': 'YYYY-MM-DD (optional)',
      },
    },
    'get_local_spending_summary': {
      'description': 'Get total income and expenses summary',
      'args': {
        'start_date': 'YYYY-MM-DD (optional)',
        'end_date': 'YYYY-MM-DD (optional)',
      },
    },
    'get_local_category_breakdown': {
      'description': 'Get spending breakdown by category',
      'args': {
        'start_date': 'YYYY-MM-DD (optional)',
        'end_date': 'YYYY-MM-DD (optional)',
      },
    },

    // === Actions (require confirmation) ===
    'add_transaction': {
      'description':
          'Add a new expense or income transaction (requires user confirmation)',
      'args': {
        'amount': 'number',
        'description': 'string',
        'category': 'string',
        'type': 'string (expense/income)',
        'date': 'YYYY-MM-DD (optional)',
      },
    },
    'create_budget': {
      'description':
          'Create a monthly/weekly/yearly budget for a category (requires user confirmation)',
      'args': {
        'category': 'string',
        'amount': 'number',
        'period': 'string (monthly/weekly/yearly)',
      },
    },
    'create_savings_goal': {
      'description':
          'Create a savings goal with target amount and deadline (requires user confirmation)',
      'args': {
        'name': 'string',
        'target_amount': 'number',
        'deadline': 'YYYY-MM-DD (optional)',
      },
    },
    'create_scheduled_payment': {
      'description':
          'Schedule a recurring payment (requires user confirmation)',
      'args': {
        'name': 'string',
        'amount': 'number',
        'category': 'string',
        'due_date': 'YYYY-MM-DD',
        'frequency': 'string (monthly/weekly/yearly/once)',
      },
    },
  };

  static String? validate(String tool, Map<String, dynamic> args) {
    final schema = schemas[tool];
    if (schema == null) return 'unknown_tool';
    final fields = (schema['args'] as Map<String, dynamic>).keys.toSet();
    const aliases = {'principal', 'rate', 'tenure_months'};
    for (final key in args.keys) {
      if (!fields.contains(key) &&
          !(tool == 'calculate_sip' && aliases.contains(key)) &&
          !(tool == 'calculate_emi' && key == 'rate')) {
        return 'Unsupported argument: $key';
      }
    }
    if (!_bounded(args, 0)) {
      return 'Arguments exceed supported size or numeric bounds.';
    }
    for (final entry in (schema['args'] as Map<String, dynamic>).entries) {
      final value = args[entry.key];
      if (value == null) continue;
      final type = entry.value.toString();
      if (type.startsWith('number') || type.startsWith('integer')) {
        final number = num.tryParse(value.toString());
        if (number == null ||
            !number.isFinite ||
            (type.startsWith('integer') && number != number.roundToDouble())) {
          return 'Provide a valid ${entry.key}.';
        }
      } else if (type.startsWith('string') && value is! String) {
        return '${entry.key} must be a string.';
      }
    }
    for (final key in ['start_date', 'end_date']) {
      if (args[key] != null && !_validDate(args[key])) {
        return 'Use a valid YYYY-MM-DD $key.';
      }
    }
    if (args['start_date'] != null &&
        args['end_date'] != null &&
        (args['start_date'] as String).compareTo(args['end_date'] as String) >
            0) {
      return 'Start date must precede end date.';
    }
    if (tool == 'query_local_transactions' &&
        args['type'] != null &&
        !{'income', 'expense'}.contains(args['type'])) {
      return 'Type must be income or expense.';
    }
    if (FinancialActionValidator.writes.contains(tool)) {
      return FinancialActionValidator.validate(tool, args);
    }
    return FinancialToolValidation.validate(tool, args);
  }

  static bool _validDate(Object? value) {
    if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return false;
    }
    final parsed = DateTime.tryParse(value);
    return parsed != null && parsed.toIso8601String().substring(0, 10) == value;
  }

  static bool _bounded(Object? value, int depth) {
    if (depth > 12) return false;
    if (value is num) return value.isFinite && value.abs() <= 1e12;
    if (value is String) return value.length <= 1000;
    if (value is List) {
      return value.length <= 100 && value.every((v) => _bounded(v, depth + 1));
    }
    if (value is Map) {
      return value.length <= 64 &&
          value.entries.every(
            (e) =>
                e.key is String &&
                (e.key as String).length <= 100 &&
                _bounded(e.value, depth + 1),
          );
    }
    return value == null || value is bool;
  }
}

class AgentToolCall {
  final String tool;
  final Map<String, dynamic> args;
  const AgentToolCall(this.tool, this.args);
}

/// Absent intent and invalid intent are deliberately different outcomes.
class ToolCallParseResult {
  final AgentToolCall? call;
  final String? error;
  final bool hasIntent;
  const ToolCallParseResult.absent()
    : call = null,
      error = null,
      hasIntent = false;
  const ToolCallParseResult.invalid(this.error) : call = null, hasIntent = true;
  const ToolCallParseResult.valid(this.call) : error = null, hasIntent = true;
}

class AgentToolParser {
  static const marker = 'TOOL_CALL:';
  static const maxOutputChars = 65536;

  /// Scan balanced JSON, accounting for escaped quotes, arrays and nesting.
  static ToolCallParseResult parse(String response) {
    if (response.length > maxOutputChars) {
      return const ToolCallParseResult.invalid('output_limit');
    }
    final index = response.indexOf(marker);
    if (index < 0) return const ToolCallParseResult.absent();
    var start = index + marker.length;
    while (start < response.length && response[start].trim().isEmpty) {
      start++;
    }
    if (start == response.length || response[start] != '{') {
      return const ToolCallParseResult.invalid('incomplete_tool_call');
    }
    final stack = <String>[];
    var quoted = false;
    var escaped = false;
    var end = -1;
    for (var i = start; i < response.length; i++) {
      final c = response[i];
      if (quoted) {
        if (escaped) {
          escaped = false;
        } else if (c == r'\') {
          escaped = true;
        } else if (c == '"') {
          quoted = false;
        }
      } else if (c == '"') {
        quoted = true;
      } else if (c == '{' || c == '[') {
        stack.add(c);
        if (stack.length > 16) {
          return const ToolCallParseResult.invalid('nesting_limit');
        }
      } else if (c == '}' || c == ']') {
        if (stack.isEmpty || stack.removeLast() != (c == '}' ? '{' : '[')) {
          return const ToolCallParseResult.invalid('malformed_tool_call');
        }
        if (stack.isEmpty) {
          end = i + 1;
          break;
        }
      }
    }
    if (end < 0) {
      return const ToolCallParseResult.invalid('incomplete_tool_call');
    }
    // No second action or prose after an execution request. A closing code fence is tolerated.
    final tail = response.substring(end).trim();
    if (tail.isNotEmpty && tail != '```') {
      return const ToolCallParseResult.invalid('multiple_or_trailing_output');
    }
    try {
      final decoded = jsonDecode(response.substring(start, end));
      if (decoded is! Map<String, dynamic> ||
          decoded.length != 2 ||
          decoded['tool'] is! String ||
          decoded['args'] is! Map<String, dynamic>) {
        return const ToolCallParseResult.invalid('invalid_tool_shape');
      }
      final tool = decoded['tool'] as String;
      final args = decoded['args'] as Map<String, dynamic>;
      final error = AgentToolContract.validate(tool, args);
      if (error != null) return ToolCallParseResult.invalid(error);
      return ToolCallParseResult.valid(AgentToolCall(tool, args));
    } catch (_) {
      return const ToolCallParseResult.invalid('malformed_tool_call');
    }
  }

  /// Never show incomplete action JSON in streamed answer text.
  static String displayText(String response) {
    final index = response.indexOf(marker);
    if (index >= 0) return response.substring(0, index).trimRight();
    for (var n = marker.length - 1; n > 0; n--) {
      if (response.endsWith(marker.substring(0, n))) {
        return response.substring(0, response.length - n);
      }
    }
    return response;
  }
}
