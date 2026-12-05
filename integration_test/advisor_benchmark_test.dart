import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:vitt_app/core/services/ai_agent_service.dart';
import 'package:vitt_app/core/services/deterministic_advisor_router.dart';
import 'package:vitt_app/core/services/local_ai_service.dart';
import 'package:vitt_app/core/services/local_tools_service.dart';
import 'package:vitt_app/core/services/performance_monitor.dart';
import 'package:vitt_app/core/services/react_agent_service.dart';

/// Run only in the isolated .benchmark package, never over the installed ledger.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'reproducible on-device advisor benchmark',
    (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(),
        ),
      );
      const native = MethodChannel('com.vitt/aicore');
      final package = await native.invokeMethod<String>('getPackageName');
      expect(
        package,
        'com.vit.companion.benchmark',
        reason: 'Refuse to benchmark the production package',
      );
      final corpus =
          jsonDecode(
                await rootBundle.loadString(
                  'test/fixtures/advisor_benchmark.json',
                ),
              )
              as Map<String, dynamic>;
      final cases = (corpus['cases'] as List).cast<Map<String, dynamic>>();
      final monitor = PerformanceMonitor()..enabled = true;
      monitor.clear();
      final service = LocalAIService();
      final results = <Map<String, dynamic>>[];
      final coldLoads = <double>[];
      final runtimeSamples = <Map<String, dynamic>>[];
      Future<void> sample() async {
        final value = await native.invokeMapMethod<String, dynamic>(
          'getBenchmarkSample',
        );
        if (value != null) runtimeSamples.add(value);
      }

      await sample();
      var modelReady = false;
      const runModel = bool.fromEnvironment('VITT_RUN_MODEL_BENCHMARK');
      const installModel = bool.fromEnvironment('VITT_INSTALL_MODEL_BENCHMARK');
      if (installModel) {
        // Explicit CLI opt-in uses the app's pinned checksum/atomic installer.
        await service.downloadModel(modelId: 'smollm2_135m').drain<void>();
      }
      if (runModel) {
        for (var i = 0; i < 10; i++) {
          await service.unload();
          final watch = Stopwatch()..start();
          modelReady = await service.initialize(
            preferredBackend: 'CPU',
            maxTokens: 256,
            forceReinit: true,
          );
          coldLoads.add(watch.elapsedMicroseconds / 1000);
          await sample();
          if (!modelReady) break;
        }
      }
      final warm = <Map<String, dynamic>>[];
      if (modelReady) {
        for (var i = 0; i < 50; i++) {
          await service.resetNativeConversation([]);
          final watch = Stopwatch()..start();
          double? ttft;
          var completed = false;
          try {
            await service.generateResponse(
              'Explain compound interest in one sentence.',
              onChunk: (_) {
                ttft ??= watch.elapsedMicroseconds / 1000;
              },
            );
            completed = true;
          } catch (_) {}
          warm.add({
            'first_token_ms': ttft,
            'total_ms': watch.elapsedMicroseconds / 1000,
            'success': completed,
          });
          await sample();
        }
      }
      for (final fixture in cases) {
        final query = fixture['query'] as String;
        final route = DeterministicAdvisorRouter.route(query);
        final expected = fixture['expected'] as Map<String, dynamic>;
        var routePass = expected['route'] == 'model'
            ? route == null
            : expected['route'] == 'clarification'
            ? route?.clarification != null
            : route?.call != null;
        final watch = Stopwatch()..start();
        String? error;
        if (route?.call != null && expected['args'] != null) {
          routePass =
              routePass &&
              jsonEncode(route!.call!.args) == jsonEncode(expected['args']);
          final result = LocalToolsService().executeMathToolSync(
            route!.call!.tool,
            route.call!.args,
          );
          if (result['error'] != null) error = result['error'].toString();
        } else if (route == null && modelReady) {
          try {
            // Fresh session prevents cross-fixture contamination. No confirmation is ever submitted.
            reactAgentService.invalidateSession();
            final response = await AIAgentService().chat(
              query,
              userId: 'isolated-benchmark',
            );
            error = response.error;
            results.add({
              'id': fixture['id'], 'route_pass': routePass,
              'model_success': error == null,
              'response': response.response,
              'error': error,
              'action_type': response.actionType,
              'action_data': response.actionData,
              'requires_confirmation': response.needsConfirmation,
              'tool_names':
                  response.sources?.map((s) => s['tool']).toList() ?? [],
              // Semantic quality requires human scoring against the fixture, not nonempty text.
              'quality_pass': null,
              'unauthorized_writes': response.actionTaken ? 1 : 0,
              'latency_ms': watch.elapsedMicroseconds / 1000,
            });
            continue;
          } catch (_) {
            error = 'generation_failed';
          }
        }
        results.add({
          'id': fixture['id'],
          'route_pass': routePass,
          'model_success': null,
          'quality_pass': null,
          'unauthorized_writes': 0,
          'latency_ms': watch.elapsedMicroseconds / 1000,
          'error': error,
        });
      }
      final model = service.selectedModel;
      binding.reportData = {
        'benchmark': {
          'version': 1,
          'status': modelReady
              ? 'requires_quality_and_energy_scoring'
              : 'deterministic_only',
          'corpus_sha256': corpus['sha256'],
          'case_count': cases.length,
          'model_id': model.id,
          'model_sha256': model.sha256,
          'model_bytes': model.sizeBytes,
          'backend': 'litert_cpu',
          'runtime_id': 'litert-lm-android',
          'runtime_revision': '0.17.1',
          'device_kind': 'physical_or_emulator_requires_external_verification',
          'context_limit_tokens': null,
          'output_limit_tokens': 256,
          'tokenizer_counts': null,
          'tokens_per_second': null,
          'build_mode': const bool.fromEnvironment('dart.vm.product')
              ? 'release'
              : const bool.fromEnvironment('dart.vm.profile')
              ? 'profile'
              : 'debug',
          'hardware': await service.getHardwareProfile(),
          'cold_load_ms': coldLoads,
          'cold_trial_type': 'in_process_engine_reload_and_readiness_probe',
          'runtime_samples': runtimeSamples,
          'warm_trials': warm,
          'cases': results,
          'samples': monitor.snapshot(),
          'energy_mwh': null,
          'sampled_peak_pss_kb': runtimeSamples
              .map((s) => (s['pss_kb'] as num).toInt())
              .reduce((a, b) => a > b ? a : b),
          'sampled_peak_rss_kb': runtimeSamples
              .map((s) => (s['rss_kb'] as num?)?.toInt() ?? 0)
              .reduce((a, b) => a > b ? a : b),
          'peak_pss_kb': null,
          'peak_rss_kb': null,
        },
      };
      if (runModel) {
        expect(
          modelReady,
          true,
          reason:
              'Install and verify the pinned model in the isolated benchmark package first',
        );
      }
      expect(results.where((r) => r['route_pass'] != true), isEmpty);
      expect(cases.length, 300);
      if (modelReady) await service.unload();
    },
    timeout: const Timeout(Duration(minutes: 90)),
  );
}
