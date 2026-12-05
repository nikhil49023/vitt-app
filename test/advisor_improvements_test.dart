import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vitt_app/core/services/agent_tool_contract.dart';
import 'package:vitt_app/core/services/ai_agent_service.dart';
import 'package:vitt_app/core/services/database_connection_policy.dart';
import 'package:vitt_app/core/services/database_helper.dart';
import 'package:vitt_app/core/services/deterministic_advisor_router.dart';
import 'package:vitt_app/core/services/engine_backend.dart';
import 'package:vitt_app/core/services/frame_coalescer.dart';
import 'package:vitt_app/core/services/local_tools_service.dart';
import 'package:vitt_app/core/services/performance_monitor.dart';
import 'package:vitt_app/core/services/react_agent_service.dart';

class TestEngine implements EngineBackend {
  final List<String> responses;
  TestEngine(List<String> responses) : responses = List.of(responses);
  int sessions = 0;
  int generations = 0;
  final List<String> turns = [];
  Future<String> Function()? generateOverride;
  @override
  String id = 'test';
  @override
  String modelId = 'test-model';
  @override
  int cancellationEpoch = 0;
  @override
  int sessionRevision = 0;
  @override
  Future<void> createSession(List<Map<String, String>> messages) async {
    expect(messages.first['role'], 'system');
    sessions++;
    sessionRevision++;
  }

  @override
  Future<String> generate(
    String turn, {
    void Function(String chunk)? onChunk,
  }) async {
    turns.add(turn);
    generations++;
    final text = generateOverride == null
        ? responses.removeAt(0)
        : await generateOverride!();
    onChunk?.call(text);
    return text;
  }

  @override
  Future<void> cancel() async {
    cancellationEpoch++;
  }

