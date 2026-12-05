import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Service to launch the System Contact Picker (Intent)
///
/// Compliant with Google Play Financial Services Policy & India DPDP Act 2023.
/// Requires ZERO runtime permissions as the system UI handles selection.
class ContactPickerService {
  static const MethodChannel _channel = MethodChannel('com.vitt/contact_picker');

  /// Launch system contact picker and return selected contact (name & phone)
  static Future<Map<String, String>?> pickContact() async {
    try {
      final result = await _channel.invokeMethod('pickContact');
      if (result != null && result is Map) {
        final name = (result['name'] as String?)?.trim() ?? '';
        final phone = (result['phone'] as String?)?.trim() ?? '';
        if (name.isNotEmpty || phone.isNotEmpty) {
          return {
            'name': name,
            'phone': phone,
          };
        }
      }
    } on PlatformException catch (e) {
      debugPrint('[ContactPickerService] Error picking contact: ${e.message}');
    } catch (e) {
      debugPrint('[ContactPickerService] Unexpected error: $e');
    }
    return null;
  }
}
