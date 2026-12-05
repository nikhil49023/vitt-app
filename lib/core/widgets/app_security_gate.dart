import 'package:flutter/material.dart';
import '../services/app_lock_service.dart';
import 'sovereign_app_logo.dart';

/// Protect every route and exclude the hidden ledger from accessibility output.
class AppSecurityGate extends StatefulWidget {
  final Widget child;
  const AppSecurityGate({super.key, required this.child});
  @override
  State<AppSecurityGate> createState() => _AppSecurityGateState();
}

class _AppSecurityGateState extends State<AppSecurityGate>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      appLockService.lock();
    }
    if (state == AppLifecycleState.resumed) _unlock();
  }

  Future<void> _unlock() async {
    if (mounted &&
        appLockService.isLocked &&
        !appLockService.isAuthenticating) {
      await appLockService.authenticateBiometric();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appLockService,
    builder: (context, _) {
      final locked = appLockService.isLocked;
      return Stack(
        children: [
          Offstage(
            offstage: locked,
            child: ExcludeSemantics(
              excluding: locked,
              child: TickerMode(enabled: !locked, child: widget.child),
            ),
          ),
          if (locked)
            Positioned.fill(
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                child: SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SovereignAppLogo(size: 72),
                          const SizedBox(height: 24),
                          Text(
                            'Your ledger is locked',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Use your device fingerprint, face or screen lock to continue.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            onPressed: appLockService.isAuthenticating
                                ? null
                                : _unlock,
                            icon: const Icon(Icons.lock_open),
                            label: const Text('Unlock VITT'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
