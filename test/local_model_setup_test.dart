import 'dart:async';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitt_app/core/services/local_ai_service.dart';
import 'package:vitt_app/features/ai_advisor/local_model_setup_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const download = MethodChannel('com.vitt/model_download');
  const events = MethodChannel('com.vitt/download_progress');
  const native = MethodChannel('com.vitt/aicore');
  late Directory directory;
  late LocalAIService service;
  Map<String, dynamic>? lastStart;
  final data = [1, 2, 3, 4];
  late List<LocalModel> models;
  var loads = 0;

  Future<void> emit(
    String state, {
    String? requestId,
    String? filename,
    int bytes = 0,
  }) async {
    final event = {
      'state': state,
      'request_id': requestId ?? lastStart?['request_id'],
      'filename': filename ?? service.selectedModel.filename,
      'bytes': bytes,
      'total': 4,
      'progress': bytes / 4,
    };
    final done = Completer<void>();
    messenger.handlePlatformMessage(
      'com.vitt/download_progress',
      const StandardMethodCodec().encodeSuccessEnvelope(event),
      (_) => done.complete(),
    );
    await done.future;
    await Future<void>.value();
  }

  setUp(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    directory = await Directory.systemTemp.createTemp('vitt-model-regression-');
    models = ['compact', 'smart']
        .map(
          (id) => LocalModel(
            id: id,
            name: '$id assistant',
            filename: '$id.litertlm',
            url: 'https://huggingface.co/test/resolve/pinned/$id.litertlm',
            sizeBytes: 4,
            sha256: sha256.convert(data).toString(),
            description: 'test fixture',
            minRamMb: 1,
            minStorageMb: 1,
          ),
        )
        .toList();
    service = LocalAIService.forTesting(models);
    lastStart = null;
    loads = 0;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => directory.path,
    );
    messenger.setMockMethodCallHandler(events, (_) async => null);
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.vitt/aicore_stream'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.vitt/hardware_profile'),
      (_) async => {'optimalLlmBackend': 'CPU'},
    );
    messenger.setMockMethodCallHandler(native, (call) async {
      if (call.method == 'checkDeviceHardwareSupport') {
        return {'totalRamGb': 4, 'availableStorageBytes': 1048576000};
      }
      if (call.method == 'setModel') {
        loads++;
        return true;
      }
      if (call.method == 'generateResponse') return 'Ready';
      if (call.method == 'resetConversation') return true;
      return null;
    });
    messenger.setMockMethodCallHandler(download, (call) async {
      if (call.method == 'getState') return <String, dynamic>{};
      if (call.method == 'startDownload') {
        lastStart = Map<String, dynamic>.from(call.arguments as Map);
        return true;
      }
      return null;
    });
  });
  tearDown(() async {
    await service.disposeForTesting();
    await directory.delete(recursive: true);
  });

  test(
    'persisted selection loads once; later reads do not revert a switch',
    () async {
      await service.loadPersistedSettings();
      await service.selectModel('smart');
      await service.loadPersistedSettings();
      expect(service.selectedModel.id, 'smart');
      expect(
        (await SharedPreferences.getInstance()).getString(
          'selected_local_model_id',
        ),
        'smart',
      );
      await expectLater(service.selectModel('unknown'), throwsArgumentError);
      expect(service.selectedModel.id, 'smart');
    },
  );
  test(
    'reselecting an active model preserves readiness and the native engine',
    () async {
      await service.loadPersistedSettings();
      final file = File('${directory.path}/llm/compact.litertlm');
      await file.parent.create();
      await file.writeAsBytes(data);
      expect(await service.initialize(preferredBackend: 'CPU'), true);
      await service.selectModel('compact');
      expect(service.isReady, true);
      expect(service.activeModelId, 'compact');
      expect(loads, 1);
      await service.selectModel('smart');
      expect(service.isReady, false);
      expect(service.activeModelId, isNull);
    },
  );
  test(
    'pause settles the old download; stale events cannot fail a retry',
    () async {
      await service.loadPersistedSettings();
      final first = service.downloadModel().drain<void>();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final oldId = lastStart!['request_id'] as String;
      await emit('downloading', bytes: 2);
      expect(service.downloadedBytes, 2);
      await expectLater(service.selectModel('smart'), throwsStateError);
      final failed = expectLater(first, throwsStateError);
      await service.pauseDownload();
      await failed;
      expect(service.downloadState, 'paused');
      final retry = service.downloadModel().drain<void>();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(lastStart!['request_id'], isNot(oldId));
      await emit('failed', requestId: oldId);
      expect(service.downloadState, 'checking');
      final cancelled = expectLater(retry, throwsStateError);
      await service.cancelDownload();
      await cancelled;
      await service.selectModel('smart');
      expect(service.selectedModel.id, 'smart');
      expect(service.downloadError, isNull);
    },
  );
  testWidgets(
    'bottom sheet updates selection and download progress without parent rebuilds',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => SizedBox(
                    height: 550,
                    child: LocalModelSetupSheet(service: service),
                  ),
                ),
                child: const Text('Models'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Models'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('model-smart')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Download smart assistant · 0 MB'), findsOneWidget);
      // Isolate modal rendering from the installer lifecycle, tested above and on-device.
      await tester.runAsync(
        () => emit('downloading', bytes: 2, requestId: 'platform-transfer'),
      );
      await tester.pump();
      await tester.pump();
      expect(service.downloadState, 'downloading');
      expect(find.textContaining('Downloading model.'), findsOneWidget);
      final card = tester.widget<InkWell>(
        find.byKey(const ValueKey('model-compact')),
      );
      expect(card.onTap, isNull);
      await tester.runAsync(
        () => emit('paused', bytes: 2, requestId: 'platform-transfer'),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('Resume download'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
