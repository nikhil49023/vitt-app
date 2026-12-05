import 'local_ai_service.dart';

/// Backend-neutral conversation operations. Database access stays in Dart.
abstract interface class EngineBackend {
  String get id;
  int get cancellationEpoch;
  int get sessionRevision;
  String get modelId;
  Future<void> createSession(List<Map<String, String>> messages);
  Future<String> generate(String turn, {void Function(String chunk)? onChunk});
  Future<void> cancel();
  Future<void> dispose();
}

class LiteRtEngineBackend implements EngineBackend {
  final LocalAIService _service;
  LiteRtEngineBackend([LocalAIService? service])
    : _service = service ?? LocalAIService();
  @override
  String get id => 'litert';
  @override
  int get cancellationEpoch => _service.cancellationEpoch;
  @override
  int get sessionRevision => _service.conversationRevision;
  @override
  String get modelId => _service.selectedModel.id;
  @override
  Future<void> createSession(List<Map<String, String>> messages) async {
    if (!await _service.resetNativeConversation(messages)) {
      throw StateError('Conversation initialization failed');
    }
  }

  @override
  Future<String> generate(
    String turn, {
    void Function(String chunk)? onChunk,
  }) => _service.generateResponse(turn, onChunk: onChunk);
  @override
  Future<void> cancel() => _service.cancelGeneration();
  @override
  Future<void> dispose() => _service.unload();
}
