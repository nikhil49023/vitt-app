import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:local_auth/local_auth.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../main.dart';
import '../../core/theme/sovereign_theme.dart';
import '../../core/widgets/sovereign_app_logo.dart';

/// VITT Login Screen — Earthy Flat Sovereign Design
/// Aligned with SovereignTheme: parchment bg, deepForest headings, flat cards.
/// Access Pathways:
///  1. Fingerprint / Biometric Quick Unlock (local_auth)
///  2. Sovereign Offline Vault Access (100% Private On-Device)
class LoginScreen extends StatefulWidget {
  final VoidCallback onLoginSuccess;

  const LoginScreen({super.key, required this.onLoginSuccess});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final LocalAuthentication _localAuth = LocalAuthentication();
  bool _isBiometricSupported = false;
  bool _isBiometricAuthenticating = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _checkBiometricSupport();
  }

  Future<void> _checkBiometricSupport() async {
    try {
      final canAuthenticateWithBiometrics = await _localAuth.canCheckBiometrics;
      final isDeviceSupported = await _localAuth.isDeviceSupported();
      if (mounted) {
        setState(() {
          _isBiometricSupported = canAuthenticateWithBiometrics || isDeviceSupported;
        });
      }
    } catch (e) {
      debugPrint('[LoginScreen] Error checking biometrics: $e');
    }
  }

  Future<void> _authenticateBiometric() async {
    setState(() {
      _isBiometricAuthenticating = true;
      _errorMessage = null;
    });

    try {
      final authenticated = await _localAuth.authenticate(
        localizedReason: 'Authenticate to unlock your VITT sovereign vault',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );

      if (authenticated) {
        authService.enableGuestMode();
        if (mounted) {
          widget.onLoginSuccess();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Biometric authentication failed: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isBiometricAuthenticating = false;
        });
      }
    }
  }

  void _enterOfflineVault() {
    authService.enableGuestMode();
    widget.onLoginSuccess();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = SovereignTheme.getPageBg(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final secondaryText = SovereignTheme.getTextSecondary(context);
    final borderCol = SovereignTheme.getBorder(context);
    final cardBg = SovereignTheme.getCardBg(context);
    final accentCol = isDark ? SovereignTheme.darkEmerald : SovereignTheme.deepForest;

    return Scaffold(
      backgroundColor: pageBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Brand Block ──────────────────────────────────────────
                  Center(
                    child: const SovereignAppLogo(size: 72)
                        .animate()
                        .fadeIn(duration: 500.ms)
                        .scale(delay: 80.ms, curve: Curves.easeOutBack),
                  ),
                  const SizedBox(height: 24),

                  Center(
                    child: Text(
                      'VITT',
                      style: GoogleFonts.lora(
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 4,
                        color: headingCol,
                      ),
                    ).animate().fadeIn(delay: 150.ms).slideY(begin: 0.15, end: 0),
                  ),

                  const SizedBox(height: 6),
                  Center(
                    child: Text(
                      'Sovereign Financial Intelligence',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: secondaryText,
                        letterSpacing: 1.0,
                      ),
                    ).animate().fadeIn(delay: 220.ms),
                  ),

                  const SizedBox(height: 48),

                  // ── Error Banner ──────────────────────────────────────────
                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: SovereignTheme.terracottaWash,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: SovereignTheme.terracotta.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded, color: SovereignTheme.terracotta, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                color: SovereignTheme.terracotta,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ).animate().fadeIn(),
                    const SizedBox(height: 20),
                  ],

                  // ── Action Card ───────────────────────────────────────────
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderCol, width: 0.8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 🖐️ Biometric Quick Unlock (if supported)
                        if (_isBiometricSupported) ...[
                          _buildActionButton(
                            context: context,
                            onTap: _isBiometricAuthenticating ? null : _authenticateBiometric,
                            icon: _isBiometricAuthenticating ? null : Icons.fingerprint_rounded,
                            label: _isBiometricAuthenticating ? 'Authenticating...' : 'Unlock with Biometrics',
                            isPrimary: true,
                            isLoading: _isBiometricAuthenticating,
                            accentCol: accentCol,
                            isDark: isDark,
                          ),
                          const SizedBox(height: 12),
                          _buildDivider(secondaryText),
                          const SizedBox(height: 12),
                        ],

                        // Sovereign Offline Vault Access
                        _buildActionButton(
                          context: context,
                          onTap: _enterOfflineVault,
                          icon: Icons.shield_outlined,
                          label: 'Enter Sovereign Vault',
                          isPrimary: !_isBiometricSupported,
                          isLoading: false,
                          accentCol: accentCol,
                          isDark: isDark,
                        ),
                      ],
                    ),
                  ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.1, end: 0),

                  const SizedBox(height: 28),

                  // ── Privacy Note ──────────────────────────────────────────
                  Center(
                    child: Text(
                      '🔒  100% Private — all financial data stays encrypted on your device',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: secondaryText,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ).animate().fadeIn(delay: 450.ms),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDivider(Color color) {
    return Row(
      children: [
        Expanded(child: Divider(color: color.withValues(alpha: 0.3), height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'or',
            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: color),
          ),
        ),
        Expanded(child: Divider(color: color.withValues(alpha: 0.3), height: 1)),
      ],
    );
  }

  Widget _buildActionButton({
    required BuildContext context,
    required VoidCallback? onTap,
    required IconData? icon,
    required String label,
    required bool isPrimary,
    required bool isLoading,
    required Color accentCol,
    required bool isDark,
  }) {
    final bgColor = isPrimary
        ? accentCol
        : (isDark ? SovereignTheme.darkSurfaceRaised : SovereignTheme.warmIvory);
    final textColor = isPrimary
        ? Colors.white
        : SovereignTheme.getTextPrimary(context);
    final borderColor = isPrimary
        ? Colors.transparent
        : SovereignTheme.getBorder(context);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 50,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: 0.8),
        ),
        child: isLoading
            ? Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: textColor),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: textColor, size: 20),
                    const SizedBox(width: 10),
                  ],
                  Text(
                    label,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                      letterSpacing: 0.1,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
