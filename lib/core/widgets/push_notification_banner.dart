import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:vitt_app/core/widgets/vitt_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';

/// A beautiful, glassmorphic push notification alert banner
/// Displays incoming detected banking transactions in real-time.
class PushNotificationBanner extends StatelessWidget {
  final String title;
  final String message;
  final String amount;
  final String appName;
  final VoidCallback? onTap;
  final VoidCallback? onDismiss;

  const PushNotificationBanner({
    super.key,
    required this.title,
    required this.message,
    required this.amount,
    required this.appName,
    this.onTap,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF161226).withValues(alpha: 0.8)
                      : Colors.white.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF2C254B).withValues(alpha: 0.5)
                        : AppColors.borderSubtle.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? const Color(0xFF00F2FE).withValues(alpha: 0.08)
                          : AppColors.brandInk.withValues(alpha: 0.05),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onTap,
                    child: Row(
                      children: [
                        // App Icon / Indicator
                        Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: isDark
                                      ? [
                                          const Color(0xFF00F2FE),
                                          const Color(0xFFD08DFF),
                                        ]
                                      : [
                                          AppColors.brandBlue,
                                          AppColors.aiAccent,
                                        ],
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.notifications_active_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            )
                            .vittAnimate(context)
                            .scale(duration: 400.ms, curve: Curves.easeOutBack),
                        const SizedBox(width: 14),

                        // Text Content
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    title,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: isDark
                                          ? AppColors.textDark
                                          : AppColors.brandInk,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          (isDark
                                                  ? const Color(0xFF00F2FE)
                                                  : AppColors.income)
                                              .withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      appName.toUpperCase(),
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? const Color(0xFF00F2FE)
                                            : AppColors.income,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                message,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  color: isDark
                                      ? AppColors.textDarkMuted
                                      : Colors.grey.shade600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Amount
                        Text(
                          amount,
                          style: GoogleFonts.jetBrainsMono(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: isDark
                                ? const Color(0xFF00F2FE)
                                : AppColors.expense,
                          ),
                        ),

                        if (onDismiss != null) ...[
                          const SizedBox(width: 10),
                          GestureDetector(
                            onTap: onDismiss,
                            child: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: isDark
                                  ? AppColors.textDarkMuted
                                  : Colors.grey,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        )
        .vittAnimate(context)
        .fadeIn(duration: 350.ms)
        .slideY(begin: -0.3, end: 0, curve: Curves.easeOutBack);
  }
}
