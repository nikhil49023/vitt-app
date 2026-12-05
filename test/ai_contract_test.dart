import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitt_app/core/services/local_ai_service.dart';
import 'package:vitt_app/core/services/local_tools_service.dart';
import 'package:vitt_app/core/services/react_agent_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel('com.vitt/aicore');
  const events = MethodChannel('com.vitt/aicore_stream');
  Future<void> emit(Map<String, dynamic> event) async {
    await messenger.handlePlatformMessage(events.name, const StandardMethodCodec().encodeSuccessEnvelope(event), (_) {});
  }
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    messenger.setMockMethodCallHandler(events, (_) async => null);
  });
  test('stream accepts matching request only; chunks are not token counts', () async {
    messenger.setMockMethodCallHandler(methods, (call) async {
      if (call.method == 'generateResponse') {
        final id = call.arguments['requestId'];
        await emit({'requestId': 'stale', 'text': 'Wrong ledger', 'isDone': true});
        await emit({'requestId': id, 'text': 'The total is ', 'isDone': false});
        await emit({'requestId': id, 'text': '150.', 'isDone': true});
        return 'streaming_started';
      }
      return true;
    });
    expect(await LocalAIService().generateResponse('Summarise'), 'The total is 150.');
    expect(LocalAIService().metrics.outputTokens, 0);
    expect(LocalAIService().metrics.tps, isNull);
  });
  test('cancellation terminates active generation and ignores late output', () async {
    final started = Completer<void>();
    messenger.setMockMethodCallHandler(methods, (call) async {
      if (call.method == 'generateResponse') { started.complete(); return 'streaming_started'; }
      return true;
    });
    final generation = LocalAIService().generateResponse('Test cancellation');
    final assertion = expectLater(generation, throwsStateError);
    await started.future;
    await LocalAIService().cancelGeneration();
    await assertion;
  });
  test('financial tools calculate values and require confirmation for writes', () async {
    final tools = LocalToolsService();
    final emi = await tools.executeTool('calculate_emi', {'principal': 120000, 'annual_rate': 0, 'tenure_months': 12});
    expect(emi['emi'], 10000);
    final invalid = await tools.executeTool('calculate_emi', {'principal': -1, 'annual_rate': 9, 'tenure_months': 12});
    expect(invalid, contains('error'));
    final proposed = await tools.executeTool('add_transaction', {'amount': 50, 'description': 'Cafe', 'category': 'Food & Dining', 'type': 'expense'});
    expect(proposed['requires_confirmation'], true);
    expect(proposed['action_data']['amount'], 50);
    expect(await tools.executeTool('web_search', {'query': 'private financial prompt'}), contains('error'));
    expect(ReActAgentService.maxIterations, 5);
  });
}
