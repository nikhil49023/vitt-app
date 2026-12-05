import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'database_helper.dart';

/// UPI Intent Deep Link Service
///
/// Launches UPI apps via intent URL scheme. No license needed —
/// this is just opening a URL like any other app link.
///
/// Flow:
///   1. User creates expense → taps "Pay via UPI"
///   2. App opens UPI intent with pre-filled details
///   3. User pays in their UPI app
///   4. User returns to Vitt → confirmation dialog
///   5. User confirms → expense logged
///
/// Legal: ✅ Fully compliant. No RBI license, PCI-DSS, or PSP needed.
class UpiIntentService {
  static final UpiIntentService _instance = UpiIntentService._internal();
  factory UpiIntentService() => _instance;
  UpiIntentService._internal();

  final DatabaseHelper _databaseHelper = DatabaseHelper();

  // ─────────────────────────────────────────────────────────────
  //  UPI Intent Launch
  // ─────────────────────────────────────────────────────────────

  /// Build UPI intent URI for a transaction
  Uri buildUpiUri({
    required String upiId,
    required String recipientName,
    required double amount,
    String? note,
    String currency = 'INR',
  }) {
    final params = <String, String>{
      'pa': upiId,                           // Payee address (UPI ID)
      'pn': Uri.encodeComponent(recipientName), // Payee name
      'am': amount.toStringAsFixed(2),       // Amount
      'cu': currency,                        // Currency
    };

    if (note != null && note.isNotEmpty) {
      params['tn'] = Uri.encodeComponent(note); // Transaction note
    }

    return Uri(scheme: 'upi', host: 'pay', queryParameters: params);
  }

  /// Check if any UPI app is available on the device
  Future<bool> isUpiAvailable() async {
    final testUri = Uri(scheme: 'upi', host: 'pay');
    return canLaunchUrl(testUri);
  }

