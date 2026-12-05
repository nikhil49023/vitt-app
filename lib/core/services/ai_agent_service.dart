import "dart:async";
import 'package:flutter/foundation.dart';
import 'local_ai_service.dart';
import 'react_agent_service.dart';
import 'deterministic_advisor_router.dart';
import 'local_tools_service.dart';
import 'performance_monitor.dart';
import 'package:intl/intl.dart';

/// AI Agent Service - On-Device Private Implementation
class AIAgentService {
  static final AIAgentService _instance = AIAgentService._internal();
  factory AIAgentService() => _instance;
  AIAgentService._internal();

  bool _initialized = false;
  bool _chatActive = false;

  Future<void> initialize({
    dynamic preferredMode,
    bool? allowFallback,
    String preferredBackend = 'GPU',
    int maxTokens = 256,
    bool forceReinit = false,
  }) async {
    if (_initialized && localAIService.isReady && !forceReinit) return;
    _initialized = await localAIService.initialize(
      preferredBackend: preferredBackend,
      maxTokens: maxTokens,
      forceReinit: forceReinit,
    );

    debugPrint(
      '[AIAgentService] Initialized (100% On-Device Private Local AI Mode)',
    );
  }

  Future<AgentResponse> chat(
    String message, {
    List<Map<String, dynamic>>? conversationHistory,
    Map<String, dynamic>? userContext,
    required String userId,
    void Function(String toolName)? onToolCall,
    void Function(String answer, {String? thinking, bool isFinal})? onProgress,
    bool isAgentic = false,
    bool isDeepThinking = false,
  }) async {
    if (_chatActive) {
      return AgentResponse(
        response: 'A response is already in progress.',
        actionTaken: false,
        error: 'busy',
      );
    }
    _chatActive = true;
    final monitor = PerformanceMonitor();
    final requestId = monitor.newRequestId();
    final watch = Stopwatch()..start();
    try {
      final route = DeterministicAdvisorRouter.route(message);
      if (route != null) {
        if (route.clarification != null) {
          onProgress?.call(route.clarification!, thinking: null, isFinal: true);
          return AgentResponse(
            response: route.clarification!,
            actionTaken: false,
            inferenceMode: 'local_clarification',
          );
        }
        final call = route.call!;
        onToolCall?.call(call.tool);
        final result = await monitor.measure(
          'deterministic_tool_ms',
          requestId,
          () => LocalToolsService().executeTool(call.tool, call.args),
        );
        final answer = _formatDeterministic(call.tool, result);
        onProgress?.call(answer, thinking: null, isFinal: true);
        return AgentResponse(
          response: answer,
          actionTaken: false,
          error: result['error']?.toString(),
          inferenceMode: 'local_deterministic',
          sources: [
            {
              'source': 'local_tool',
              'tool': call.tool,
              'arguments': call.args,
              'result': result,
            },
          ],
        );
      }
      if (!_initialized || !localAIService.isReady) await initialize();
      if (!localAIService.isReady) {
        return AgentResponse(
          response:
              'Choose and download an on-device model in Advisor settings. Core tracking works without a model.',
          actionTaken: false,
          inferenceMode: 'no_model',
        );
      }
      // All advisor modes share the same bounded, deterministic tool harness.
      return await reactAgentService.run(
        message,
        conversationHistory: conversationHistory,
        userContext: userContext,
        userId: userId,
        onToolCall: onToolCall,
        onProgress: onProgress,
      );
    } catch (e) {
      debugPrint('[AIAgentService] Local chat error: $e');
      return AgentResponse(
        response: 'The on-device response stopped. You can try again.',
        actionTaken: false,
        error: e.toString(),
        inferenceMode: 'local_error',
      );
    } finally {
      monitor.record(
        'advisor_total_ms',
        watch.elapsedMicroseconds / 1000,
        requestId: requestId,
      );
      _chatActive = false;
    }
  }

  String _formatDeterministic(String tool, Map<String, dynamic> result) {
    if (result.containsKey('error')) {
      return 'The local tool could not complete: ${result['error']}';
    }
    final currency = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    );
    String money(Object? value) =>
        value is num && value.isFinite ? currency.format(value) : 'unavailable';
    if (tool == 'calculate_emi') {
      return 'Monthly EMI: ${money(result['emi'])}\nTotal payment: ${money(result['total_payment'])}\nTotal interest: ${money(result['total_interest'])}';
    }
    if (tool == 'calculate_sip') {
      return 'Projected value: ${money(result['future_value'])}\nTotal invested: ${money(result['total_invested'])}\nProjected gain: ${money(result['wealth_gained'])}\nThis projection uses your stated return rate; returns are not guaranteed.';
    }
    if (tool == 'get_local_spending_summary') {
      final summary = result['summary'] as Map? ?? {};
      return 'Recorded income: ${money(summary['total_income'])}\nRecorded expenses: ${money(summary['total_expenses'])}';
    }
    if (tool == 'get_local_category_breakdown') {
      final rows = result['breakdown'] as Map? ?? {};
      if (rows.isEmpty) return 'No recorded spending by category yet.';
      return rows.entries.map((e) => '${e.key}: ${money(e.value)}').join('\n');
    }
    final rows = result['transactions'] as List? ?? [];
    if (rows.isEmpty) return 'No recorded transactions yet.';
    return rows
        .map(
          (r) =>
              '${r['date']} · ${r['description']} · ${r['type']} ${money(r['amount'])}',
        )
        .join('\n');
  }

  Future<bool> confirmAction(
    String actionType,
    Map<String, dynamic> parameters,
  ) async {
    // Writes are committed only by the explicit, validated confirmation UI.
    return false;
  }
}

class AgentResponse {
  final String response;
  final bool actionTaken;
  final String? actionType;
  final Map<String, dynamic>? actionData;
  final bool needsConfirmation;
  final String? error;
  final String? inferenceMode;
  final int tokensUsed;
  final List<dynamic>? sources;

  AgentResponse({
    required this.response,
    required this.actionTaken,
    this.actionType,
    this.actionData,
    this.needsConfirmation = false,
    this.error,
    this.inferenceMode,
    this.tokensUsed = 0,
    this.sources,
  });

  factory AgentResponse.fromJson(Map<String, dynamic> json) {
    return AgentResponse(
      response: json['response'] ?? '',
      actionTaken: json['action_taken'] ?? false,
      actionType: json['action_type'],
      actionData: json['action_data'],
      needsConfirmation: json['needs_confirmation'] ?? false,
      error: json['error'],
      inferenceMode: json['inference_mode'],
      tokensUsed: json['tokens_used'] ?? 0,
      sources: json['sources'],
    );
  }

  Map<String, dynamic> toJson() => {
    'response': response,
    'action_taken': actionTaken,
    'action_type': actionType,
    'action_data': actionData,
    'needs_confirmation': needsConfirmation,
    'error': error,
    'inference_mode': inferenceMode,
    'tokens_used': tokensUsed,
    'sources': sources,
  };
}

final aiAgentService = AIAgentService();
