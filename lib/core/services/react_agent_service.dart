import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'local_ai_service.dart';
import 'local_tools_service.dart';
import 'ai_agent_service.dart';

/// Dart-native ReAct (Reason + Act) Agent Loop.
/// Runs entirely on-device. The LLM reasons about which tool to call,
/// executes it, observes the result, and iterates until a final answer is ready.
///
/// Architecture:
///   User Query → LLM (reason) → TOOL_CALL? → execute tool → feed result back → LLM (observe) → final answer
///   This replaces the single-pass TOOL_CALL extraction with a proper agentic loop.
class ReActAgentService {
  ReActAgentService._internal();
  static final ReActAgentService _instance = ReActAgentService._internal();
  factory ReActAgentService() => _instance;

  final LocalToolsService _tools = LocalToolsService();
  final LocalAIService _ai = LocalAIService();

  /// Maximum ReAct iterations before forcing a final answer (prevents infinite loops)
  static const int maxIterations = 5;

  /// Tool registry: maps tool names to their schemas for the LLM prompt
  static const Map<String, Map<String, dynamic>> _toolSchemas = {
    // === Financial Calculators ===
    'calculate_sip': {
      'description': 'Calculate SIP (Systematic Investment Plan) returns with compound interest',
      'args': {'monthly_investment': 'number', 'expected_rate': 'number (annual %)', 'duration_months': 'integer'},
    },
    'calculate_emi': {
      'description': 'Calculate EMI (Equated Monthly Installment) for a loan',
      'args': {'principal': 'number', 'annual_rate': 'number (annual %)', 'tenure_months': 'integer'},
    },
    'calculate_compound_interest': {
      'description': 'Calculate compound interest / Fixed Deposit maturity',
      'args': {'principal': 'number', 'rate': 'number (annual %)', 'years': 'number', 'times_compounded': 'integer (12=monthly, 4=quarterly)'},
    },
    'calculate_fire_number': {
      'description': 'Calculate FIRE (Financial Independence Retire Early) number',
      'args': {'annual_expenses': 'number', 'withdrawal_rate': 'number (default 4.0)'},
    },
    'calculate_emergency_fund': {
      'description': 'Check emergency fund status against target months of expenses',
      'args': {'monthly_expenses': 'number', 'current_savings': 'number', 'target_months': 'integer (default 6)'},
    },
    'calculate_savings_rate': {
      'description': 'Calculate savings rate from income and expenses',
      'args': {'income': 'number', 'expenses': 'number'},
    },
    'calculate_debt_payoff': {
      'description': 'Calculate debt payoff timeline with avalanche and snowball strategies',
      'args': {'debts': 'list of {name, balance, rate, min_payment}', 'extra_payment': 'number'},
    },
    'project_net_worth': {
      'description': 'Project net worth growth over time with monthly savings',
      'args': {'current_net_worth': 'number', 'monthly_savings': 'number', 'expected_return_rate': 'number (annual %)', 'years': 'integer'},
    },
    'calculate_tax_savings': {
      'description': 'Compare old vs new Indian tax regime and recommend better option',
      'args': {'income': 'number', 'section80C': 'number', 'section80D': 'number', 'nps': 'number', 'homeLoanInterest': 'number'},
    },
    // === Scenario Analysis ===
    'run_sensitivity_analysis': {
      'description': 'Run sensitivity analysis on revenue/costs/interest for DSCR impact',
      'args': {'base_revenue': 'number', 'base_costs': 'number', 'loan_amount': 'number', 'interest_rate': 'number', 'loan_tenure_years': 'integer'},
    },
    'run_scenario_comparison': {
      'description': 'Compare optimistic/base/conservative/worst-case business scenarios',
      'args': {'base_revenue': 'number', 'base_costs': 'number', 'loan_amount': 'number', 'interest_rate': 'number', 'loan_tenure_years': 'integer'},
    },
    'run_cash_runway_analysis': {
      'description': 'Analyze cash runway under normal and stress scenarios',
      'args': {'initial_cash': 'number', 'monthly_revenue': 'number', 'monthly_costs': 'number', 'monthly_debt_service': 'number', 'growth_rate_pct': 'number'},
    },
    // === Data & Search ===
    'detect_spending_patterns': {
      'description': 'Detect spending patterns from transaction history (weekly, time-of-day, category heavy)',
      'args': {'transactions': 'list of transaction objects'},
    },
    'detect_subscriptions': {
      'description': 'Detect recurring subscriptions and habits from transactions',
      'args': {'transactions': 'list of transaction objects'},
    },
    'query_local_transactions': {
      'description': 'Query local SQLite transactions with filters',
      'args': {'limit': 'integer', 'offset': 'integer', 'category': 'string (optional)', 'type': 'string (expense/income, optional)', 'start_date': 'YYYY-MM-DD (optional)', 'end_date': 'YYYY-MM-DD (optional)'},
    },
    'get_local_spending_summary': {
      'description': 'Get total income and expenses summary',
      'args': {'start_date': 'YYYY-MM-DD (optional)', 'end_date': 'YYYY-MM-DD (optional)'},
    },
    'get_local_category_breakdown': {
      'description': 'Get spending breakdown by category',
      'args': {'start_date': 'YYYY-MM-DD (optional)', 'end_date': 'YYYY-MM-DD (optional)'},
    },

    // === Actions (require confirmation) ===
    'add_transaction': {
      'description': 'Add a new expense or income transaction (requires user confirmation)',
      'args': {'amount': 'number', 'description': 'string', 'category': 'string', 'type': 'string (expense/income)', 'date': 'YYYY-MM-DD (optional)'},
    },
    'create_budget': {
      'description': 'Create a monthly/weekly/yearly budget for a category (requires user confirmation)',
      'args': {'category': 'string', 'amount': 'number', 'period': 'string (monthly/weekly/yearly)'},
    },
    'create_savings_goal': {
      'description': 'Create a savings goal with target amount and deadline (requires user confirmation)',
      'args': {'name': 'string', 'target_amount': 'number', 'deadline': 'YYYY-MM-DD (optional)'},
    },
    'create_scheduled_payment': {
      'description': 'Schedule a recurring payment (requires user confirmation)',
      'args': {'name': 'string', 'amount': 'number', 'category': 'string', 'due_date': 'YYYY-MM-DD', 'frequency': 'string (monthly/weekly/yearly/once)'},
    },
  };

