import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../legal/legal_content.dart';

class ConsentService {
  Future<void> record(String purpose, bool accepted) async {
    final prefs = await SharedPreferences.getInstance();
    final entry = jsonEncode({
      'purpose': purpose,
      'accepted': accepted,
      'version': LegalContent.version,
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    final history = prefs.getStringList('consent_history') ?? [];
    await prefs.setStringList('consent_history', [...history, entry]);
    await prefs.setBool('consent_$purpose', accepted);
    await prefs.setString('consent_${purpose}_version', LegalContent.version);
  }

  Future<bool> isCurrent(String purpose) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('consent_$purpose') == true &&
        prefs.getString('consent_${purpose}_version') == LegalContent.version;
  }
}
