import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/app_lock_service.dart';
import '../theme/sovereign_theme.dart';
import 'sovereign_app_logo.dart';

/// App Security Gate
/// - Directly loads and renders the Home Dashboard underneath
/// - Automatically pops up the native Biometric (Fingerprint/Face/PIN) dialog on startup
/// - Zero buttons required: completely automatic native prompt
class AppSecurityGate extends StatefulWidget {
  final Widget child;

  const AppSecurityGate({super.key, required this.child});

  @override
  State<AppSecurityGate> createState() => _AppSecurityGateState();
}

class _AppSecurityGateState extends State<AppSecurityGate> {
  @override
  void initState() {
    super.initState();
    // Prompt for biometric automatically on startup as soon as the first frame renders
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _triggerAutoBiometric();
    });
  }

  void _triggerAutoBiometric() {
    if (appLockService.isLocked && appLockService.isBiometricEnabled) {
      Future.delayed(const Duration(milliseconds: 150), () {
        if (mounted && appLockService.isLocked) {
          appLockService.authenticateBiometric();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appLockService,
      builder: (context, _) {
        final isLocked = appLockService.isLocked && appLockService.isBiometricEnabled;
        final isDark = Theme.of(context).brightness == Brightness.dark;

        return Stack(
          children: [
            // 1. Dashboard is always rendered immediately
            widget.child,

            // 2. Translucent privacy blur while waiting for biometric check
            if (isLocked)
              Positioned.fill(
                child: PopScope(
                  canPop: false,
                  child: GestureDetector(
                    onTap: () {
                      if (!appLockService.isAuthenticating) {
                        appLockService.authenticateBiometric();
                      }
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      color: (isDark ? SovereignTheme.darkObsidian : Colors.white).withValues(alpha: 0.90),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                        child: SafeArea(
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SovereignAppLogo(size: 72),
                                const SizedBox(height: 20),
                                Text(
                                  'VITT',
                                  style: GoogleFonts.lora(
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 2,
                                    color: SovereignTheme.getHeadingColor(context),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Touch fingerprint sensor to unlock',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    color: SovereignTheme.getTextSecondary(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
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
}
