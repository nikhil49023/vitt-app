import '../../core/widgets/vitt_design.dart';
import '../../core/services/local_data_privacy_service.dart';
import '../../core/widgets/interaction_preferences_tile.dart';
import 'privacy_permissions_screen.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/app_lock_service.dart';
import '../../core/services/database_helper.dart';
import '../../core/theme/sovereign_theme.dart';
import '../../core/widgets/import_dialog.dart';
import '../../core/widgets/sovereign_app_logo.dart';
import '../../main.dart'
    show themeModeNotifier, authService, MainNavigationShell;
import '../../core/services/pdf_statement_service.dart';
import 'privacy_policy_screen.dart';

/// Sovereign Profile & Settings Screen
/// Clean, high-performance, private personal settings hub with Quick Split UPI configuration.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _userName = 'Vitt Member';
  String _userEmail = '';
  int _transactionCount = 0;
  bool _privacyMode = true;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    try {
      final user = authService.currentUser;
      final prefs = await SharedPreferences.getInstance();
      final db = DatabaseHelper();
      final txList = await db.getTransactions(limit: 500);

      if (mounted) {
        setState(() {
          if (user != null) {
            _userName = user.displayName?.isNotEmpty == true
                ? user.displayName!
                : 'Vitt Member';
            _userEmail = user.email ?? user.phoneNumber ?? 'Private Account';
          } else {
            _userName = prefs.getString('user_display_name') ?? 'Vitt Member';
            _userEmail = 'Private Local Account';
          }
          _privacyMode = prefs.getBool('privacy_mode_enabled') ?? true;
          _transactionCount = txList.length;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[ProfileScreen] Error loading profile: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _editDisplayName() async {
    final ctrl = TextEditingController(text: _userName);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentCol = isDark
        ? SovereignTheme.lotusPink
        : SovereignTheme.deepForest;

    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SovereignTheme.getCardBg(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Edit Display Name',
          style: SovereignTheme.displaySerif(fontSize: 18, context: ctx),
        ),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: 'Your Name',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accentCol,
              foregroundColor: isDark
                  ? SovereignTheme.darkObsidian
                  : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              final val = ctrl.text.trim();
              if (val.isNotEmpty) {
                Navigator.pop(ctx, val);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (updated != null && updated.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_display_name', updated);
      setState(() => _userName = updated);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Display name updated'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _togglePrivacyMode(bool val) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('privacy_mode_enabled', val);
    setState(() => _privacyMode = val);
  }

  Future<void> _exportData() async {
    try {
      final saved = await LocalDataPrivacyService().export();
      if (mounted && saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Export saved to your chosen location.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Export could not be saved. Please try again.'),
          ),
        );
      }
    }
  }

  Future<void> _wipeLocalData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SovereignTheme.getCardBg(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            const SizedBox(width: 8),
            Text(
              'Delete All Data?',
              style: SovereignTheme.displaySerif(
                fontSize: 18,
                color: Colors.redAccent,
                context: ctx,
              ),
            ),
          ],
        ),
        content: Text(
          'This will permanently delete all locally stored transactions, budgets, goals, scheduled payments, chat history, Khata entries, UPI contacts, and all other financial records from your device. This action cannot be undone.',
          style: SovereignTheme.bodySans(fontSize: 13, context: ctx),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await LocalDataPrivacyService().deleteFinancialData();
        await _loadProfileData();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Local financial records deleted. Capture is paused.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        if (mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const MainNavigationShell()),
            (_) => false,
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Deletion could not finish. Capture is paused; retry deletion.',
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _deleteAccount() async {
    final user = authService.currentUser;
    final isGuest = user == null || user.isAnonymous;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SovereignTheme.getCardBg(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.delete_forever, color: Colors.redAccent),
            const SizedBox(width: 8),
            Text(
              'Delete My Account?',
              style: SovereignTheme.displaySerif(
                fontSize: 18,
                color: Colors.redAccent,
                context: ctx,
              ),
            ),
          ],
        ),
        content: Text(
          isGuest
              ? 'This will permanently delete all local financial data from your device including transactions, budgets, goals, and settings. You are using a guest account so no cloud data will be removed.'
              : 'This will permanently delete your VITT account, all local financial data (transactions, budgets, goals, chats, settings), and your local profile. This action is irreversible and cannot be undone.',
          style: SovereignTheme.bodySans(fontSize: 13, context: ctx),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Account & All Data'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        // 1. Wipe all local database tables
        await LocalDataPrivacyService().deleteFinancialData();

        // 2. Clear SharedPreferences
        final prefs = await SharedPreferences.getInstance();
        await prefs.clear();

        // 3. End the local session
        if (!isGuest) {
          await authService.deleteAccount();
        } else {
          await authService.signOut();
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Account and all data permanently deleted.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
          // Navigate to login/onboarding after deletion
          Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error deleting account: $e')),
          );
        }
      }
    }
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SovereignTheme.getCardBg(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Sign Out',
          style: SovereignTheme.displaySerif(fontSize: 18, context: ctx),
        ),
        content: Text(
          'Are you sure you want to sign out of your account?',
          style: SovereignTheme.bodySans(fontSize: 13, context: ctx),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              authService.signOut();
            },
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = SovereignTheme.getPageBg(context);
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final accentCol = isDark
        ? SovereignTheme.lotusPink
        : SovereignTheme.deepForest;
    final headingCol = SovereignTheme.getHeadingColor(context);
    final secondaryText = SovereignTheme.getTextSecondary(context);

    if (_isLoading) {
      return Scaffold(
        backgroundColor: pageBg,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Your space',
          style: SovereignTheme.displaySerif(fontSize: 20, context: context),
        ),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Sign Out',
            onPressed: _showLogoutDialog,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const VittPageIntro(
              eyebrow: 'Consider it personal',
              title: 'Just the way you like it.',
              description: 'Your profile, preferences, and peace of mind.',
            ),
            // 1. User Identity Profile Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark ? SovereignTheme.lotusPinkBorder : borderCol,
                  width: isDark ? 1.2 : 0.8,
                ),
                boxShadow: isDark
                    ? [
                        BoxShadow(
                          color: SovereignTheme.lotusPink.withValues(
                            alpha: 0.1,
                          ),
                          blurRadius: 20,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  // Avatar with Lotus Pink Accent Glow
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accentCol.withValues(alpha: isDark ? 0.25 : 0.15),
                      border: Border.all(color: accentCol, width: 1.8),
                    ),
                    child: Center(
                      child: Text(
                        _userName.isNotEmpty ? _userName[0].toUpperCase() : 'V',
                        style: GoogleFonts.lora(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: accentCol,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),

                  // Name & Info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _userName,
                                style: GoogleFonts.lora(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: headingCol,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: _editDisplayName,
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: Icon(
                                  Icons.edit_outlined,
                                  size: 15,
                                  color: secondaryText,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _userEmail,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            color: secondaryText,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? SovereignTheme.lotusPinkSoft
                                : accentCol.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: isDark
                                ? Border.all(
                                    color: SovereignTheme.lotusPinkBorder,
                                    width: 0.8,
                                  )
                                : null,
                          ),
                          child: Text(
                            '🔒 Financial records stay local',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? SovereignTheme.lotusPinkLight
                                  : accentCol,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            const InteractionPreferencesTile(),
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacy & Permissions'),
                subtitle: const Text(
                  'Capture sources, access, export and deletion',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PrivacyPermissionsScreen(
                      onExport: _exportData,
                      onDelete: _wipeLocalData,
                    ),
                  ),
                ),
              ),
            ),
            // 2. Security & Privacy Section
            _buildSectionHeader('Security & Privacy', context),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderCol, width: 0.8),
              ),
              child: Column(
                children: [
                  ListenableBuilder(
                    listenable: appLockService,
                    builder: (context, _) {
                      return Material(
                        type: MaterialType.transparency,
                        child: SwitchListTile.adaptive(
                          secondary: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? SovereignTheme.lotusPinkSoft
                                  : accentCol.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.fingerprint_rounded,
                              color: isDark
                                  ? SovereignTheme.lotusPinkLight
                                  : accentCol,
                              size: 22,
                            ),
                          ),
                          title: Text(
                            'Biometric App Lock',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: headingCol,
                            ),
                          ),
                          subtitle: Text(
                            'Unlock with Fingerprint, Face ID, or Device PIN',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: secondaryText,
                            ),
                          ),
                          value: appLockService.isBiometricEnabled,
                          activeTrackColor: accentCol,
                          onChanged: (val) async {
                            await appLockService.setBiometricEnabled(val);
                          },
                        ),
                      );
                    },
                  ),
                  Divider(height: 1, color: borderCol),
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile.adaptive(
                      secondary: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? SovereignTheme.lotusPinkSoft
                              : accentCol.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.visibility_off_outlined,
                          color: isDark
                              ? SovereignTheme.lotusPinkLight
                              : accentCol,
                          size: 22,
                        ),
                      ),
                      title: Text(
                        'Dashboard Privacy Masking',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: headingCol,
                        ),
                      ),
                      subtitle: Text(
                        'Auto-hide balances when opening the app (₹ •••••)',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: secondaryText,
                        ),
                      ),
                      value: _privacyMode,
                      activeTrackColor: accentCol,
                      onChanged: _togglePrivacyMode,
                    ),
                  ),
                  Divider(height: 1, color: borderCol),
                  Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? SovereignTheme.lotusPinkSoft
                              : accentCol.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.shield_outlined,
                          color: isDark
                              ? SovereignTheme.lotusPinkLight
                              : accentCol,
                          size: 22,
                        ),
                      ),
                      title: Text(
                        'Privacy Policy & Legal Terms',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: headingCol,
                        ),
                      ),
                      subtitle: Text(
                        'Data use, retention and your choices',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: secondaryText,
                        ),
                      ),
                      trailing: Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 14,
                        color: secondaryText,
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const PrivacyPolicyScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // 4. Appearance & Theme
            _buildSectionHeader('Appearance & Theme', context),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderCol, width: 0.8),
              ),
              child: ValueListenableBuilder<ThemeMode>(
                valueListenable: themeModeNotifier,
                builder: (context, currentTheme, _) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Theme Mode',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: headingCol,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _buildThemeOption(
                            context: context,
                            label: 'System',
                            icon: Icons.brightness_auto_outlined,
                            isSelected: currentTheme == ThemeMode.system,
                            onTap: () =>
                                themeModeNotifier.value = ThemeMode.system,
                          ),
                          const SizedBox(width: 8),
                          _buildThemeOption(
                            context: context,
                            label: 'Dark (Lotus Pink)',
                            icon: Icons.dark_mode_outlined,
                            isSelected: currentTheme == ThemeMode.dark,
                            onTap: () =>
                                themeModeNotifier.value = ThemeMode.dark,
                          ),
                          const SizedBox(width: 8),
                          _buildThemeOption(
                            context: context,
                            label: 'Light',
                            icon: Icons.light_mode_outlined,
                            isSelected: currentTheme == ThemeMode.light,
                            onTap: () =>
                                themeModeNotifier.value = ThemeMode.light,
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),

            const SizedBox(height: 20),

            // 5. Data Management
            _buildSectionHeader('Data Management', context),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderCol, width: 0.8),
              ),
              child: Column(
                children: [
                  Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? SovereignTheme.lotusPinkSoft
                              : accentCol.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.storage_rounded,
                          color: isDark
                              ? SovereignTheme.lotusPinkLight
                              : accentCol,
                          size: 22,
                        ),
                      ),
                      title: Text(
                        'Smart Encrypted Ledger',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: headingCol,
                        ),
                      ),
                      subtitle: Text(
                        '$_transactionCount entries recorded locally',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: secondaryText,
                        ),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF00E676,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Encrypted',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF00E676),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Divider(height: 1, color: borderCol),
                  Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? SovereignTheme.lotusPinkSoft
                              : accentCol.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.picture_as_pdf_outlined,
                          color: isDark
                              ? SovereignTheme.lotusPinkLight
                              : accentCol,
                          size: 22,
                        ),
                      ),
                      title: Text(
                        'Monthly PDF Statement',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: headingCol,
                        ),
                      ),
                      subtitle: Text(
                        'Generate a formatted A4 monthly statement',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: secondaryText,
                        ),
                      ),
                      trailing: Icon(
                        Icons.download_rounded,
                        size: 18,
                        color: accentCol,
                      ),
                      onTap: () async {
                        final user = authService.currentUser;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Generating monthly PDF statement...',
                            ),
                            duration: Duration(seconds: 1),
                          ),
                        );
                        final path = await PdfStatementService()
                            .generateMonthlyStatement(
                              context: context,
                              userId: user?.uid ?? 'local_user',
                            );
                        if (context.mounted && path != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Statement saved: ${path.split('/').last}',
                              ),
                              backgroundColor: const Color(0xFF00E676),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                  Divider(height: 1, color: borderCol),
                  Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? SovereignTheme.lotusPinkSoft
                              : accentCol.withValues(alpha: 0.12),

                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.file_download_outlined,
                          color: isDark
                              ? SovereignTheme.lotusPinkLight
                              : accentCol,
                          size: 22,
                        ),
                      ),
                      title: Text(
                        'Export Data (JSON)',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: headingCol,
                        ),
                      ),
                      subtitle: Text(
                        'Save records using the system file picker',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: secondaryText,
                        ),
                      ),
                      onTap: _exportData,
                    ),
                  ),
                  Divider(height: 1, color: borderCol),
                  Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? SovereignTheme.lotusPinkSoft
                              : accentCol.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.file_upload_outlined,
                          color: isDark
                              ? SovereignTheme.lotusPinkLight
                              : accentCol,
                          size: 22,
                        ),
                      ),
                      title: Text(
                        'Import Bank Statements / Receipts',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: headingCol,
                        ),
                      ),
                      subtitle: Text(
                        'Auto-parse PDF statements or images into your ledger',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: secondaryText,
                        ),
                      ),
                      onTap: () {
                        final user = authService.currentUser;
                        showDialog(
                          context: context,
                          builder: (ctx) => ImportTransactionsDialog(
                            userId: user?.uid ?? 'local_user',
                          ),
                        ).then((_) => _loadProfileData());
                      },
                    ),
                  ),
                  Divider(height: 1, color: borderCol),
                  Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.delete_forever_outlined,
                          color: Colors.redAccent,
                          size: 22,
                        ),
                      ),
                      title: Text(
                        'Delete All Financial Data',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.redAccent,
                        ),
                      ),
                      subtitle: Text(
                        'Permanently erase all local ledger entries',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: secondaryText,
                        ),
                      ),
                      onTap: _wipeLocalData,
                    ),
                  ),
                  Divider(height: 1, color: borderCol),
                  Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.person_remove_outlined,
                          color: Colors.redAccent,
                          size: 22,
                        ),
                      ),
                      title: Text(
                        'Delete My Account',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.redAccent,
                        ),
                      ),
                      subtitle: Text(
                        'Erase all data and delete your account permanently',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: secondaryText,
                        ),
                      ),
                      onTap: _deleteAccount,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // 6. About & App Branding Footer
            Center(
              child: Column(
                children: [
                  const SovereignAppLogo(size: 40),
                  const SizedBox(height: 8),
                  Text(
                    'VITT',
                    style: GoogleFonts.lora(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2.0,
                      color: headingCol,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Version 3.0.1 · On-device finance companion',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: secondaryText,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, BuildContext context) {
    return Text(
      title,
      style: SovereignTheme.displaySerif(
        fontSize: 14,
        color: SovereignTheme.getTextSecondary(context),
        context: context,
      ),
    );
  }

  Widget _buildThemeOption({
    required BuildContext context,
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentCol = isDark
        ? SovereignTheme.lotusPink
        : SovereignTheme.deepForest;
    final borderCol = SovereignTheme.getBorder(context);

    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? accentCol.withValues(alpha: 0.15)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? accentCol : borderCol,
              width: isSelected ? 1.5 : 0.8,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: isSelected
                    ? accentCol
                    : SovereignTheme.getTextSecondary(context),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected
                      ? accentCol
                      : SovereignTheme.getHeadingColor(context),
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