  /// Execute the ReAct loop for a user query.
  /// Returns the final AgentResponse after 0..maxIterations tool calls.
  Future<AgentResponse> run(
    String userQuery, {
    List<Map<String, dynamic>>? conversationHistory,
    Map<String, dynamic>? userContext,
    required String userId,
    void Function(String toolName)? onToolCall,
    void Function(String answer, {String? thinking, bool isFinal})? onProgress,
  }) async {
    debugPrint('[ReAct] Starting loop for: "$userQuery"');

    // Build the tool descriptions block for the system prompt
    final toolDescriptions = _buildToolDescriptions();

    // Conversation state for the LLM
    final List<Map<String, String>> messages = [];

    // Add system prompt with tool instructions
    messages.add({
      'role': 'system',
      'content': _buildReActSystemPrompt(toolDescriptions),
    });

    // Seed conversation history if available
    if (conversationHistory != null && conversationHistory.isNotEmpty) {
      final recentHistory = conversationHistory.length > 6
          ? conversationHistory.sublist(conversationHistory.length - 6)
          : conversationHistory;
      for (final msg in recentHistory) {
        messages.add({
          'role': msg['role'] == 'user' ? 'user' : 'assistant',
          'content': msg['content']?.toString() ?? '',
        });
      }
    }

    // Add current user query
    messages.add({'role': 'user', 'content': userQuery});

    // ReAct loop
    for (int iteration = 0; iteration < maxIterations; iteration++) {
      debugPrint('[ReAct] Iteration ${iteration + 1}/$maxIterations');

      // Build prompt from messages
      final prompt = _buildPromptFromMessages(messages);

      // Get LLM response
      String llmResponse = '';
      await _ai.generateResponse(
        prompt,
        onChunk: (chunk) {
          llmResponse += chunk;
          // Stream partial thinking to UI
          if (onProgress != null) {
            _parseAndStreamProgress(llmResponse, onProgress, false);
          }
        },
      );

      debugPrint('[ReAct] LLM response (${llmResponse.length} chars): ${llmResponse.substring(0, llmResponse.length.clamp(0, 200))}...');

      // Parse tool call from response
      final toolCall = _parseToolCallFromResponse(llmResponse);

      if (toolCall == null) {
        // No tool call — this is the final answer
        debugPrint('[ReAct] No tool call. Final answer at iteration ${iteration + 1}');
        final cleanAnswer = _extractFinalAnswer(llmResponse);

        if (onProgress != null) {
          onProgress(cleanAnswer, thinking: null, isFinal: true);
        }

        return AgentResponse(
          response: cleanAnswer,
          actionTaken: false,
          inferenceMode: 'local_react',
          tokensUsed: llmResponse.length ~/ 4,
        );
      }

      // Tool call detected — execute it
      final toolName = toolCall['tool'] as String;
      final toolArgs = toolCall['args'] as Map<String, dynamic>;

      debugPrint('[ReAct] Tool call: $toolName($toolArgs)');
      if (onToolCall != null) onToolCall(toolName);

      // Execute tool
      final toolResult = await _tools.executeTool(toolName, toolArgs);
      final resultJson = jsonEncode(toolResult);

      debugPrint('[ReAct] Tool result: ${resultJson.substring(0, resultJson.length.clamp(0, 300))}...');

      // Check if tool requires confirmation (action type)
      final requiresConfirmation = toolResult['requires_confirmation'] == true;
      if (requiresConfirmation) {
        // Return confirmation response — don't continue loop
        final confirmationMsg = toolResult['confirmation_message']?.toString() ?? 'Please confirm this action.';
        final actionType = toolResult['action_type']?.toString() ?? toolName;
        final actionData = Map<String, dynamic>.from(toolResult['action_data'] ?? {});

        return AgentResponse(
          response: confirmationMsg,
          actionTaken: false,
          needsConfirmation: true,
          actionType: actionType,
          actionData: actionData,
          inferenceMode: 'local_react',
        );
      }

      // Feed tool result back to LLM as observation
      messages.add({'role': 'assistant', 'content': llmResponse});
      messages.add({
        'role': 'user',
        'content': 'TOOL RESULT for $toolName:\n${_summarizeToolResult(toolResult)}\n\nNow provide your final answer to the user based on this result. Do NOT call another tool.',
      });

      // If last iteration, force final answer
      if (iteration == maxIterations - 1) {
        debugPrint('[ReAct] Max iterations reached. Forcing final answer.');

        final finalPrompt = _buildPromptFromMessages(messages);
        String finalResponse = '';
        await _ai.generateResponse(
          finalPrompt,
          onChunk: (chunk) {
            finalResponse += chunk;
          },
        );

        final cleanAnswer = _extractFinalAnswer(finalResponse);
        if (onProgress != null) {
          onProgress(cleanAnswer, thinking: null, isFinal: true);
        }

        return AgentResponse(
          response: cleanAnswer,
          actionTaken: false,
          inferenceMode: 'local_react',
        );
      }
    }

    // Should not reach here, but fallback
    return AgentResponse(
      response: 'I processed your request but could not generate a complete response. Please try again.',
      actionTaken: false,
      inferenceMode: 'local_react',
    );
  }

