import "dart:async";
import 'package:flutter/foundation.dart';
import 'local_ai_service.dart';
import 'react_agent_service.dart';

/// AI Agent Service - On-Device Private Implementation
class AIAgentService {
  static final AIAgentService _instance = AIAgentService._internal();
  factory AIAgentService() => _instance;
  AIAgentService._internal();

  bool _initialized = false;

  Future<void> initialize({
    dynamic preferredMode,
    bool? allowFallback,
    String preferredBackend = 'GPU',
    int maxTokens = 256,
    bool forceReinit = false,
  }) async {
    if (_initialized && !forceReinit) return;
    _initialized = true;

    await localAIService.initialize(
      preferredBackend: preferredBackend,
      maxTokens: maxTokens,
      forceReinit: forceReinit,
    );

    debugPrint('[AIAgentService] Initialized (100% On-Device Private Local AI Mode)');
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
    if (!_initialized) await initialize();

    try {
      if (isAgentic) {
        debugPrint('[AIAgentService] Routing to ReActAgentService: "$message"');
        return await reactAgentService.run(
          message,
          conversationHistory: conversationHistory,
          userContext: userContext,
          userId: userId,
          onToolCall: onToolCall,
          onProgress: onProgress,
        );
      }

      debugPrint('[AIAgentService] Routing chat query to LocalAIService: "$message"');
      final response = await localAIService.chat(
        message,
        conversationHistory: conversationHistory,
        userContext: userContext,
        userId: userId,
        onToolCall: onToolCall,
        onProgress: onProgress,
      );
      return response;
    } catch (e) {
      debugPrint('[AIAgentService] Local chat error: $e');
      return AgentResponse(
        response: 'I encountered an error during on-device analysis: $e',
        actionTaken: false,
        error: e.toString(),
        inferenceMode: 'local_error',
      );
    }
  }

  Future<bool> confirmAction(String actionType, Map<String, dynamic> parameters) async {
    return true;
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
