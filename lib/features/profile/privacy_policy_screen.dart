import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/sovereign_theme.dart';

/// Privacy Policy & Legal Terms Screen
/// Compliant with Google Play Financial Services & Notification Listener Policies,
/// and India's Digital Personal Data Protection (DPDP) Act.
class PrivacyPolicyScreen extends StatefulWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
  int _selectedTab = 0; // 0: Privacy Policy, 1: Terms of Service

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = SovereignTheme.getPageBg(context);
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final secondaryText = SovereignTheme.getTextSecondary(context);
    final accentCol = isDark ? SovereignTheme.lotusPink : SovereignTheme.deepForest;

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: headingCol),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Legal & Data Sovereignty',
          style: SovereignTheme.displaySerif(fontSize: 18, context: context),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          // Segmented Tab Switcher
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F1B14) : const Color(0xFFEBE6DC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderCol, width: 0.8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildTabButton(
                      index: 0,
                      label: 'Privacy Policy',
                      icon: Icons.shield_outlined,
                      isSelected: _selectedTab == 0,
                      accentColor: accentCol,
                      isDark: isDark,
                    ),
                  ),
                  Expanded(
                    child: _buildTabButton(
                      index: 1,
                      label: 'Terms of Service',
                      icon: Icons.gavel_outlined,
                      isSelected: _selectedTab == 1,
                      accentColor: accentCol,
                      isDark: isDark,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Content Area
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: _selectedTab == 0
                  ? _buildPrivacyPolicyContent(cardBg, borderCol, headingCol, secondaryText, accentCol, isDark)
                  : _buildTermsOfServiceContent(cardBg, borderCol, headingCol, secondaryText, accentCol, isDark),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton({
    required int index,
    required String label,
    required IconData icon,
    required bool isSelected,
    required Color accentColor,
    required bool isDark,
  }) {
    return GestureDetector(
      onTap: () => setState(() => _selectedTab = index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? SovereignTheme.darkSurfaceRaised : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? accentColor : SovereignTheme.ashGrey,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? accentColor : SovereignTheme.ashGrey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrivacyPolicyContent(
    Color cardBg,
    Color borderCol,
    Color headingCol,
    Color secondaryText,
    Color accentCol,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Hero Highlight Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0C2417) : const Color(0xFFE8F5E9),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFF00E676).withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(
                  color: Color(0xFF00E676),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_rounded, color: Color(0xFF071710), size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Zero-Cloud Data Sovereignty',
                      style: GoogleFonts.lora(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: headingCol,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'VITT never uploads, transmits, or sells your financial transactions, bank statements, or personal records. 100% of your financial processing and AI companion reasoning occurs locally on your phone.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        height: 1.45,
                        color: secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        _buildLegalSection(
          title: '1. Information We Process Locally',
          body: '• Financial Ledger Entries: Income, expense amounts, categories, dates, and merchant notes input manually or auto-logged.\n'
              '• Bank Transaction Notifications: Incoming debit/credit alerts processed in real-time on-device (see Section 2).\n'
              '• Khata / Debt Balances: Split records, lending records, and repayments.\n'
              '• Financial Goals & Budgets: Target deadlines and savings progress records.\n'
              '• Encryption Keys: Cryptographic master keys generated and kept strictly inside your hardware Android Keystore.',
          cardBg: cardBg,
          borderCol: borderCol,
          headingCol: headingCol,
          secondaryText: secondaryText,
        ),

        _buildLegalSection(
          title: '2. Notification Access & Banking Alerts',
          body: 'To automatically track your UPI debits and credits without requiring risky SMS inbox permissions, VITT requests Android Notification Listener access:\n\n'
              '• Strictly Filtered: VITT only reads notifications dispatched from recognized financial and banking apps (Google Pay, PhonePe, Paytm, CRED, SBI, HDFC, ICICI, Axis, Kotak, etc.).\n'
              '• Personal Messages Ignored: Notifications from WhatsApp, Telegram, personal SMS, and non-financial apps are instantly discarded without processing or storage.\n'
              '• Zero Cloud Transmission: Parsed amounts and merchants are written directly into your local encrypted SQLite database.',
          cardBg: cardBg,
          borderCol: borderCol,
          headingCol: headingCol,
          secondaryText: secondaryText,
        ),

        _buildLegalSection(
          title: '3. Data Security & AES-256 Encryption',
          body: '• Database Encryption: Your financial records are secured with AES-256 encryption via SQLCipher.\n'
              '• Anti-Screen Capture: Sensitive windows are protected with FLAG_SECURE against unauthorized screenshots and OS task switcher previews.\n'
              '• Cloud Backup Exclusion: In accordance with Android 12+ data extraction policies, VITT explicitly blocks automatic Google Cloud backups of your ledger to prevent cloud exposure.',
          cardBg: cardBg,
          borderCol: borderCol,
          headingCol: headingCol,
          secondaryText: secondaryText,
        ),

        _buildLegalSection(
          title: '4. On-Device AI Companion (SmallM & LiteRT)',
          body: 'The AI financial advisor runs on-device using local model weights and deterministic Program-of-Thought (PoT) financial formulas. Your transaction queries and prompt histories are never sent to external cloud LLMs.',
          cardBg: cardBg,
          borderCol: borderCol,
          headingCol: headingCol,
          secondaryText: secondaryText,
        ),

        _buildLegalSection(
          title: '5. Your Rights & Permanent Data Deletion',
          body: 'You maintain complete sovereignty over your data at all times:\n'
              '• In-App Ledger Erasure: Wipe all financial data instantly via Profile → Data Management → Delete All Financial Data.\n'
              '• In-App Account Deletion: Permanently delete your account via Profile → Data Management → Delete My Account.\n'
              '• Email Request: Email vitt.companion@gmail.com with subject "Account Deletion Request" to delete account data within 48 hours.\n'
              '• Permission Revocation: Revoke biometric or notification listener access anytime via Android System Settings.',
          cardBg: cardBg,
          borderCol: borderCol,
          headingCol: headingCol,
          secondaryText: secondaryText,
        ),

        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildTermsOfServiceContent(
    Color cardBg,
    Color borderCol,
    Color headingCol,
    Color secondaryText,
    Color accentCol,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLegalSection(
          title: '1. Nature of Service',
          body: 'VITT is a personal financial companion application designed for private budgeting, expense tracking, debt tracking (Khata), and financial calculation.',
          cardBg: cardBg,
          borderCol: borderCol,
          headingCol: headingCol,
          secondaryText: secondaryText,
        ),

        _buildLegalSection(
          title: '2. SEBI Investment & Financial Disclaimer',
          body: 'IMPORTANT: VITT, its on-device AI tools, and financial calculators (SIP, EMI, FIRE, Tax Slabs) provide mathematical computations and analytical insights for educational purposes only.\n\n'
              '• VITT is NOT a SEBI-registered investment advisor or portfolio management service.\n'
              '• Nothing provided in this app constitutes financial, legal, or investment advice.\n'
              '• Always consult a qualified, SEBI-registered financial planner before making real investment decisions.',
          cardBg: cardBg,
          borderCol: borderCol,
          headingCol: headingCol,
          secondaryText: secondaryText,
        ),

        _buildLegalSection(
          title: '3. User Responsibility & Backups',
          body: 'Because VITT operates on a 100% on-device data sovereignty architecture, your financial data exists solely on your physical device. You are encouraged to use the Export JSON feature periodically for personal backups.',
          cardBg: cardBg,
          borderCol: borderCol,
          headingCol: headingCol,
          secondaryText: secondaryText,
        ),

        _buildLegalSection(
          title: '4. Contact & Compliance',
          body: 'For questions regarding privacy, security, or legal compliance:\n'
              '• Developer: Kilani Sai Nikhil\n'
              '• Email: vitt.companion@gmail.com\n'
              '• App Version: 3.0.0 (August 2026 Release)\n'
              '• Jurisdiction: India (Governed under the Information Technology Act & DPDP Act)',
          cardBg: cardBg,
          borderCol: borderCol,
          headingCol: headingCol,
          secondaryText: secondaryText,
        ),

        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildLegalSection({
    required String title,
    required String body,
    required Color cardBg,
    required Color borderCol,
    required Color headingCol,
    required Color secondaryText,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: headingCol,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              height: 1.5,
              color: secondaryText,
            ),
          ),
        ],
      ),
    );
  }
}