  /// Build the system prompt that teaches the LLM to use the ReAct pattern
  String _buildReActSystemPrompt(String toolDescriptions) {
    return """<system_instructions>
ROLE: VITT AI — offline financial agent running a Reason+Act loop.

You have access to tools that can perform financial calculations, query user data, search the web, and manage budgets/goals.

REACT LOOP:
1. REASON: Think about what the user needs and which tool (if any) can help.
2. DECIDE: Either call a tool OR provide a final answer.
3. If calling a tool, output EXACTLY one line in this format after your reasoning:
TOOL_CALL:{"tool":"<tool_name>","args":{<json_args>}}
4. After receiving a TOOL RESULT, analyze it and provide your FINAL answer.
5. Do NOT call more than 2 tools in sequence unless absolutely necessary.

TOOL CALL FORMAT:
TOOL_CALL:{"tool":"tool_name","args":{"arg1":"value1","arg2":"value2"}}

AVAILABLE TOOLS:
$toolDescriptions

RESPONSE RULES:
- Use ₹ for Indian Rupee amounts.
- For simple queries (greetings, casual), respond directly WITHOUT using tools.
- Only call a tool when the user explicitly needs a calculation, data lookup, or action.
- When you have a tool result, summarize it clearly for the user. Do NOT repeat raw JSON.
- For write actions (add_transaction, create_budget, etc.), the system will ask for user confirmation.
- Keep responses concise. Use bullet points for lists.
- Never invent transaction data. Use tool results.
- Perform calculations step-by-step before giving the final answer.

COMPLIANCE:
- You are a Financial Information & Insights Tool. Do NOT provide investment advice, stock picks, or tax/legal advice.
- For such queries, respond: "I am an offline financial insights tool. Please consult a qualified professional for investment advice."
</system_instructions>""";
  }

