import 'package:url_launcher/url_launcher.dart';

/// Reusable WhatsApp and SMS payment reminder helper
class ReminderUtils {
  /// Send a WhatsApp payment reminder intent
  static Future<bool> sendWhatsAppReminder({
    required String phone,
    required String personName,
    required double amount,
    required bool isOwedToUser,
    String note = '',
  }) async {
    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    final fullPhone = cleanPhone.length == 10 ? '91$cleanPhone' : cleanPhone;

    final message = isOwedToUser
        ? 'Hi $personName, gentle reminder regarding ₹${amount.toStringAsFixed(0)} pending for "${note.isNotEmpty ? note : "VITT balance"}". Please settle when convenient.'
        : 'Hi $personName, I am ready to settle ₹${amount.toStringAsFixed(0)} for "${note.isNotEmpty ? note : "VITT balance"}". Please share your UPI ID.';

    final encodedMessage = Uri.encodeComponent(message);
    final urlString = 'https://wa.me/$fullPhone?text=$encodedMessage';
    final uri = Uri.parse(urlString);

    if (await canLaunchUrl(uri)) {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }
}
