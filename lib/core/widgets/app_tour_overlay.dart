import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/earthy_palettes.dart';

class AppTourOverlay extends StatefulWidget {
  final int currentTabIndex;
  final ValueChanged<int> onTabChanged;
  final VoidCallback onTourDismissed;

  const AppTourOverlay({
    super.key,
    required this.currentTabIndex,
    required this.onTabChanged,
    required this.onTourDismissed,
  });

  @override
  State<AppTourOverlay> createState() => _AppTourOverlayState();
}

class _AppTourOverlayState extends State<AppTourOverlay> {
  int _currentStep = 0;
  static const _totalSteps = 6;

  final List<Map<String, dynamic>> _tourData = [
    {
      'title': 'Welcome to VITT',
      'description':
          'A clear place for your money. Track transactions, plan ahead and explore your local records.',
      'icon': Icons.account_balance_wallet_rounded,
    },
    {
      'title': 'Dashboard & Cashflow Runway',
      'description':
          'View net monthly cashflow, recent notification-captured transactions, 30-day runway charts, and quick 1-tap action shortcuts.',
      'icon': Icons.dashboard_rounded,
    },
    {
      'title': 'Transactions & Receipt OCR',
      'description':
          'Search, filter, and categorize all expenses. Scan receipt images with on-device OCR or import PDF bank statements.',
      'icon': Icons.receipt_long_rounded,
    },
    {
      'title': 'Plan your next steps',
      'description':
          'Find budgets, savings goals, bills, splits, spending insights and calculators in Plan.',
      'icon': Icons.call_split_rounded,
    },
    {
      'title': 'AI Financial Advisor',
      'description':
          'Explore your local financial records with an optional on-device model. Answers can be inaccurate; check important figures.',
      'icon': Icons.auto_awesome_rounded,
    },
    {
      'title': 'Settings & privacy',
      'description':
          'Manage privacy, permissions, your language, appearance and accessibility preferences.',
      'icon': Icons.insights_rounded,
    },
  ];

  void _nextStep() {
    if (_currentStep < _totalSteps - 1) {
      setState(() {
        _currentStep++;
      });
      if (_currentStep > 0) {
        widget.onTabChanged((_currentStep - 1).clamp(0, 4));
      }
    } else {
      _finishTour();
    }
  }

  void _prevStep() {
    if (_currentStep > 0) {
      setState(() {
        _currentStep--;
      });
      if (_currentStep > 0) {
        widget.onTabChanged((_currentStep - 1).clamp(0, 4));
      } else {
        widget.onTabChanged(0);
      }
    }
  }

  Future<void> _finishTour() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('app_tour_completed', true);
    widget.onTourDismissed();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = EarthyPalette.current(
      EarthyPaletteMode.sandstoneMoss,
      isDark,
    );
    final activeData = _tourData[_currentStep];

    return Material(
      color: Colors.black54,
      child: SafeArea(
        child: Stack(
          children: [
            // Top Right Skip Button
            Positioned(
              top: 16,
              right: 16,
              child: TextButton(
                onPressed: _finishTour,
                child: Text(
                  'Skip Tour',
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),

            // Center Tour Card
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: palette.border, width: 1.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 20,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: palette.incomeGreenSoft,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        activeData['icon'] as IconData,
                        size: 32,
                        color: palette.incomeGreen,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      activeData['title'] as String,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      activeData['description'] as String,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: palette.textSecondary,
                        height: 1.4,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),

                    // Progress indicators & controls
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Step ${_currentStep + 1} of $_totalSteps',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: palette.textMuted,
                          ),
                        ),
                        Row(
                          children: [
                            if (_currentStep > 0)
                              OutlinedButton(
                                onPressed: _prevStep,
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(color: palette.border),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                child: Text(
                                  'Back',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: _nextStep,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: palette.brandPrimary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: Text(
                                _currentStep == _totalSteps - 1
                                    ? 'Get Started'
                                    : 'Next',
                                style: GoogleFonts.plusJakartaSans(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