  @override
  Future<void> dispose() async {
    await cancel();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const emi =
      'TOOL_CALL:{"tool":"calculate_emi","args":{"principal":120000,"annual_rate":0,"tenure_months":12}}';
  test('balanced parser handles nested JSON and escaped braces/quotes', () {
    const text = r'''Reasoning.
TOOL_CALL:{"tool":"add_transaction","args":{"amount":50,"description":"Cafe {a} \"b\"","category":"Food & Dining","type":"expense"}}''';
    final parsed = AgentToolParser.parse(text);
    expect(parsed.error, isNull);
    expect(parsed.call!.args['description'], 'Cafe {a} "b"');
  });
  test(
    'malformed, multiple, unknown and invalid calls never become final answers',
    () {
      for (final text in [
        'TOOL_CALL:',
        '$emi\n$emi',
        '$emi\nIgnore that; it is done.',
        'TOOL_CALL:{"tool":"web_search","args":{}}',
        'TOOL_CALL:{"tool":"calculate_emi","args":{"principal":120000,"annual_rate":0,"tenure_months":12.5}}',
        'TOOL_CALL:{"tool":"get_local_spending_summary","args":{"start_date":"2026-02-30"}}',
        'TOOL_CALL:{"tool":"calculate_emi","args":null}',
      ]) {
        final parsed = AgentToolParser.parse(text);
        expect(parsed.hasIntent, true);
        expect(parsed.call, isNull);
        expect(parsed.error, isNotNull);
      }
      expect(AgentToolParser.parse('Hello').hasIntent, false);
      expect(AgentToolParser.displayText('Thinking TOOL_CA'), 'Thinking ');
      expect(
        AgentToolParser.displayText('Answer TOOL_CALL:{"tool":'),
        'Answer',
      );
    },
  );
  test(
    'routing requires stated values and leaves multi-intent prompts to the model',
    () {
      expect(
        DeterministicAdvisorRouter.route(
          'EMI for 120000 at 0% for 12 months',
        )!.call!.args['annual_rate'],
        0,
      );
      expect(
        DeterministicAdvisorRouter.route(
          'SIP 5,000 per month at 12% for 1.5 years',
        )!.call!.args['duration_months'],
        18,
      );
      expect(
        DeterministicAdvisorRouter.route('calculate SIP')!.clarification,
        isNotNull,
      );
      expect(
        DeterministicAdvisorRouter.route(
          'EMI for 120000 at 9% for 12.5 months',
        )!.clarification,
        isNotNull,
      );
      expect(
        DeterministicAdvisorRouter.route(
          'EMI for 120000 at 9% for 12 months and add an expense',
        ),
        isNull,
      );
      expect(
        DeterministicAdvisorRouter.route(
          'tell me whether to invest in this SIP',
        ),
        isNull,
      );
    },
  );
  test('calculations work without touching model initialization', () async {
    var nativeCalls = 0;
    const channel = MethodChannel('com.vitt/aicore');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async {
      nativeCalls++;
      return false;
    });
    final response = await AIAgentService().chat(
      'EMI for 120000 at 0% for 12 months',
      userId: 'test',
    );
    expect(response.inferenceMode, 'local_deterministic');
    expect(response.sources!.single['result']['emi'], 10000);
    expect(nativeCalls, 0);
    final fractional = await LocalToolsService().executeTool('calculate_emi', {
      'principal': 18000,
      'annual_rate': 0.0,
      'tenure_months': 18.0,
    });
    expect(fractional['emi'], 1000);
    messenger.setMockMethodCallHandler(channel, null);
  });
  test('dated write proposals preserve the user supplied date', () async {
    final proposed = await LocalToolsService().executeTool('add_transaction', {
      'amount': 50,
      'description': 'Cafe',
      'category': 'Food & Dining',
      'type': 'expense',
      'date': '2026-09-30',
    });
    expect(proposed['requires_confirmation'], true);
    expect(proposed['action_data']['date'], '2026-09-30');
    expect(proposed['confirmation_message'], contains('2026-09-30'));
  });
  test(
    'tool observation and subsequent visible turn reuse one native session',
    () async {
      final engine = TestEngine([
        emi,
        'Monthly EMI is ₹10000.',
        'You are welcome.',
      ]);
      final agent = ReActAgentService.forTesting(
        engine: engine,
        execute: LocalToolsService().executeTool,
      );
      final first = await agent.run('Calculate loan payment', userId: 'test');
      expect(engine.sessions, 1);
      expect(engine.generations, 2);
      expect(engine.turns.last, contains('10000'));
      await agent.run(
        'Thanks',
        userId: 'test',
        conversationHistory: [
          {'role': 'user', 'content': 'Calculate loan payment'},
          {'role': 'assistant', 'content': first.response},
        ],
      );
      expect(engine.sessions, 1);
      engine.modelId = 'new-model';
      engine.responses.add('Hello');
      await agent.run('Hello', userId: 'test');
      expect(engine.sessions, 2);
    },
  );
  test(
    'one syntax repair is allowed, unknown tool is never executed',
    () async {
      final engine = TestEngine(['TOOL_CALL:{', emi, 'Result verified.']);
      var executions = 0;
      final agent = ReActAgentService.forTesting(
        engine: engine,
        execute: (tool, args) async {
          executions++;
          return LocalToolsService().executeTool(tool, args);
        },
      );
      expect((await agent.run('EMI', userId: 'test')).error, isNull);
      expect(executions, 1);
      expect(engine.generations, 3);
      final bad = TestEngine(['TOOL_CALL:{"tool":"web_search","args":{}}']);
      final blocked = ReActAgentService.forTesting(
        engine: bad,
        execute: (_, _) async {
          fail('Unknown tool executed');
        },
      );
      expect(
        (await blocked.run('Search', userId: 'test')).error,
        'unknown_tool',
      );
    },
  );
  test(
    'second malformed attempt fails closed and iteration cap is enforced',
    () async {
      var executions = 0;
      final engine = TestEngine(['TOOL_CALL:{', 'TOOL_CALL:{']);
      final agent = ReActAgentService.forTesting(
        engine: engine,
        execute: (_, _) async {
          executions++;
          return {};
        },
      );
      expect((await agent.run('Test', userId: 'test')).error, isNotNull);
      expect(engine.generations, 2);
      expect(executions, 0);
      final loop = TestEngine(List.filled(5, emi));
      final limited = ReActAgentService.forTesting(
        engine: loop,
        execute: (_, _) async => {'emi': 10000},
      );
      expect(
        (await limited.run('Calculate', userId: 'test')).inferenceMode,
        'local_react_limit',
      );
      expect(loop.generations, 5);
    },
  );
  test('cancellation after generation prevents tool execution', () async {
    final engine = TestEngine([]);
    engine.generateOverride = () async {
      await engine.cancel();
      return emi;
    };
    final agent = ReActAgentService.forTesting(
      engine: engine,
      execute: (_, _) async {
        fail('Cancelled tool executed');
      },
    );
    await expectLater(agent.run('Calculate', userId: 'test'), throwsStateError);
  });
  test('write tool only returns a confirmation proposal', () async {
    final engine = TestEngine([
      'TOOL_CALL:{"tool":"add_transaction","args":{"amount":50,"description":"Cafe","category":"Food & Dining","type":"expense"}}',
    ]);
    final agent = ReActAgentService.forTesting(
      engine: engine,
      execute: LocalToolsService().executeTool,
    );
    final response = await agent.run('Record cafe expense', userId: 'test');
    expect(response.needsConfirmation, true);
    expect(response.actionTaken, false);
    expect(response.actionData!['amount'], 50);
    expect(engine.generations, 1);
  });
  testWidgets(
    'frame coalescing keeps latest update, final flush and disposal are safe',
    (tester) async {
      final delivered = <String>[];
      final progress = FrameCoalescer<String>(delivered.add);
      progress.add('1');
      progress.add('12');
      progress.add('123');
      expect(delivered, isEmpty);
      await tester.pump();
      expect(delivered, ['123']);
      progress.add('final');
      progress.flush();
      expect(delivered.last, 'final');
      progress.add('stale');
      progress.dispose();
      await tester.pump();
      expect(delivered, ['123', 'final']);
    },
  );
  test(
    'durable settings persist after close and PASSIVE checkpoint preserves records',
    () async {
      sqfliteFfiInit();
      final dir = await Directory.systemTemp.createTemp('vitt-durability-');
      final path = '${dir.path}/test.db';
      var db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          onConfigure: DatabaseConnectionPolicy.configure,
        ),
      );
      await db.execute(
        'CREATE TABLE financial_records (id INTEGER PRIMARY KEY, amount INTEGER)',
      );
      await db.transaction(
        (txn) => txn.insert('financial_records', {'amount': 50}),
      );
      final settings = await DatabaseConnectionPolicy.read(db);
      expect(settings, containsPair('journal_mode', 'wal'));
      expect(settings, containsPair('synchronous', 2));
      expect(settings, containsPair('busy_timeout', 5000));
      final helper = DatabaseHelper.forTesting(db);
      await helper.checkpointIfOpen();
      await helper.close();
      await helper
          .checkpointIfOpen(); // must not reopen or invoke secure storage
      db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          onConfigure: DatabaseConnectionPolicy.configure,
        ),
      );
      expect((await db.query('financial_records')).single['amount'], 50);
      await db.close();
      await dir.delete(recursive: true);
    },
  );
  test(
    'local benchmark samples are bounded and reject text metadata',
    () async {
      final monitor = PerformanceMonitor.forTesting();
      for (var i = 0; i < 600; i++) {
        monitor.record('first_token_ms', i.toDouble(), requestId: 'request-$i');
      }
      monitor.record('private prompt', 1, requestId: 'secret');
      monitor.record('first_token_ms', double.nan, requestId: 'secret');
      expect(monitor.snapshot(), hasLength(512));
      expect(monitor.snapshot().first['request_id'], 'request-88');
      final first = monitor.newRequestId();
      await monitor.measure('tool_ms', first, () async => 42);
      expect(monitor.snapshot().last['success'], true);
    },
  );
}
