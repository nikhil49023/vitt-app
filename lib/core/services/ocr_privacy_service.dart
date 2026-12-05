import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../legal/legal_content.dart';
import 'consent_service.dart';

class OcrPrivacyService {
  static const _channel = MethodChannel('vitt/privacy');
  static Future<bool> request(BuildContext context) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Optional receipt recognition'),
        content: const SingleChildScrollView(
          child: Text(LegalContent.ocrDisclosure),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enable OCR & diagnostics'),
          ),
        ],
      ),
    );
    if (accepted != true) return false;
    await ConsentService().record('ocr_diagnostics', true);
    await _channel.invokeMethod<void>('setOcrConsent', {'allowed': true});
    return true;
  }

  static Future<void> initializeIfConsented() async {
    if (!await ConsentService().isCurrent('ocr_diagnostics')) {
      throw StateError(
        'Receipt recognition is off. Enable optional OCR in Privacy & Permissions, or import a text-based PDF.',
      );
    }
    await _channel.invokeMethod<void>('initializeOcr');
  }

  static Future<void> disable() async {
    await ConsentService().record('ocr_diagnostics', false);
    await _channel.invokeMethod<void>('setOcrConsent', {'allowed': false});
  }
}