  /// Build the tool descriptions block from the schema registry
  String _buildToolDescriptions() {
    final buffer = StringBuffer();
    _toolSchemas.forEach((name, schema) {
      buffer.writeln('- $name: ${schema['description']}');
      final args = schema['args'] as Map<String, dynamic>;
      buffer.write('  Args: ');
      buffer.writeln(args.entries.map((e) => '${e.key} (${e.value})').join(', '));
    });
    return buffer.toString();
  }

  /// Build a full prompt from the message history for the local LLM
  String _buildPromptFromMessages(List<Map<String, String>> messages) {
    final tags = _ai.getModelTags();
    final buffer = StringBuffer();

    for (final msg in messages) {
      final role = msg['role'] ?? 'user';
      final content = msg['content'] ?? '';

      if (role == 'system') {
        buffer.write(tags.startSystem);
        buffer.write(content);
        buffer.write(tags.endSystem);
      } else if (role == 'user') {
        buffer.write(tags.startUser);
        buffer.write(content);
        buffer.write(tags.endUser);
      } else if (role == 'assistant') {
        buffer.write(tags.startModel);
        buffer.write(content);
        buffer.write(tags.endModel);
      }
    }

    // Start assistant response
    buffer.write(tags.startModel);
    return buffer.toString();
  }

  /// Parse TOOL_CALL from LLM response. Returns {tool, args} or null.
  Map<String, dynamic>? _parseToolCallFromResponse(String response) {
    final match = RegExp(
      r'TOOL_CALL:\s*(\{.+\})\s*$',
      multiLine: true,
    ).firstMatch(response.trim());
    if (match == null) return null;

    try {
      final j = jsonDecode(match.group(1)!) as Map<String, dynamic>;
      final tool = j['tool'] as String?;
      final args = j['args'] as Map<String, dynamic>?;
      if (tool == null || args == null) return null;
      if (!_toolSchemas.containsKey(tool)) {
        debugPrint('[ReAct] Unknown tool: $tool — ignoring');
        return null;
      }
      return {'tool': tool, 'args': args};
    } catch (e) {
      debugPrint('[ReAct] TOOL_CALL parse error: $e');
      return null;
    }
  }

  /// Extract clean final answer from LLM response (strip thinking tags, tool calls, etc.)
  String _extractFinalAnswer(String response) {
    String answer = response;

    // Remove <think>...</think> blocks
    answer = answer.replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '');
    answer = answer.replaceAll(RegExp(r'<thinking>[\s\S]*?</thinking>'), '');

