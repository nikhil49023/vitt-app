import 'agent_tool_contract.dart';

class DeterministicRoute {
  final AgentToolCall? call;
  final String? clarification;
  const DeterministicRoute.call(this.call) : clarification = null;
  const DeterministicRoute.clarify(this.clarification) : call = null;
}

/// Intentionally narrow: no inferred rates, amounts, dates or write actions.
/// Complex, multilingual and multi-intent requests continue to the model.
class DeterministicAdvisorRouter {
  static DeterministicRoute? route(String message) {
    final query = message.trim().toLowerCase();
    const reads = {
      'show my recent transactions': 'query_local_transactions',
      'show recent transactions': 'query_local_transactions',
      'show my spending summary': 'get_local_spending_summary',
      'spending summary': 'get_local_spending_summary',
      'show my spending by category': 'get_local_category_breakdown',
      'show spending by category': 'get_local_category_breakdown',
    };
    final read = reads[query];
    if (read != null) {
      return DeterministicRoute.call(
        AgentToolCall(
          read,
          read == 'query_local_transactions' ? {'limit': 20, 'offset': 0} : {},
        ),
      );
    }
    // e.g. "calculate SIP 5000 per month at 12% for 10 years".
    const amount = r'([0-9]+(?:,[0-9]{3})*(?:\.[0-9]+)?)';
    final sip = RegExp(
      '^(?:calculate )?sip (?:₹|rs\\.? ?|inr ?)?$amount (?:per month|monthly|/month) at $amount% for $amount (years?|months?)[.!?]?'
      r'$',
    ).firstMatch(query);
    if (sip != null) {
      final duration = _number(sip[3]!);
      final args = <String, dynamic>{
        'monthly_investment': _number(sip[1]!),
        'expected_rate': _number(sip[2]!),
        'duration_months': duration * (sip[4]!.startsWith('year') ? 12 : 1),
      };
      return _validated('calculate_sip', args);
    }
    // e.g. "calculate EMI for 120000 at 0% for 12 months".
    final emi = RegExp(
      '^(?:calculate )?emi (?:for |on )?(?:₹|rs\\.? ?|inr ?)?$amount at $amount% for $amount (years?|months?)[.!?]?'
      r'$',
    ).firstMatch(query);
    if (emi != null) {
      return _validated('calculate_emi', {
        'principal': _number(emi[1]!),
        'annual_rate': _number(emi[2]!),
        'tenure_months':
            _number(emi[3]!) * (emi[4]!.startsWith('year') ? 12 : 1),
      });
    }
    if (RegExp(r'^(?:calculate )?(?:sip|emi)[.!?]?$').hasMatch(query)) {
      return DeterministicRoute.clarify(
        query.contains('sip')
            ? 'Provide the monthly investment, annual return rate, and duration. For example: SIP 5000 per month at 12% for 10 years.'
            : 'Provide the loan principal, annual interest rate, and duration. For example: EMI for 120000 at 9% for 12 months.',
      );
    }
    return null;
  }

  static num _number(String text) => num.parse(text.replaceAll(',', ''));
  static DeterministicRoute _validated(String tool, Map<String, dynamic> args) {
    final error = AgentToolContract.validate(tool, args);
    return error == null
        ? DeterministicRoute.call(AgentToolCall(tool, args))
        : DeterministicRoute.clarify(error);
  }
}
