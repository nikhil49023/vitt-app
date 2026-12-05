import '../../core/widgets/vitt_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:vitt_app/core/widgets/vitt_animate.dart';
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
          _isBiometricSupported =
              canAuthenticateWithBiometrics || isDeviceSupported;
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
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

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
                  Row(
                    children: [
                      const SovereignAppLogo(size: 48),
                      const SizedBox(width: 14),
                      Text(
                        'vitt.',
                        style: SovereignTheme.displaySerif(
                          fontSize: 42,
                          context: context,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 48),
                  const VittPageIntro(
                    eyebrow: 'Your everyday companion',
                    title: 'Money, with\na little more meaning.',
                    description:
                        'A quiet place to track, plan, and find your own way forward.',
                  ),
                  Center(
                    child: VittOrbit(
                      size: 150,
                      color: headingCol.withValues(alpha: .45),
                    ),
                  ),
                  const SizedBox(height: 36),

                  // ── Error Banner ──────────────────────────────────────────
                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: SovereignTheme.terracottaWash,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: SovereignTheme.terracotta.withValues(
                            alpha: 0.4,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: SovereignTheme.terracotta,
                            size: 18,
                          ),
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
                    ).vittAnimate(context).fadeIn(),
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
                                onTap: () {
                                  if (_isBiometricAuthenticating) return;
                                  _authenticateBiometric();
                                },
                                icon: Icons.fingerprint_rounded,
                                label: _isBiometricAuthenticating
                                    ? 'Authenticating...'
                                    : 'Unlock with Biometrics',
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
                              label: 'Open your vault',
                              isPrimary: !_isBiometricSupported,
                              isLoading: false,
                              accentCol: accentCol,
                              isDark: isDark,
                            ),
                          ],
                        ),
                      )
                      .vittAnimate(context)
                      .fadeIn(delay: 300.ms)
                      .slideY(begin: 0.1, end: 0),

                  const SizedBox(height: 28),

                  // ── Privacy Note ──────────────────────────────────────────
                  Center(
                    child: Text(
                      'Financial records are encrypted on your device.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: secondaryText,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ).vittAnimate(context).fadeIn(delay: 450.ms),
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
        Expanded(
          child: Divider(color: color.withValues(alpha: 0.3), height: 1),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'or',
            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: color),
          ),
        ),
        Expanded(
          child: Divider(color: color.withValues(alpha: 0.3), height: 1),
        ),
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
    final content = isLoading
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(label, textAlign: TextAlign.center);
    if (isPrimary) {
      return FilledButton.icon(
        onPressed: isLoading ? null : onTap,
        icon: icon == null ? null : Icon(icon, size: 20),
        label: content,
        style: FilledButton.styleFrom(
          backgroundColor: SovereignTheme.ink,
          foregroundColor: SovereignTheme.onInk,
        ),
      );
    }
    return OutlinedButton.icon(
      onPressed: isLoading ? null : onTap,
      icon: icon == null ? null : Icon(icon, size: 20),
      label: content,
    );
  }
}
