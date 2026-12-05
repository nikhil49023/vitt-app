import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/services/local_ai_service.dart';
import '../../core/theme/sovereign_theme.dart';

/// A modal owns its rebuilds: rebuilding the chat behind it cannot refresh it.
class LocalModelSetupSheet extends StatefulWidget {
  final LocalAIService? service;
  const LocalModelSetupSheet({super.key, this.service});
  @override
  State<LocalModelSetupSheet> createState() => _LocalModelSetupSheetState();
}

class _LocalModelSetupSheetState extends State<LocalModelSetupSheet> {
  late final LocalAIService _service = widget.service ?? localAIService;
  StreamSubscription<Map<String, dynamic>>? _subscription;
  final Map<String, bool> _installed = {};
  bool _loading = true;
  bool _working = false;
  int? _ramMb;
  int? _storageMb;
  String? _error;

  @override
  void initState() {
    super.initState();
    _subscription = _service.downloadStates.listen((_) {
      if (!mounted) return;
      setState(() {});
      if (!_service.isDownloading) unawaited(_refreshFiles());
    });
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      await _service.loadPersistedSettings();
      await _service.observeDownloadState();
      final hardware = await _service.getDeviceSupport();
      _ramMb = ((hardware['totalRamGb'] as num? ?? 0) * 1024).round();
      _storageMb = ((hardware['availableStorageBytes'] as num? ?? 0) / 1048576)
          .floor();
      await _refreshFiles();
    } catch (_) {
      _error = 'Could not check model setup. Close this panel and try again.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refreshFiles() async {
    final values = await Future.wait(
      _service.supportedModels.map(
        (m) async =>
            MapEntry(m.id, await _service.isModelFilePresent(modelId: m.id)),
      ),
    );
    if (mounted) setState(() => _installed.addEntries(values));
  }