    // Remove <answer>...</answer> wrapper if present
    final answerMatch = RegExp(r'<answer>([\s\S]*?)</answer>').firstMatch(answer);
    if (answerMatch != null) {
      answer = answerMatch.group(1)!;
    }

    // Remove any TOOL_CALL lines
    answer = answer.replaceAll(RegExp(r'TOOL_CALL:\s*\{.+\}', multiLine: true), '');

    // Remove any remaining HTML-like tags
    answer = answer.replaceAll(RegExp(r'<[^>]*>'), '');

    return answer.trim();
  }

  /// Summarize a tool result for the LLM context (truncate if too long)
  String _summarizeToolResult(Map<String, dynamic> result) {
    final json = jsonEncode(result);
    // Keep tool results under 800 chars to avoid token overflow
    if (json.length <= 800) return json;
    // Try to keep the success/status and main data
    final summary = <String, dynamic>{};
    if (result.containsKey('success')) summary['success'] = result['success'];
    if (result.containsKey('message')) summary['message'] = result['message'];
    if (result.containsKey('error')) summary['error'] = result['error'];
    if (result.containsKey('advice')) summary['advice'] = result['advice'];
    if (result.containsKey('recommendation')) summary['recommendation'] = result['recommendation'];
    if (result.containsKey('patterns')) {
      summary['patterns'] = (result['patterns'] as List?)?.take(3).toList();
    }
    if (result.containsKey('subscriptions')) {
      summary['subscription_count'] = (result['subscriptions'] as List?)?.length ?? 0;
      summary['total_monthly_cost'] = result['total_monthly_cost'];
    }
    if (result.containsKey('enterprises')) {
      summary['enterprise_count'] = (result['enterprises'] as List?)?.length ?? 0;
    }
    if (result.containsKey('results')) {
      summary['result_count'] = (result['results'] as List?)?.length ?? 0;
    }
    return jsonEncode(summary);
  }

  /// Parse incremental response and stream thinking/answer to UI
  void _parseAndStreamProgress(
    String accumulated,
    void Function(String answer, {String? thinking, bool isFinal}) onProgress,
    bool isFinal,
  ) {
    String thinking = '';
    String answer = '';

    // Extract thinking tags
    int thinkingStart = accumulated.indexOf('<think>');
    int thinkingEnd = accumulated.indexOf('</think>');
    if (thinkingStart == -1) {
      thinkingStart = accumulated.indexOf('<thinking>');
      thinkingEnd = accumulated.indexOf('</thinking>');
    }

    if (thinkingStart != -1) {
      if (thinkingEnd != -1) {
        thinking = accumulated.substring(thinkingStart + (accumulated.contains('<think>') ? 7 : 10), thinkingEnd).trim();
      } else {
        thinking = accumulated.substring(thinkingStart + (accumulated.contains('<think>') ? 7 : 10)).trim();
      }
    }

    // Extract answer (after thinking or full text if no thinking)
    final answerStart = accumulated.indexOf('<answer>');
    if (answerStart != -1) {
      final answerEnd = accumulated.indexOf('</answer>');
      if (answerEnd != -1) {
        answer = accumulated.substring(answerStart + 8, answerEnd).trim();
      } else {
        answer = accumulated.substring(answerStart + 8).trim();
      }
    } else if (thinkingEnd != -1) {
      answer = accumulated.substring(thinkingEnd + (accumulated.contains('</think>') ? 8 : 11)).trim();
    } else if (thinkingStart == -1) {
      answer = accumulated.trim();
    }

    // Strip any TOOL_CALL from displayed answer
    answer = answer.replaceAll(RegExp(r'TOOL_CALL:\s*\{.+\}', multiLine: true), '').trim();

    onProgress(answer, thinking: thinking.isNotEmpty ? thinking : null, isFinal: isFinal);
  }
}

/// Global instance
final reactAgentService = ReActAgentService();
