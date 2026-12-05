import '../../core/services/consent_service.dart';
import '../../core/legal/legal_content.dart';
import '../profile/privacy_policy_screen.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../onboarding/onboarding_screen.dart';
import '../../core/widgets/artha_loading_indicator.dart';

/// Auth Wrapper that checks authentication status and shows login or main app
/// Uses only local onboarding and versioned terms acceptance.
class AuthWrapper extends StatefulWidget {
  final Widget child;

  const AuthWrapper({super.key, required this.child});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  late Future<bool> _onboarding;
  late Future<bool> _terms;
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    _onboarding = _checkOnboardingComplete();
    _terms = ConsentService().isCurrent('terms');
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _onboarding,
      builder: (context, snapshot) {
        // Show loading while checking onboarding status
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildLoadingScreen(context, 'Opening your ledger…');
        }

        final onboardingComplete = snapshot.data ?? false;

        if (onboardingComplete) {
          return FutureBuilder<bool>(
            future: _terms,
            builder: (context, terms) {
              if (terms.connectionState != ConnectionState.done) {
                return _buildLoadingScreen(context, 'Opening VITT…');
              }
              if (terms.data == true) return widget.child;
              return Scaffold(
                body: SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      Text(
                        'Your privacy choices',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Review the updated VITT terms and privacy policy. Accepting terms does not enable notification access or diagnostics.',
                      ),
                      const SizedBox(height: 16),
                      const Text('Version ${LegalContent.version}'),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const PrivacyPolicyScreen(),
                          ),
                        ),
                        child: const Text('Read privacy & terms'),
                      ),
                      FilledButton(
                        onPressed: () async {
                          await ConsentService().record('terms', true);
                          if (mounted) setState(_refresh);
                        },
                        child: const Text('Accept terms'),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        } else {
          return OnboardingScreen(
            onComplete: () {
              // Force rebuild to re-check status
              setState(_refresh);
            },
          );
        }
      },
    );
  }

  Future<bool> _checkOnboardingComplete() async {
    // Check local storage only
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('onboarding_complete') ?? false;
  }

  Widget _buildLoadingScreen(BuildContext context, String message) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = isDark ? AppColors.aiAccent : AppColors.brandBlue;
    final iconColor = isDark ? AppColors.aiAccent : AppColors.brandBlue;
    final textColor = isDark ? AppColors.textDark : AppColors.brandInk;
    final subTextColor = isDark ? AppColors.textDarkMuted : AppColors.textMuted;

    final bgGradient = isDark
        ? const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.backgroundDark,
              AppColors.surfaceDark,
              AppColors.surfaceDarkRaised,
            ],
          )
        : const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.backgroundLight,
              AppColors.surfaceTint,
              Colors.white,
            ],
          );

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: bgGradient,
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Sovereign Vault Icon
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? [
                            AppColors.surfaceDarkRaised,
                            AppColors.surfaceDark,
                          ]
                        : [
                            AppColors.brandBlueSoft.withValues(alpha: 0.2),
                            AppColors.surfaceTint,
                          ],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: primaryColor.withValues(alpha: 0.3),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: primaryColor.withValues(alpha: 0.1),
                      blurRadius: 24,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: Icon(
                  Icons.shield_outlined,
                  size: 56,
                  color: iconColor,
                ),
              ),
              const SizedBox(height: 32),

              // Rotating loader
              const VittLoadingIndicator(
                size: 56,
              ),

              const SizedBox(height: 24),

              // Status message
              Text(
                message,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 8),

              // Privacy message
              Text(
                'Your financial records stay on this device',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: subTextColor,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 16),

              // Lock icon to emphasize privacy
              Icon(
                Icons.lock_outline_rounded,
                color: subTextColor.withValues(alpha: 0.6),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