  bool get _busy => _working || _service.isDownloading;
  bool get _transferring =>
      {'checking', 'downloading', 'verifying'}.contains(_service.downloadState);
  String? _requirement(LocalModel model) {
    if (_ramMb == null || _ramMb == 0) {
      return 'Device memory could not be checked.';
    }
    if (_ramMb! < model.minRamMb) {
      return 'Needs at least ${(model.minRamMb / 1024).toStringAsFixed(1)} GB RAM.';
    }
    if (_installed[model.id] != true &&
        (_storageMb ?? 0) < model.minStorageMb) {
      return 'Needs ${model.minStorageMb} MB of free storage.';
    }
    return null;
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await operation();
    } catch (error) {
      if (mounted &&
          !{'paused', 'cancelled'}.contains(_service.downloadState)) {
        setState(
          () => _error = error.toString().replaceFirst('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _select(LocalModel model) => _run(() async {
    await _service.selectModel(model.id);
    await _service.observeDownloadState();
    if (_installed[model.id] == true && !_service.isDownloading) {
      await _service.activateSelectedModel();
    }
  });

  Future<void> _setup() => _run(() async {
    if (_installed[_service.selectedModel.id] == true) {
      await _service.activateSelectedModel();
    } else {
      await _service.downloadModel().drain<void>();
    }
    await _refreshFiles();
  });

  Future<void> _delete(LocalModel model) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${model.name}?'),
        content: const Text(
          'This removes the downloaded model. Your financial records stay on this phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep model'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    await _run(() async {
      if (!await _service.deleteModel(modelId: model.id)) {
        throw StateError('Could not remove this model. Try again.');
      }
      await _refreshFiles();
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _service.selectedModel;
    final requirement = _requirement(selected);
    final error = _error ?? _service.downloadError;
    final ready = _service.isReady;
    return Material(
      color: SovereignTheme.getPageBg(context),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: SovereignTheme.getBorder(context),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Your local assistant',
                      style: SovereignTheme.displaySerif(
                        fontSize: 26,
                        context: context,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close model settings',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Choose a model, then download it once. Your conversations stay on this phone. Tracking and calculators work without a model.',
                style: SovereignTheme.bodySans(
                  fontSize: 13,
                  context: context,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else ...[
                for (final model in _service.supportedModels) _card(model),
                const SizedBox(height: 8),
                if (_service.isDownloading ||
                    _service.downloadState == 'paused') ...[
                  Text(
                    '${_service.selectedModel.name} · ${_service.downloadStageText}',
                    style: SovereignTheme.bodySans(
                      fontSize: 13,
                      context: context,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: _service.downloadState == 'initializing'
                        ? null
                        : _service.downloadProgress,
                  ),
                  const SizedBox(height: 8),
                  if (_transferring || _service.downloadState == 'paused')
                    Text(
                      '${_size(_service.downloadedBytes)} / ${_size(selected.sizeBytes)}',
                      style: SovereignTheme.bodySans(
                        fontSize: 12,
                        context: context,
                      ),
                    ),
                  if (_transferring || _service.downloadState == 'paused')
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Keep VITT open while this downloads. If it pauses, '
                        'resume it here; progress is kept.',
                        style: SovereignTheme.bodySans(
                          fontSize: 12,
                          context: context,
                        ),
                      ),
                    ),
                  if (_transferring)
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => _service.pauseDownload(),
                          child: const Text('Pause'),
                        ),
                        TextButton(
                          onPressed: () => _service.cancelDownload(),
                          child: const Text('Cancel download'),
                        ),
                      ],
                    ),
                  const SizedBox(height: 16),
                ],
                if (error != null) ...[
                  Text(
                    _service.setupFailed
                        ? 'Model setup needs attention'
                        : 'Download needs attention',
                    style: SovereignTheme.bodySans(
                      fontSize: 14,
                      context: context,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    error,
                    style: SovereignTheme.bodySans(
                      fontSize: 13,
                      context: context,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (requirement != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      requirement,
                      style: SovereignTheme.bodySans(
                        fontSize: 13,
                        context: context,
                      ),
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const ValueKey('model-setup'),
                    onPressed: _busy || ready || requirement != null
                        ? null
                        : _setup,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            ready
                                ? Icons.check
                                : _installed[selected.id] == true
                                ? Icons.play_arrow_rounded
                                : Icons.download_rounded,
                          ),
                    label: Text(
                      ready
                          ? '${selected.name} is active'
                          : _busy
                          ? 'Setting up ${selected.name}…'
                          : _installed[selected.id] == true
                          ? 'Use ${selected.name}'
                          : _service.downloadState == 'paused'
                          ? 'Resume download'
                          : 'Download ${selected.name} · ${_size(selected.sizeBytes)}',
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Wi-Fi recommended. Downloads contact Hugging Face and its delivery providers. You can close this panel while downloading.',
                  style: SovereignTheme.bodySans(
                    fontSize: 11,
                    context: context,
                    height: 1.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(LocalModel model) {
    final selected = model.id == _service.selectedModel.id;
    final installed = _installed[model.id] == true;
    final ready = _service.activeModelId == model.id;
    final requirement = _requirement(model);
    return Semantics(
      selected: selected,
      button: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: selected
              ? SovereignTheme.citronWash
              : SovereignTheme.getCardBg(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: selected
                  ? SovereignTheme.deepForest
                  : SovereignTheme.getBorder(context),
              width: selected ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('model-${model.id}'),
            onTap: _busy || requirement != null ? null : () => _select(model),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        selected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: SovereignTheme.deepForest,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          model.name,
                          style: SovereignTheme.bodySans(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? SovereignTheme.deepForest
                                : SovereignTheme.getTextPrimary(context),
                          ),
                        ),
                      ),
                      Text(
                        _size(model.sizeBytes),
                        style: SovereignTheme.bodySans(
                          fontSize: 12,
                          color: selected
                              ? SovereignTheme.deepForest
                              : SovereignTheme.getTextPrimary(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    requirement ??
                        (model.id == _service.supportedModels.first.id
                            ? 'Recommended starting point · smallest download'
                            : model.description),
                    style: SovereignTheme.bodySans(
                      fontSize: 12,
                      color: selected
                          ? SovereignTheme.deepForest
                          : SovereignTheme.getTextSecondary(context),
                      height: 1.4,
                    ),
                  ),
                  if (installed || selected)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            ready
                                ? 'Active · ready to chat'
                                : installed
                                ? 'Downloaded · setup required'
                                : selected
                                ? 'Selected'
                                : '',
                            style: SovereignTheme.bodySans(
                              fontSize: 11,
                              color: selected
                                  ? SovereignTheme.deepForest
                                  : SovereignTheme.getTextSecondary(context),
                            ),
                          ),
                        ),
                        if (installed)
                          IconButton(
                            tooltip: 'Remove ${model.name}',
                            onPressed: _busy ? null : () => _delete(model),
                            icon: const Icon(Icons.delete_outline, size: 18),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _size(int bytes) => bytes >= 1000000000
      ? '${(bytes / 1000000000).toStringAsFixed(2)} GB'
      : '${(bytes / 1000000).toStringAsFixed(0)} MB';
}
