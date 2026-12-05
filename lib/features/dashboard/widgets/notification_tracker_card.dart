import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:vitt_app/core/widgets/vitt_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/sovereign_theme.dart';
import '../../../core/services/notification_transaction_service.dart';

/// Notification Tracker Status Card
/// Provides users with transparency into on-device bank transaction tracking,
/// status monitoring, and quick configuration.
class NotificationTrackerCard extends StatefulWidget {
  final VoidCallback? onTransactionAdded;

  const NotificationTrackerCard({
    super.key,
    this.onTransactionAdded,
  });

  @override
  State<NotificationTrackerCard> createState() =>
      _NotificationTrackerCardState();
}

class _NotificationTrackerCardState extends State<NotificationTrackerCard>
    with WidgetsBindingObserver {
  bool _isListening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkStatus();
    }
  }

  Future<void> _checkStatus() async {
    try {
      final notifService = NotificationTransactionService();
      final isServiceActive = await notifService.isListenerEnabled();
      if (isServiceActive) {
        await notifService.startListening();
        final synced = await notifService.syncBufferedNotifications();
        if (synced > 0 && widget.onTransactionAdded != null) {
          widget.onTransactionAdded!();
        }
      }
      if (mounted) {
        setState(() {
          _isListening = isServiceActive;
        });
      }
    } catch (e) {
      debugPrint('[NotificationTrackerCard] Status check error: $e');
    }
  }

  void _showNotificationSettingsModal() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final accentCol = isDark
        ? SovereignTheme.lotusPink
        : SovereignTheme.deepForest;

    showModalBottomSheet(
      context: context,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accentCol.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    color: accentCol,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Automatic Bank Sync',
                        style: SovereignTheme.displaySerif(
                          fontSize: 18,
                          context: ctx,
                        ),
                      ),
                      Text(
                        'Zero SMS access · 100% On-Device',
                        style: SovereignTheme.bodySans(
                          fontSize: 12,
                          color: SovereignTheme.getTextSecondary(ctx),
                          context: ctx,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'VITT securely listens for incoming UPI debit and credit alerts from your banking apps (Google Pay, PhonePe, Paytm, CRED, SBI, HDFC, ICICI, etc.) and auto-logs them directly into your encrypted local ledger.',
              style: SovereignTheme.bodySans(
                fontSize: 13,
                height: 1.5,
                context: ctx,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? SovereignTheme.darkSurfaceRaised
                    : SovereignTheme.parchment,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: SovereignTheme.getBorder(ctx),
                  width: 0.8,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.shield_outlined,
                    color: isDark
                        ? SovereignTheme.darkEmerald
                        : SovereignTheme.sageGreen,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Android exposes notifications to the listener. VITT filters by supported payment app before reading the text; WhatsApp, SMS and Telegram are excluded.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        height: 1.4,
                        color: SovereignTheme.getTextSecondary(ctx),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: SovereignTheme.getBorder(ctx)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      'Dismiss',
                      style: SovereignTheme.bodySans(
                        fontWeight: FontWeight.bold,
                        color: SovereignTheme.getTextPrimary(ctx),
                        context: ctx,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentCol,
                      foregroundColor: isDark
                          ? SovereignTheme.darkObsidian
                          : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      elevation: 0,
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await NotificationTransactionService().requestAccess(
                        context,
                      );
                      _checkStatus();
                    },
                    child: Text(
                      _isListening ? 'Active' : 'Open Settings',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderCol, width: 0.9),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.25)
                : const Color(0xFF1A3A2A).withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          // Elegant earthy badge icon
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark
                  ? SovereignTheme.darkForestMist
                  : SovereignTheme.forestMist,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? SovereignTheme.sageGreen.withValues(alpha: 0.3)
                    : SovereignTheme.sageGreen.withValues(alpha: 0.2),
              ),
            ),
            child: Icon(
              Icons.sensors_rounded,
              color: isDark
                  ? SovereignTheme.darkEmerald
                  : SovereignTheme.deepForest,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),

          // Title & Status Text
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Live UPI & Bank Sync',
                      style: GoogleFonts.lora(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: SovereignTheme.getTextPrimary(context),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Live Pulse Dot
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _isListening
                            ? (isDark
                                  ? SovereignTheme.darkEmerald
                                  : const Color(0xFF2E7D32))
                            : SovereignTheme.ochreAmber,
                        shape: BoxShape.circle,
                        boxShadow: _isListening
                            ? [
                                BoxShadow(
                                  color:
                                      (isDark
                                              ? SovereignTheme.darkEmerald
                                              : const Color(0xFF2E7D32))
                                          .withValues(alpha: 0.5),
                                  blurRadius: 6,
                                  spreadRadius: 1.5,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  _isListening
                      ? 'Active · Auto-capturing banking alerts'
                      : 'Tap details to activate on-device listener',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    color: SovereignTheme.getTextSecondary(context),
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),

          // Action Button
          InkWell(
            onTap: _showNotificationSettingsModal,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isDark
                    ? SovereignTheme.darkSurfaceRaised
                    : SovereignTheme.parchment,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderCol, width: 0.8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Details',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? SovereignTheme.lotusPinkLight
                          : SovereignTheme.deepForest,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 10,
                    color: isDark
                        ? SovereignTheme.lotusPinkLight
                        : SovereignTheme.deepForest,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ).vittAnimate(context).fadeIn(duration: 350.ms);
  }
}
