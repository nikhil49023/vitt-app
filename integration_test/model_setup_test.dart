import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:vitt_app/core/services/local_ai_service.dart';
import 'package:vitt_app/core/theme/sovereign_theme.dart';
import 'package:vitt_app/features/ai_advisor/local_model_setup_sheet.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'real phone model selection, download, pause, resume and readiness',
    (tester) async {
      const native = MethodChannel('com.vitt/aicore');
      expect(
        await native.invokeMethod<String>('getPackageName'),
        'com.vit.companion.benchmark',
        reason:
            'Never remove model files or change settings in the production app during automated tests.',
      );
      final service = localAIService;
      await service.loadPersistedSettings();
      await service.selectModel('smollm2_135m');
      const reuse = bool.fromEnvironment('VITT_MODEL_SETUP_REUSE_INSTALLED');
      final support = await getApplicationSupportDirectory();
      final partial = File(
        '${support.path}/llm/${service.selectedModel.filename}.part',
      );
      if (!reuse) {
        await service.deleteModel(modelId: 'smollm2_135m');
        if (await partial.exists()) await partial.delete();
      }
      final reusedInstalledFile = reuse && await service.isModelFilePresent();
      final preservedPartialBytes = await partial.exists()
          ? await partial.length()
          : 0;
      final states = <Map<String, dynamic>>[];
      final subscription = service.downloadStates.listen(
        (event) => states.add(Map.of(event)),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: SovereignTheme.materialTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: false,
                    builder: (_) => SizedBox(
                      height: MediaQuery.sizeOf(context).height * .85,
                      child: const LocalModelSetupSheet(),
                    ),
                  ),
                  child: const Text('Models'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Models'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('model-qwen3_0_6b')));
      await tester.pumpAndSettle();
      expect(service.selectedModel.id, 'qwen3_0_6b');
      expect(find.textContaining('Download Smart Assistant'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('model-smollm2_135m')));
      await tester.pumpAndSettle();
      expect(service.selectedModel.id, 'smollm2_135m');
      await tester.ensureVisible(find.byKey(const ValueKey('model-setup')));
      await tester.tap(find.byKey(const ValueKey('model-setup')));
      final deadline = DateTime.now().add(const Duration(minutes: 10));
      var paused = false;
      var resumed = false;
      while (!service.isReady && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 250));
        if (service.downloadState == 'failed') {
          fail(service.downloadError ?? 'Download or setup failed');
        }
        if (!paused &&
            service.downloadState == 'downloading' &&
            service.downloadedBytes > 1048576) {
          await service.pauseDownload();
          await tester.pumpAndSettle();
          expect(await partial.length(), greaterThan(0));
          expect(find.text('Resume download'), findsOneWidget);
          paused = true;
          await tester.ensureVisible(find.byKey(const ValueKey('model-setup')));
          await tester.tap(find.byKey(const ValueKey('model-setup')));
          resumed = true;
        }
      }
      expect(service.isReady, true);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('model-smollm2_135m')),
      );
      await tester.tap(find.byKey(const ValueKey('model-smollm2_135m')));
      await tester.pumpAndSettle();
      expect(service.isReady, true);
      expect(find.text('Active · ready to chat'), findsOneWidget);
      final sample = await native.invokeMapMethod<String, dynamic>(
        'getBenchmarkSample',
      );
      binding.reportData = {
        'model_setup': {
          'selected_model': service.selectedModel.id,
          'ready': service.isReady,
          'paused': paused,
          'resumed': resumed,
          'states': states,
          'device': sample,
          'reused_installed_file': reusedInstalledFile,
          'preserved_partial_bytes': preservedPartialBytes,
          'scope': reusedInstalledFile
              ? 'activation of previously installed model; isolated test package'
              : 'actual network installer and modal UI; isolated test package',
        },
      };
      await subscription.cancel();
    },
    timeout: const Timeout(Duration(minutes: 12)),
  );
}
