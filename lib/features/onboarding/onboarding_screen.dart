import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../main.dart' show authService;
import '../../core/services/data_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/sovereign_app_logo.dart';
import '../../core/theme/sovereign_theme.dart';
import '../../core/widgets/liquid_glass_container.dart';
import '../../core/services/device_hardware_guard.dart';

/// Onboarding Screen - Collects user profile information
/// First-time setup with personal, family, occupation, and business details
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onComplete;
  
  const OnboardingScreen({super.key, required this.onComplete});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _termsAccepted = false;

  // Audio Speech Guidance
  final AudioPlayer _audioPlayer = AudioPlayer();
  String _languageCode = 'en';
  bool _isAudioMuted = false;

  // Audio Speech Guidance

  // Form controllers
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _occupationController = TextEditingController();
  final _annualIncomeController = TextEditingController();

  // Validation error states
  String? _firstNameError;
  String? _occupationError;
  String? _annualIncomeError;
  
  // Family members
  int _adults = 1;
  int _children = 0;
  
  // Occupation options
  final List<String> _occupationOptions = [
    'Salaried Employee',
    'Self-Employed',
    'Business Owner',
    'Freelancer',
    'Student',
    'Retired',
    'Homemaker',
    'Other',
  ];
  
  String? _selectedOccupation;
  String? _selectedOnboardingLocation = 'Karnataka';
  final List<String> _onboardingLocations = [
    'Andhra Pradesh',
    'Arunachal Pradesh',
    'Assam',
    'Bihar',
    'Chhattisgarh',
    'Delhi NCR',
    'Goa',
    'Gujarat',
    'Haryana',
    'Himachal Pradesh',
    'Jharkhand',
    'Karnataka',
    'Kerala',
    'Madhya Pradesh',
    'Maharashtra',
    'Manipur',
    'Meghalaya',
    'Mizoram',
    'Nagaland',
    'Odisha',
    'Punjab',
    'Rajasthan',
    'Sikkim',
    'Tamil Nadu',
    'Telangana',
    'Tripura',
    'Uttar Pradesh',
    'Uttarakhand',
    'West Bengal',
  ];
  
  @override
  void initState() {
    super.initState();
    _detectUserLocation();
    _initOnboardingAudio();
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    _pageController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _occupationController.dispose();
    _annualIncomeController.dispose();
    super.dispose();
  }

  Future<void> _initOnboardingAudio() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _languageCode = prefs.getString('language_code') ?? 'en';
      await _playAudio('01_welcome.wav');
    } catch (e) {
      debugPrint('[OnboardingAudio] Init error: $e');
    }
  }

  Future<void> _playAudio(String filename) async {
    if (_isAudioMuted) return;
    try {
      await _audioPlayer.stop();
      final path = 'audio/onboarding/$_languageCode/$filename';
      debugPrint('[OnboardingAudio] Playing asset path: $path');
      await _audioPlayer.play(AssetSource(path));
    } catch (e) {
      debugPrint('[OnboardingAudio] Failed to play: $e');
    }
  }

  void _playAudioForPage(int page) {
    switch (page) {
      case 0:
        _playAudio('01_welcome.wav');
        break;
      case 1:
        _playAudio('02_terms.wav');
        break;
      case 2:
        _playAudio('03_name.wav');
        break;
      case 3:
        _playAudio('05_occupation.wav');
        break;
    }
  }

  Future<void> _detectUserLocation() async {
    // Location is entered manually by the user; default selection set locally.
    if (_selectedOnboardingLocation == null || _selectedOnboardingLocation!.isEmpty) {
      setState(() {
        _selectedOnboardingLocation = 'Maharashtra';
      });
    }
  }


  
  Future<void> _saveProfile() async {
    final prefs = await SharedPreferences.getInstance();
    
    // Save personal info
    final incomeText = _annualIncomeController.text.trim();
    await prefs.setString('user_first_name', _firstNameController.text.trim());
    await prefs.setString('user_last_name', _lastNameController.text.trim());
    await prefs.setString('user_occupation', _selectedOccupation ?? '');
    await prefs.setString('user_annual_income', incomeText);
    await prefs.setString('user_location', _selectedOnboardingLocation ?? 'Karnataka');
    await prefs.setInt('family_adults', _adults);
    await prefs.setInt('family_children', _children);

    // ── AI 50/30/20 Fixed Monthly Budget & Savings Goal Initialization ──
    final annualIncome = double.tryParse(incomeText) ?? 600000;
    final monthlyIncome = annualIncome > 0 ? (annualIncome / 12.0) : 50000.0;
    final userId = authService.currentUserId;

    final needsLimit = monthlyIncome * 0.50;
    final wantsLimit = monthlyIncome * 0.30;
    final savingsTarget = monthlyIncome * 0.20;

    await prefs.setDouble('ai_monthly_income', monthlyIncome);
    await prefs.setDouble('ai_savings_target', savingsTarget);

    // Create baseline editable category budgets in SQLite
    await dataService.createBudget(userId: userId, name: 'Housing & Rent', amount: needsLimit * 0.40, category: 'Rent & Housing');
    await dataService.createBudget(userId: userId, name: 'Groceries & Supplies', amount: needsLimit * 0.35, category: 'Groceries');
    await dataService.createBudget(userId: userId, name: 'Utilities & Bills', amount: needsLimit * 0.25, category: 'Utilities');
    await dataService.createBudget(userId: userId, name: 'Dining & Outings', amount: wantsLimit * 0.50, category: 'Food & Dining');
    await dataService.createBudget(userId: userId, name: 'Shopping & Lifestyle', amount: wantsLimit * 0.50, category: 'Shopping');

    debugPrint('[Onboarding] AI initial 50/30/20 monthly budget & savings goal created.');

    // Mark onboarding complete
    await prefs.setBool('onboarding_complete', true);
  }
  
  Future<void> _saveAISetup() async {
    // No cloud AI keys needed — all AI runs on-device via LiteRT-LM
  }

  bool _validatePage(int page) {
    setState(() {
      _firstNameError = null;
      _occupationError = null;
      _annualIncomeError = null;
    });

    if (page == 2) {
      bool isValid = true;
      if (_firstNameController.text.trim().isEmpty) {
        setState(() {
          _firstNameError = 'First name is required';
        });
        isValid = false;
      }
      final incomeText = _annualIncomeController.text.trim();
      if (incomeText.isNotEmpty) {
        final income = double.tryParse(incomeText);
        if (income == null || income < 0) {
          setState(() {
            _annualIncomeError = 'Please enter a valid positive number';
          });
          isValid = false;
        }
      }
      return isValid;
    }
    
    if (page == 3) {
      if (_selectedOccupation == null || _selectedOccupation!.isEmpty) {
        setState(() {
          _occupationError = 'Please select your occupation';
        });
        return false;
      }
      return true;
    }
    
    return true;
  }

  void _nextPage() {
    if (_currentPage < 3) {
      if (_currentPage == 0 && !_termsAccepted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please accept the Terms & Privacy Policy to continue.'),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }
      if (!_validatePage(_currentPage)) {
        return;
      }
      if (_currentPage == 1) {
        _saveAISetup();
      }
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  void _previousPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  Future<void> _completeOnboarding() async {
    if (!_validatePage(_currentPage)) {
      return;
    }
    await _saveProfile();
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: SovereignTheme.getPageBg(context),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 12),
            
            // Stepper Header with Audio Assist Toggle
            Row(
              children: [
                Expanded(child: _buildStepper(isDark, theme)),
                IconButton(
                  icon: Icon(
                    _isAudioMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    color: theme.colorScheme.primary,
                    size: 22,
                  ),
                  tooltip: _isAudioMuted ? 'Unmute Audio Assist' : 'Mute Audio Assist',
                  onPressed: () {
                    setState(() {
                      _isAudioMuted = !_isAudioMuted;
                    });
                    if (!_isAudioMuted) {
                      _playAudioForPage(_currentPage);
                    } else {
                      _audioPlayer.stop();
                    }
                  },
                ),
                const SizedBox(width: 8),
              ],
            ),
            
            // Page content
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (page) {
                  setState(() => _currentPage = page);
                  _playAudioForPage(page);
                },
                children: [
                  _buildWelcomePage(theme, isDark),
                  _buildAISetupPage(theme, isDark),
                  _buildPersonalInfoPage(theme, isDark),
                  _buildFamilyOccupationPage(theme, isDark),
                ],
              ),
            ),

            // Navigation buttons
            _buildNavigationButtons(isDark, theme),
          ],
        ),
      ),
    );
  }

  Widget _buildStepper(bool isDark, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(4, (index) {
          final isCompleted = index < _currentPage;
          final isActive = index == _currentPage;
          final stepColor = isActive
              ? (isDark ? AppColors.aiAccent : theme.colorScheme.primary)
              : isCompleted
                  ? (isDark ? AppColors.primaryDark : theme.colorScheme.primary.withValues(alpha: 0.8))
                  : (isDark ? Colors.white12 : Colors.grey[300]!);

          return Expanded(
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: isActive ? 34 : 26,
                  height: isActive ? 34 : 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isActive
                        ? stepColor.withValues(alpha: 0.15)
                        : isCompleted
                            ? stepColor.withValues(alpha: 0.1)
                            : Colors.transparent,
                    border: Border.all(
                      color: stepColor,
                      width: isActive ? 2 : 1.5,
                    ),
                    boxShadow: [
                      if (isActive)
                        BoxShadow(
                          color: stepColor.withValues(alpha: 0.3),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                    ],
                  ),
                  child: Center(
                    child: isCompleted
                        ? Icon(Icons.check_rounded, size: 14, color: stepColor)
                        : Text(
                            '${index + 1}',
                            style: GoogleFonts.plusJakartaSans(
                              color: isActive
                                  ? (isDark ? Colors.white : theme.colorScheme.primary)
                                  : (isDark ? Colors.white38 : Colors.grey[600]),
                              fontSize: isActive ? 12 : 10,
                              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                  ),
                ),
                if (index < 3)
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      height: 2,
                      color: isCompleted
                          ? (isDark ? AppColors.primaryDark : theme.colorScheme.primary)
                          : (isDark ? Colors.white12 : Colors.grey[300]!),
                    ),
                  ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildNavigationButtons(bool isDark, ThemeData theme) {
    final activeColor = isDark ? AppColors.aiAccent : theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Row(
        children: [
          if (_currentPage > 0)
            Expanded(
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: OutlinedButton(
                  onPressed: _previousPage,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isDark ? Colors.white : theme.colorScheme.primary,
                    side: BorderSide(
                      color: isDark ? Colors.white24 : Colors.grey[300]!,
                      width: 1.2,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    'Back',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                    ),
                  ),
                ),
              ),
            ),
          if (_currentPage > 0) const SizedBox(width: 16),
          Expanded(
            child: Container(
              height: 52,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: _currentPage == 0 && !_termsAccepted
                      ? [Colors.grey[400]!, Colors.grey[500]!]
                      : isDark
                          ? [AppColors.brandBlue, AppColors.aiAccent]
                          : [theme.colorScheme.primary, const Color(0xFF134074)],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  if (_currentPage > 0 || _termsAccepted)
                    BoxShadow(
                      color: activeColor.withValues(alpha: isDark ? 0.35 : 0.15),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                ],
              ),
              child: ElevatedButton(
                onPressed: (_currentPage == 0 && !_termsAccepted)
                    ? null
                    : (_currentPage == 3 ? _completeOnboarding : _nextPage),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  _currentPage == 3 ? 'Get Started' : 'Continue',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildWelcomePage(ThemeData theme, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        children: [
          const SizedBox(height: 24),
          // Logo/Icon
          const SovereignAppLogo(size: 110)
              .animate()
              .scale(delay: 200.ms, duration: 600.ms, curve: Curves.elasticOut)
              .fadeIn(),
          const SizedBox(height: 32),
          Text(
            'Welcome to VITT',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              color: isDark ? Colors.white : AppColors.brandInk,
            ),
            textAlign: TextAlign.center,
          ).animate().fadeIn(delay: 250.ms).slideY(begin: 0.1, curve: Curves.easeOutCubic),
          const SizedBox(height: 12),
          Text(
            'Your personal AI-powered financial advisor.\nLet\'s set up your profile for personalized insights.',
            style: GoogleFonts.inter(
              fontSize: 15,
              height: 1.5,
              color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
            ),
            textAlign: TextAlign.center,
          ).animate().fadeIn(delay: 350.ms).slideY(begin: 0.1, curve: Curves.easeOutCubic),
          const SizedBox(height: 36),
          
          // Feature highlights (Active & Coming Soon roadmap)
          _buildFeatureCard(
            theme,
            isDark,
            Icons.notifications_active_rounded,
            'UPI & SMS Auto-Sync',
            'Automated transaction tracking on-device with OTP filtering',
          ).animate().fadeIn(delay: 400.ms).slideX(begin: -0.05, curve: Curves.easeOutCubic),
          const SizedBox(height: 10),
          _buildFeatureCard(
            theme,
            isDark,
            Icons.family_restroom_rounded,
            'P2P Family Sync',
            'Track household expenses via secure peer-to-peer sync',
          ).animate().fadeIn(delay: 500.ms).slideX(begin: -0.05, curve: Curves.easeOutCubic),
          const SizedBox(height: 10),
          _buildFeatureCard(
            theme,
            isDark,
            Icons.schedule_rounded,
            'Feature Roadmap (Coming Soon)',
            'Voice Assistant, Rewards Voucher Store & Tax Calculator',
          ).animate().fadeIn(delay: 600.ms).slideX(begin: -0.05, curve: Curves.easeOutCubic),
          const SizedBox(height: 28),

          // Legal Compliance Notice Card (Notice & Consent)
          LiquidGlassContainer(
            borderRadius: 20,
            isDark: isDark,
            borderWidth: 1.2,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark 
                    ? Colors.white.withValues(alpha: 0.02) 
                    : Colors.white.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.gavel_rounded, 
                        color: isDark ? AppColors.aiAccent : theme.colorScheme.primary, 
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Legal Notice & Data Consent',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: isDark ? Colors.white : theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Vitt is a 100% offline-first sovereign finance companion with on-device AI to help you analyze and manage your finances locally. You can manually log transactions or upload bank statements safely. All financial records stay encrypted on your device and are never shared with cloud servers or advertisers.',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      height: 1.45,
                      color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: _termsAccepted,
                          activeColor: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                          onChanged: (val) {
                            HapticFeedback.lightImpact();
                            setState(() {
                              _termsAccepted = val ?? false;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            setState(() {
                              _termsAccepted = !_termsAccepted;
                            });
                          },
                          child: RichText(
                            text: TextSpan(
                              text: 'I consent to the tracking policy and agree to the ',
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
                              ),
                              children: [
                                WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: InkWell(
                                    onTap: () {
                                      HapticFeedback.mediumImpact();
                                      _showUserPolicyModal(context);
                                    },
                                    child: Text(
                                      'Terms of Service & Privacy Policy',
                                      style: GoogleFonts.inter(
                                        color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
                                        fontWeight: FontWeight.bold,
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ).animate().fadeIn(delay: 750.ms),
        ],
      ),
    );
  }

  void _showUserPolicyModal(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF090D14) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          expand: false,
          builder: (context, scrollController) {
            return Column(
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Terms & Privacy Policy',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: isDark ? Colors.white : AppColors.brandInk,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'DPDP Act 2023 & Google Play Compliant',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: isDark ? AppColors.textDarkMuted : Colors.grey[600],
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(24),
                    children: [
                      _buildPolicySection(
                        theme,
                        isDark,
                        '1. DPDP Privacy Notice (India)',
                        'Vitt is fully compliant with the Digital Personal Data Protection (DPDP) Act, 2023. We act strictly as a local-first Data Fiduciary. All personal financial records, transaction alerts, and ledger balance statements are securely processed and encrypted locally on your device.',
                      ),
                      _buildPolicySection(
                        theme,
                        isDark,
                        '2. Data Collection (Manual & Local Imports)',
                        'Vitt processes financial data that you manually log or choose to import locally via bank statements or receipt documents. Vitt does NOT perform any background notification reading, SMS scanning, or email parsing. All processing of imported documents occurs locally on your device.',
                      ),
                      _buildPolicySection(
                        theme,
                        isDark,
                        '3. Data Localization & Safety',
                        'In compliance with RBI regulations, all localized transaction databases are stored strictly within India (locally encrypted on your phone). No third-party or advertising agency ever has access to your ledger details.',
                      ),
                      _buildPolicySection(
                        theme,
                        isDark,
                        '4. Sovereign On-Device Vault & Biometric Security',
                        'VITT operates completely on-device without requiring any cloud account. Access to your ledger is secured directly through device biometrics (Fingerprint / Face Unlock / PIN) and hardware-backed SQLCipher encryption. No authentication credentials or personal details are uploaded.',
                      ),
                      _buildPolicySection(
                        theme,
                        isDark,
                        '5. AI Assistant (Not SEBI Registered)',
                        'The AI Assistant operates using 100% on-device local LLMs via LiteRT-LM. All advisory insights are for educational and planning purposes only. VITT is NOT a registered SEBI investment adviser. Consult a certified financial planner before making crucial investments.',
                      ),
                      _buildPolicySection(
                        theme,
                        isDark,
                        '6. Right to Erasure & Access',
                        'You have the complete right to request data erasure or rectification. Using the "Delete My Account" button in settings will instantly and permanently delete your profile, preferences, secure tokens, and local databases.',
                      ),
                      _buildPolicySection(
                        theme,
                        isDark,
                        '7. Developer Support & DPDP Inquiries',
                        'Vitt is developed and maintained by a solo developer. For any data complaints, inquiries, or support requests under the DPDP Act, please reach out directly via email:\nEmail: vitt.companion@gmail.com',
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Container(
                    height: 52,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? [AppColors.brandBlue, AppColors.aiAccent]
                            : [theme.colorScheme.primary, const Color(0xFF134074)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        'Close & Agree',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildPolicySection(ThemeData theme, bool isDark, String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: GoogleFonts.inter(
              height: 1.5,
              fontSize: 13,
              color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildFeatureCard(ThemeData theme, bool isDark, IconData icon, String title, String subtitle) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : AppColors.borderSubtle,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark 
                  ? AppColors.aiAccent.withValues(alpha: 0.1) 
                  : theme.colorScheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              icon, 
              color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: isDark ? Colors.white : AppColors.brandInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildPersonalInfoPage(ThemeData theme, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tell us about yourself',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              fontSize: 26,
              letterSpacing: -0.6,
              color: isDark ? Colors.white : AppColors.brandInk,
            ),
          ).animate().fadeIn().slideY(begin: 0.1, curve: Curves.easeOutCubic),
          const SizedBox(height: 6),
          Text(
            'This helps us personalize your financial advice',
            style: GoogleFonts.inter(
              color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
              fontSize: 14.5,
            ),
          ).animate().fadeIn(delay: 100.ms),
          const SizedBox(height: 32),
          
          // First Name
          _buildTextField(
            controller: _firstNameController,
            label: 'First Name',
            icon: Icons.person_outline_rounded,
            hint: 'Enter your first name',
            errorText: _firstNameError,
          ).animate().fadeIn(delay: 200.ms).slideX(begin: 0.05, curve: Curves.easeOutCubic),
          const SizedBox(height: 20),
          
          // Last Name
          _buildTextField(
            controller: _lastNameController,
            label: 'Last Name',
            icon: Icons.badge_outlined,
            hint: 'Enter your last name',
          ).animate().fadeIn(delay: 300.ms).slideX(begin: 0.05, curve: Curves.easeOutCubic),
          const SizedBox(height: 20),
          
          // Annual Income
          _buildTextField(
            controller: _annualIncomeController,
            label: 'Annual Income (₹)',
            icon: Icons.currency_rupee_rounded,
            hint: 'e.g., 600000',
            keyboardType: TextInputType.number,
            errorText: _annualIncomeError,
          ).animate().fadeIn(delay: 400.ms).slideX(begin: 0.05, curve: Curves.easeOutCubic),
          const SizedBox(height: 20),

          // User Location dropdown
          Text(
            'Location (State)',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _selectedOnboardingLocation,
            dropdownColor: isDark ? const Color(0xFF0F1E36) : Colors.white,
            style: GoogleFonts.inter(color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              prefixIcon: Icon(
                Icons.location_on_outlined,
                color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
              ),
              hintText: 'Select your state',
              filled: true,
              fillColor: isDark 
                  ? Colors.white.withValues(alpha: 0.02) 
                  : Colors.grey[50]!,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: isDark ? Colors.white10 : Colors.grey[300]!,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: isDark ? Colors.white10 : Colors.grey[300]!,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
                  width: 1.5,
                ),
              ),
            ),
            items: _onboardingLocations.map((loc) {
              return DropdownMenuItem(value: loc, child: Text(loc));
            }).toList(),
            onChanged: (val) => setState(() => _selectedOnboardingLocation = val),
          ).animate().fadeIn(delay: 450.ms).slideX(begin: 0.05, curve: Curves.easeOutCubic),
          const SizedBox(height: 28),
          
          // Info note
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark 
                  ? AppColors.aiAccent.withValues(alpha: 0.05) 
                  : theme.colorScheme.primary.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark 
                    ? AppColors.aiAccent.withValues(alpha: 0.15) 
                    : theme.colorScheme.primary.withValues(alpha: 0.15),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 20,
                  color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Your data is stored securely on your device and never shared.',
                    style: GoogleFonts.inter(
                      color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ).animate().fadeIn(delay: 500.ms),
        ],
      ),
    );
  }
  
  Widget _buildFamilyOccupationPage(ThemeData theme, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Family & Occupation',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              fontSize: 26,
              letterSpacing: -0.6,
              color: isDark ? Colors.white : AppColors.brandInk,
            ),
          ).animate().fadeIn().slideY(begin: 0.1, curve: Curves.easeOutCubic),
          const SizedBox(height: 6),
          Text(
            'Help us understand your household expenses better',
            style: GoogleFonts.inter(
              color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
              fontSize: 14.5,
            ),
          ).animate().fadeIn(delay: 100.ms),
          const SizedBox(height: 32),
          
          // Occupation Dropdown
          Text(
            'Occupation',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _selectedOccupation,
            dropdownColor: isDark ? const Color(0xFF0F1E36) : Colors.white,
            style: GoogleFonts.inter(color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              prefixIcon: Icon(
                Icons.work_outline_rounded,
                color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
              ),
              hintText: 'Select your occupation',
              errorText: _occupationError,
              filled: true,
              fillColor: isDark 
                  ? Colors.white.withValues(alpha: 0.02) 
                  : Colors.grey[50]!,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: isDark ? Colors.white10 : Colors.grey[300]!,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: isDark ? Colors.white10 : Colors.grey[300]!,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
                  width: 1.5,
                ),
              ),
            ),
            items: _occupationOptions.map((occ) {
              return DropdownMenuItem(value: occ, child: Text(occ));
            }).toList(),
            onChanged: (val) => setState(() => _selectedOccupation = val),
          ).animate().fadeIn(delay: 200.ms).slideX(begin: 0.05, curve: Curves.easeOutCubic),
          const SizedBox(height: 32),
          
          // Family Members
          Text(
            'Family Members',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              fontSize: 18,
              color: isDark ? Colors.white : AppColors.brandInk,
            ),
          ),
          const SizedBox(height: 16),
          
          // Adults counter
          _buildCounterRow(
            theme,
            isDark,
            'Adults (18+ years)',
            Icons.person_rounded,
            _adults,
            (val) => setState(() => _adults = val),
            min: 1,
            max: 10,
          ).animate().fadeIn(delay: 300.ms).slideX(begin: 0.05, curve: Curves.easeOutCubic),
          const SizedBox(height: 14),
          
          // Children counter
          _buildCounterRow(
            theme,
            isDark,
            'Children (under 18)',
            Icons.child_care_rounded,
            _children,
            (val) => setState(() => _children = val),
            min: 0,
            max: 10,
          ).animate().fadeIn(delay: 400.ms).slideX(begin: 0.05, curve: Curves.easeOutCubic),
          const SizedBox(height: 28),
          
          // Summary card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [
                        AppColors.aiAccent.withValues(alpha: 0.1),
                        AppColors.brandBlue.withValues(alpha: 0.1),
                      ]
                    : [
                        theme.colorScheme.primary.withValues(alpha: 0.08),
                        theme.colorScheme.primary.withValues(alpha: 0.03),
                      ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark 
                    ? AppColors.aiAccent.withValues(alpha: 0.15) 
                    : theme.colorScheme.primary.withValues(alpha: 0.12),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.family_restroom_rounded,
                  size: 40,
                  color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Family of ${_adults + _children}',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: isDark ? Colors.white : AppColors.brandInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$_adults adult${_adults > 1 ? 's' : ''}, $_children child${_children != 1 ? 'ren' : ''}',
                        style: GoogleFonts.inter(
                          color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ).animate().fadeIn(delay: 500.ms).scale(begin: const Offset(0.98, 0.98)),
        ],
      ),
    );
  }
  
  Widget _buildAISetupPage(ThemeData theme, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Configure your AI Assistant',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              fontSize: 26,
              letterSpacing: -0.6,
              color: isDark ? Colors.white : AppColors.brandInk,
            ),
          ).animate().fadeIn().slideY(begin: 0.1, curve: Curves.easeOutCubic),
          const SizedBox(height: 8),
          Text(
            'Vitt uses a local, private financial LLM that runs entirely on your device. There is no cloud transmission, and no API keys or internet connection are required.',
            style: GoogleFonts.inter(
              color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
              fontSize: 14.5,
              height: 1.45,
            ),
          ).animate().fadeIn(delay: 100.ms),
          const SizedBox(height: 28),

          // Glowing Security Shield Center
          Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (isDark ? AppColors.aiAccent : theme.colorScheme.primary).withValues(alpha: 0.12),
                        blurRadius: 36,
                        spreadRadius: 8,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F1E36) : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: (isDark ? AppColors.aiAccent : theme.colorScheme.primary).withValues(alpha: 0.25),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    Icons.security_rounded,
                    size: 44,
                    color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
                  ),
                ).animate(onPlay: (controller) => controller.repeat(reverse: true))
                 .scale(end: const Offset(1.06, 1.06), duration: 1500.ms, curve: Curves.easeInOutSine),
              ],
            ),
          ).animate().fadeIn(delay: 200.ms),
          const SizedBox(height: 28),

          // Hardware Inspection & AI Model Recommendation Card
          FutureBuilder<HardwareRecommendation>(
            future: DeviceHardwareGuard.getHardwareRecommendation(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rec = snapshot.data!;
              final isCapable = rec.isAiCapable;

              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isCapable
                      ? (isDark ? const Color(0xFF0D1E35).withValues(alpha: 0.5) : const Color(0xFFE0F2FE).withValues(alpha: 0.5))
                      : AppColors.expense.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isCapable
                        ? (isDark ? AppColors.aiAccent.withValues(alpha: 0.4) : AppColors.brandBlue.withValues(alpha: 0.4))
                        : AppColors.expense.withValues(alpha: 0.3),
                    width: 1.2,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          isCapable ? Icons.memory_rounded : Icons.lock_outline_rounded,
                          color: isCapable ? (isDark ? AppColors.aiAccent : AppColors.brandBlue) : AppColors.expense,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            rec.title,
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: isDark ? Colors.white : AppColors.brandInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      rec.description,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        height: 1.4,
                        color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.bolt_rounded, size: 16, color: Colors.amber),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Privacy vs Hardware Note: On-device AI provides 100% local privacy, but uses high processing power causing minor heat and faster battery drain.',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                height: 1.3,
                                color: isDark ? Colors.amber[200] : Colors.amber[900],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ).animate().fadeIn(delay: 250.ms),
          const SizedBox(height: 24),

          // Mandatory Legal Disclosures & Disclaimers Section
          LiquidGlassContainer(
            borderRadius: 20,
            isDark: isDark,
            borderWidth: 1.2,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark 
                    ? Colors.white.withValues(alpha: 0.02) 
                    : Colors.white.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.gavel_rounded, color: isDark ? AppColors.aiAccent : theme.colorScheme.primary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Legal Disclaimers & Disclosures',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: isDark ? Colors.white : theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '⚖️ Mandated Disclaimer: This AI provides financial information for educational purposes only. It is not a financial advisor, and its outputs do not constitute professional investment, legal, or tax advice. Vitt does not offer regulated financial or investment advisory.',
                    style: GoogleFonts.inter(
                      color: isDark ? Colors.white : AppColors.brandInk,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '🤖 On-Device AI: All AI chat processing runs entirely on-device via LiteRT-LM. No data leaves your phone. No internet connection required.',
                    style: GoogleFonts.inter(
                      color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '🇮🇳 SEBI Guidelines: All generated projections, savings goals, and spending analysis are algorithmic recommendations and do not constitute registered, licensed investment or research advisory under SEBI (Investment Advisers) Regulations, 2013.',
                    style: GoogleFonts.inter(
                      color: isDark ? AppColors.textDarkMuted : AppColors.textMuted,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ).animate().fadeIn(delay: 300.ms),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    String? errorText,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: isDark ? Colors.white70 : Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          style: GoogleFonts.inter(color: isDark ? Colors.white : Colors.black87, fontSize: 15),
          decoration: InputDecoration(
            prefixIcon: Icon(
              icon,
              color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
            ),
            hintText: hint,
            hintStyle: GoogleFonts.inter(color: isDark ? Colors.white30 : Colors.black38, fontSize: 14),
            errorText: errorText,
            filled: true,
            fillColor: isDark 
                ? Colors.white.withValues(alpha: 0.02) 
                : Colors.grey[50]!,
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: isDark ? Colors.white10 : Colors.grey[300]!,
                width: 1.0,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
                width: 1.5,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(
                color: Colors.redAccent,
                width: 1.0,
              ),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(
                color: Colors.redAccent,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
  
  Widget _buildCounterRow(
    ThemeData theme,
    bool isDark,
    String label,
    IconData icon,
    int value,
    Function(int) onChanged, {
    int min = 0,
    int max = 10,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : AppColors.borderSubtle,
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon, 
            color: isDark ? AppColors.aiAccent : theme.colorScheme.primary,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14.5,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : AppColors.brandInk,
              ),
            ),
          ),
          // Decrease button
          IconButton(
            onPressed: value > min ? () {
              HapticFeedback.lightImpact();
              onChanged(value - 1);
            } : null,
            icon: Icon(
              Icons.remove_circle_outline_rounded,
              color: value > min 
                  ? (isDark ? AppColors.aiAccent : theme.colorScheme.primary)
                  : (isDark ? Colors.white12 : Colors.grey[300]!),
            ),
          ),
          // Value
          Container(
            width: 32,
            alignment: Alignment.center,
            child: Text(
              '$value',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : AppColors.brandInk,
              ),
            ),
          ),
          // Increase button
          IconButton(
            onPressed: value < max ? () {
              HapticFeedback.lightImpact();
              onChanged(value + 1);
            } : null,
            icon: Icon(
              Icons.add_circle_outline_rounded,
              color: value < max 
                  ? (isDark ? AppColors.aiAccent : theme.colorScheme.primary)
                  : (isDark ? Colors.white12 : Colors.grey[300]!),
            ),
          ),
        ],
      ),
    );
  }
}

/// Helper to check if onboarding is complete
Future<bool> isOnboardingComplete() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool('onboarding_complete') ?? false;
}

/// Get user profile data
Future<Map<String, dynamic>> getUserProfile() async {
  final prefs = await SharedPreferences.getInstance();
  return {
    'firstName': prefs.getString('user_first_name') ?? '',
    'lastName': prefs.getString('user_last_name') ?? '',
    'occupation': prefs.getString('user_occupation') ?? '',
    'annualIncome': prefs.getString('user_annual_income') ?? '',
    'familyAdults': prefs.getInt('family_adults') ?? 1,
    'familyChildren': prefs.getInt('family_children') ?? 0,
    'hasBusiness': prefs.getBool('has_business') ?? false,
    'businessName': prefs.getString('business_name') ?? '',
    'businessType': prefs.getString('business_type') ?? '',
    'businessContact': prefs.getString('business_contact') ?? '',
    'businessLocation': prefs.getString('business_location') ?? '',
    'businessDescription': prefs.getString('business_description') ?? '',
    'shareBusinessInfo': prefs.getBool('share_business_info') ?? false,
  };
}
