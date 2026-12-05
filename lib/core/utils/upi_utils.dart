import 'package:url_launcher/url_launcher.dart';

/// Reusable UPI payment deep link helper
class UpiUtils {
  /// Generate a UPI payment deep link URI
  static String generateUpiUri({
    required String upiId,
    required String name,
    required double amount,
    String note = 'Payment via VITT',
  }) {
    final encodedName = Uri.encodeComponent(name);
    final encodedNote = Uri.encodeComponent(note);
    final formattedAmount = amount.toStringAsFixed(2);
    return 'upi://pay?pa=$upiId&pn=$encodedName&am=$formattedAmount&cu=INR&tn=$encodedNote';
  }

  /// Launch a UPI payment intent in external app (PhonePe, GPay, Paytm)
  static Future<bool> launchUpiPayment({
    required String upiId,
    required String name,
    required double amount,
    String note = 'Payment via VITT',
  }) async {
    final uriString = generateUpiUri(
      upiId: upiId,
      name: name,
      amount: amount,
      note: note,
    );
    final uri = Uri.parse(uriString);
    if (await canLaunchUrl(uri)) {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }
}
