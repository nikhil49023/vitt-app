import '../../core/services/ocr_privacy_service.dart';
import '../../core/services/consent_service.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/services/notification_transaction_service.dart';
import '../../core/services/startup_permissions_service.dart';
import 'privacy_policy_screen.dart';
import '../transactions/notification_review_screen.dart';

class PrivacyPermissionsScreen extends StatefulWidget {
  final Future<void> Function() onExport;
  final Future<void> Function() onDelete;
  const PrivacyPermissionsScreen({
    super.key,
    required this.onExport,
    required this.onDelete,
  });
  @override
  State<PrivacyPermissionsScreen> createState() =>
      _PrivacyPermissionsScreenState();
}

class _PrivacyPermissionsScreenState extends State<PrivacyPermissionsScreen>
    with WidgetsBindingObserver {
  final _capture = NotificationTransactionService();
  Map<String, dynamic> _status = {};
  String? _error;
  bool _busy = false;
  bool _ocrEnabled = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final ocrEnabled = await ConsentService().isCurrent('ocr_diagnostics');
      final status = await _capture.captureStatus();
      if (mounted) {
        setState(() {
          _status = status;
          _ocrEnabled = ocrEnabled;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Capture status unavailable. Retry or open Android settings.',
        );
      }
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _refresh();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not complete this action. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sources = Map<String, dynamic>.from(_status['sources'] as Map? ?? {});
    final last = (_status['lastCapture'] as num?)?.toInt() ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & Permissions')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(),
            ),
          if (_error != null)
            MaterialBanner(
              content: Text(_error!),
              actions: [
                TextButton(onPressed: _refresh, child: const Text('Retry')),
              ],
            ),
          Text(
            'Payment capture',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Android access: ${_status['permissionGranted'] == true ? 'Granted' : 'Not granted'}\nListener: ${_status['connected'] == true ? 'Connected' : 'Disconnected'}\nProcessing: ${_status['consented'] == true ? 'Enabled' : 'Paused'}\nPending: ${_status['pending'] ?? 0}\nLast capture: ${last == 0 ? 'None yet' : DateTime.fromMillisecondsSinceEpoch(last).toLocal()}',
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => _run(() async {
                  await _capture.requestAccess(context);
                }),
                child: const Text('Manage notification access'),
              ),
              TextButton(
                onPressed: () => _run(_capture.revokeCaptureConsent),
                child: const Text('Pause capture'),
              ),
              TextButton(
                onPressed: () => _run(() async {
                  await _capture.rebindListener();
                  await _capture.startListening();
                  await _capture.syncBufferedNotifications();
                }),
                child: const Text('Reconnect & process'),
              ),
            ],
          ),
          ListTile(
            leading: const Icon(Icons.fact_check_outlined),
            title: const Text('Payment reviews'),
            subtitle: const Text('Correct, reject or undo captured payments.'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const NotificationReviewScreen(),
              ),
            ),
          ),
          const Divider(),
          ExpansionTile(
            title: const Text('Supported sources'),
            subtitle: const Text(
              'Choose which bank and payment apps VITT processes.',
            ),
            children: [
              for (final source in sources.entries)
                SwitchListTile(
                  title: Text(source.key),
                  value: source.value == true,
                  onChanged: (enabled) => _run(
                    () => _capture.setSourceEnabled(source.key, enabled),
                  ),
                ),
            ],
          ),
          const ListTile(
            leading: Icon(Icons.chat_bubble_outline),
            title: Text('WhatsApp and messaging'),
            subtitle: Text(
              'Excluded from capture. Uncertain supported alerts stay outside totals for review.',
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Send reminders'),
            subtitle: const Text(
              'Separate from reading payment notifications.',
            ),
            onTap: () => _run(() async {
              await startupPermissions
                  .requestNotificationPermissionOnUserAction(context);
            }),
          ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Android app permissions'),
            onTap: () => openAppSettings(),
          ),
          SwitchListTile(
            value: _ocrEnabled,
            title: const Text('Optional OCR & diagnostics'),
            subtitle: const Text(
              'Receipt recognition uses ML Kit metrics. Turn off to stop new OCR; restart to end the SDK session.',
            ),
            onChanged: (enabled) => _run(() async {
              if (enabled) {
                await OcrPrivacyService.request(context);
              } else {
                await OcrPrivacyService.disable();
              }
            }),
          ),
          const ListTile(
            leading: Icon(Icons.analytics_outlined),
            title: Text('Firebase diagnostics removed'),
            subtitle: Text(
              'No Firebase Analytics, Crashlytics or cloud messaging collection. Optional ML Kit diagnostics are described above.',
            ),
          ),
          const ListTile(
            leading: Icon(Icons.widgets_outlined),
            title: Text('Widget privacy'),
            subtitle: Text(
              'Home widgets show no balances. Open VITT to view your ledger.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.file_download_outlined),
            title: const Text('Export local records'),
            subtitle: const Text(
              'Save a readable JSON copy to a location you choose.',
            ),
            onTap: () => _run(widget.onExport),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Delete local financial data'),
            subtitle: const Text(
              'Pauses capture and clears records, reviews and financial caches. Previously exported copies remain.',
            ),
            onTap: () => _run(widget.onDelete),
          ),
          ListTile(
            leading: const Icon(Icons.policy_outlined),
            title: const Text('Privacy, terms & licences'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
            ),
          ),
        ],
      ),
    );
  }
}