  /// Launch UPI app with payment details
  /// Returns true if UPI app was launched, false if no UPI app found
  Future<bool> launchUpiPayment({
    required String upiId,
    required String recipientName,
    required double amount,
    String? note,
  }) async {
    final uri = buildUpiUri(
      upiId: upiId,
      recipientName: recipientName,
      amount: amount,
      note: note,
    );

    debugPrint('[UpiIntent] Launching: $uri');

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return true;
      } else {
        debugPrint('[UpiIntent] No UPI app found on device');
        return false;
      }
    } catch (e) {
      debugPrint('[UpiIntent] Failed to launch UPI: $e');
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────
  //  Quick Pay — for existing contacts/merchants
  // ─────────────────────────────────────────────────────────────

  /// Quick pay to a known merchant (from transaction history)
  Future<bool> quickPayToMerchant({
    required String upiId,
    required String merchantName,
    required double amount,
    String? category,
  }) async {
    final note = category != null ? 'Vitt: $category' : null;

    final launched = await launchUpiPayment(
      upiId: upiId,
      recipientName: merchantName,
      amount: amount,
      note: note,
    );

    if (launched) {
      // Store pending payment for post-confirmation logging
      await _savePendingPayment(
        upiId: upiId,
        merchantName: merchantName,
        amount: amount,
        category: category,
      );
    }

    return launched;
  }

  // ─────────────────────────────────────────────────────────────
  //  Pending Payments (Post-Confirmation Flow)
  // ─────────────────────────────────────────────────────────────

  /// Save a pending payment that user initiated via UPI
  /// This is used for the "Did you complete payment?" flow
  Future<void> _savePendingPayment({
    required String upiId,
    required String merchantName,
    required double amount,
    String? category,
  }) async {
    try {
      final db = await _databaseHelper.database;
      await db.insert('pending_upi_payments', {
        'upi_id': upiId,
        'merchant_name': merchantName,
        'amount': amount,
        'category': category ?? 'Other',
        'initiated_at': DateTime.now().toIso8601String(),
        'confirmed': 0,
      });
      debugPrint('[UpiIntent] Saved pending payment: $merchantName ₹$amount');
    } catch (e) {
      debugPrint('[UpiIntent] Failed to save pending payment: $e');
    }
  }

  /// Get all unconfirmed pending payments
  Future<List<Map<String, dynamic>>> getPendingPayments() async {
    try {
      final db = await _databaseHelper.database;
      return await db.query(
        'pending_upi_payments',
        where: 'confirmed = ?',
        whereArgs: [0],
        orderBy: 'initiated_at DESC',
      );
    } catch (e) {
      debugPrint('[UpiIntent] Failed to get pending payments: $e');
      return [];
    }
  }

  /// Confirm a pending payment (user says "Yes, I paid")
  Future<void> confirmPayment(int pendingId) async {
    try {
      final db = await _databaseHelper.database;
      await db.update(
        'pending_upi_payments',
        {'confirmed': 1, 'confirmed_at': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [pendingId],
      );
      debugPrint('[UpiIntent] Confirmed payment: $pendingId');
    } catch (e) {
      debugPrint('[UpiIntent] Failed to confirm payment: $e');
    }
  }

  /// Dismiss a pending payment (user says "No, didn't pay")
  Future<void> dismissPayment(int pendingId) async {
    try {
      final db = await _databaseHelper.database;
      await db.delete(
        'pending_upi_payments',
        where: 'id = ?',
        whereArgs: [pendingId],
      );
      debugPrint('[UpiIntent] Dismissed payment: $pendingId');
    } catch (e) {
      debugPrint('[UpiIntent] Failed to dismiss payment: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────
  //  UPI ID Validation
  // ─────────────────────────────────────────────────────────────

  /// Validate UPI ID format (basic check)
  bool isValidUpiId(String upiId) {
    // Basic UPI ID format: username@provider
    final regex = RegExp(r'^[a-zA-Z0-9._-]+@[a-zA-Z0-9._-]+$');
    return regex.hasMatch(upiId);
  }

  /// Extract UPI ID from text (e.g., from OCR result)
  String? extractUpiId(String text) {
    // Match patterns like: user@paytm, user@googlepay, user@oksbi
    final regex = RegExp(
      r'([a-zA-Z0-9._-]+@[a-zA-Z0-9._-]+)',
      caseSensitive: false,
    );
    final match = regex.firstMatch(text);
    return match?.group(1);
  }

  /// Get common UPI providers for auto-suggest
  List<UpiProvider> get commonProviders => const [
    UpiProvider(name: 'Google Pay', domain: 'okaxis', icon: '💰'),
    UpiProvider(name: 'PhonePe', domain: 'ybl', icon: '💜'),
    UpiProvider(name: 'Paytm', domain: 'paytm', icon: '💙'),
    UpiProvider(name: 'BHIM', domain: 'upi', icon: '🇮🇳'),
    UpiProvider(name: 'Amazon Pay', domain: 'apl', icon: '📦'),
    UpiProvider(name: 'WhatsApp Pay', domain: 'wa', icon: '💚'),
    UpiProvider(name: 'CRED', domain: 'cred', icon: '🖤'),
    UpiProvider(name: 'SBI', domain: 'oksbi', icon: '🏦'),
    UpiProvider(name: 'ICICI', domain: 'icici', icon: '🏦'),
    UpiProvider(name: 'HDFC', domain: 'hdfcbank', icon: '🏦'),
  ];

  // ─────────────────────────────────────────────────────────────
  //  Cleanup
  // ─────────────────────────────────────────────────────────────

  /// Clean up old pending payments (older than 24 hours)
  Future<void> cleanupOldPending() async {
    try {
      final db = await _databaseHelper.database;
      final cutoff = DateTime.now().subtract(const Duration(hours: 24));
      await db.delete(
        'pending_upi_payments',
        where: 'confirmed = ? AND initiated_at < ?',
        whereArgs: [0, cutoff.toIso8601String()],
      );
    } catch (e) {
      debugPrint('[UpiIntent] Cleanup failed: $e');
    }
  }
}

class UpiProvider {
  final String name;
  final String domain;
  final String icon;

  const UpiProvider({
    required this.name,
    required this.domain,
    required this.icon,
  });
}

final upiIntentService = UpiIntentService();
