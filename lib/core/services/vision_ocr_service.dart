import 'ocr_privacy_service.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'local_ai_service.dart';
import 'native_pdf_parser.dart';
import 'transaction_categorizer.dart';

/// Unified Vision OCR service — 100% on-device, zero cloud processing
/// Extraction pipeline:
///   1. On-device ML Kit OCR (Latin + Devanagari scripts)
///   2. On-device LLM structuring (Gemini Nano via AI Core)
///   3. Regex/pattern fallback (no LLM needed)
///
/// Privacy: All processing happens locally. No image or text leaves the device.
class VisionOcrService {
  static final VisionOcrService _instance = VisionOcrService._internal();
  factory VisionOcrService() => _instance;
  VisionOcrService._internal();

  final ImagePicker _picker = ImagePicker();

  late final TextRecognizer _latinRecognizer = TextRecognizer(
    script: TextRecognitionScript.latin,
  );
  late final TextRecognizer _devaRecognizer = TextRecognizer(
    script: TextRecognitionScript.devanagiri,
  );

  // ─────────────────────────────────────────────────────────
  //  Public API — Single Image
  // ─────────────────────────────────────────────────────────

  /// Extract transactions from any financial image:
  /// receipts, screenshots of UPI apps, bank statement photos,
  /// utility bills, handwritten notes, etc.
  ///
  /// 100% on-device: ML Kit OCR → on-device LLM → regex fallback
  Future<List<Map<String, dynamic>>> extractTransactionsFromImage(
    String imagePath,
  ) async {
    debugPrint('[VisionOCR] ═══════════════════════════════════════');
    debugPrint('[VisionOCR] Processing (on-device): $imagePath');

    // 1 — On-device ML Kit OCR
    final rawText = await extractTextFromImage(imagePath);
    if (rawText.isEmpty) {
      debugPrint('[VisionOCR] ❌ No text extracted from image');
      return [];
    }
    debugPrint('[VisionOCR] ML Kit extracted ${rawText.length} chars');

    // 2 — On-device LLM for structured extraction (Gemini Nano)
    try {
      final llmResult = await localAIService.extractTransactionsWithAICore(
        rawText,
      );
      if (llmResult.isNotEmpty) {
        debugPrint(
          '[VisionOCR] ✅ On-device LLM: ${llmResult.length} transactions',
        );
        return llmResult;
      }
    } catch (e) {
      debugPrint('[VisionOCR] On-device LLM failed: $e');
    }

    // 3 — Regex/pattern fallback (no LLM needed)
    final regexResult = NativePdfParser.parseTextForTransactions(rawText);
    debugPrint(
      '[VisionOCR] ℹ️ Regex fallback: ${regexResult.length} transactions',
    );
    return regexResult;
  }

  /// Extract raw text from an image file using ML Kit (on-device, private).
  /// Tries Latin script first, then Devanagari (Hindi/Marathi bank docs).
  Future<String> extractTextFromImage(String imagePath) async {
    await OcrPrivacyService.initializeIfConsented();
    final inputImage = InputImage.fromFilePath(imagePath);

    try {
      final recognized = await _latinRecognizer.processImage(inputImage);
      String text = recognized.text.trim();

      // If very short output, try Devanagari too and pick the longer result
      if (text.length < 60) {
        try {
          final devaRecognized = await _devaRecognizer.processImage(inputImage);
          final devaText = devaRecognized.text.trim();
          if (devaText.length > text.length) text = devaText;
        } catch (e) {
          debugPrint('[VisionOCR] Devanagari fallback failed: $e');
        }
      }

      return text;
    } catch (e) {
      debugPrint('[VisionOCR] ML Kit error: $e');
      return '';
    }
  }

  // ─────────────────────────────────────────────────────────
  //  Public API — Batch Scanning
  // ─────────────────────────────────────────────────────────

  /// Scan multiple receipts in one go (on-device only)
  Future<List<Map<String, dynamic>>> scanMultipleReceipts() async {
    try {
      final images = await _picker.pickMultiImage(imageQuality: 85);
      if (images.isEmpty) return [];

      debugPrint('[VisionOCR] Batch scan: ${images.length} images selected');
      final allTransactions = <Map<String, dynamic>>[];

      for (final image in images) {
        final transactions = await extractTransactionsFromImage(image.path);
        allTransactions.addAll(transactions);
      }

      // Deduplicate by date + amount + merchant
      return _deduplicateTransactions(allTransactions);
    } catch (e) {
      debugPrint('[VisionOCR] Batch scan failed: $e');
      return [];
    }
  }

  /// Scan from camera (single receipt) — on-device only
  Future<List<Map<String, dynamic>>> scanFromCamera() async {
    try {
      final image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (image == null) return [];

      debugPrint('[VisionOCR] Camera scan (on-device): ${image.path}');
      return await extractTransactionsFromImage(image.path);
    } catch (e) {
      debugPrint('[VisionOCR] Camera scan failed: $e');
      return [];
    }
  }

  /// Scan from gallery (single image) — on-device only
  Future<List<Map<String, dynamic>>> scanFromGallery() async {
    try {
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (image == null) return [];

      debugPrint('[VisionOCR] Gallery scan (on-device): ${image.path}');
      return await extractTransactionsFromImage(image.path);
    } catch (e) {
      debugPrint('[VisionOCR] Gallery scan failed: $e');
      return [];
    }
  }

  // ─────────────────────────────────────────────────────────
  //  Receipt-Specific Parsing (100% on-device)
  // ─────────────────────────────────────────────────────────

  /// Parse a receipt image and return structured receipt data
  /// Returns: merchant, items, total, GST, date, payment method
  ///
  /// Uses on-device ML Kit + regex parsing. No cloud calls.
  Future<ReceiptData?> parseReceipt(String imagePath) async {
    final rawText = await extractTextFromImage(imagePath);
    if (rawText.isEmpty) return null;

    // On-device regex parsing only (no cloud)
    return _parseReceiptWithRegex(rawText);
  }

  ReceiptData _parseReceiptWithRegex(String text) {
    final lines = text.split('\n');

    // Extract merchant (usually first few lines)
    String merchant = 'Unknown Store';
    for (int i = 0; i < lines.length && i < 10; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final lower = line.toLowerCase();
      if (lower.contains('receipt') ||
          lower.contains('invoice') ||
          lower.contains('tax') ||
          lower.contains('bill') ||
          lower.contains('grand total') ||
          lower.contains('subtotal') ||
          lower.contains('welcome') ||
          lower.contains('payment successful')) {
        continue;
      }
      if (RegExp(
            r'^\s*0*\d{1,3}\s*[:=.\-_|~]*\s*$',
            caseSensitive: false,
          ).hasMatch(line) ||
          RegExp(
            r'^\s*\d{1,2}\s*[:=.\-_]{1,3}\s*\d{2}(?:\s*[:=.\-_]{1,3}\s*\d{2})?\s*(?:am|pm|hrs|hours)?\s*$',
            caseSensitive: false,
          ).hasMatch(lower) ||
          RegExp(
            r'^\s*(?:am|pm|hrs|\d{1,3}%|5g|4g|3g|lte|volte|wifi)\s*$',
            caseSensitive: false,
          ).hasMatch(lower)) {
        continue;
      }
      if (line.length > 2 &&
          !line.contains(RegExp(r'\d{2}[/\-]\d{2}[/\-]\d{2,4}')) &&
          !RegExp(r'^\d+$').hasMatch(line)) {
        final clean = TransactionCategorizer.extractCleanMerchant(line);
        if (clean != 'Transaction' &&
            clean.isNotEmpty &&
            TransactionCategorizer.isValidDescription(clean)) {
          merchant = clean;
          break;
        }
      }
    }

    // Extract date
    String? date;
    final dateRegex = RegExp(
      r'(\d{1,2})[/\-](\d{1,2})[/\-](\d{2,4})',
      caseSensitive: false,
    );
    for (final line in lines) {
      final match = dateRegex.firstMatch(line);
      if (match != null) {
        final day = match.group(1)!.padLeft(2, '0');
        final month = match.group(2)!.padLeft(2, '0');
        var year = match.group(3)!;
        if (year.length == 2) year = '20$year';
        date = '$year-$month-$day';
        break;
      }
    }

    // Extract total
    double? total;
    final totalRegex = RegExp(
      r'(?:total|grand\s*total|amount|payable|net\s*amount)[:\s]*[₹]?\s*([\d,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    );
    for (final line in lines.reversed) {
      final match = totalRegex.firstMatch(line);
      if (match != null) {
        total = double.tryParse(
          match.group(1)!.replaceAll(',', ''),
        );
        break;
      }
    }

    // Extract GST/tax
    double? tax;
    final taxRegex = RegExp(
      r'(?:gst|tax|vat|service\s*tax)[:\s]*[₹]?\s*([\d,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    );
    for (final line in lines) {
      final match = taxRegex.firstMatch(line);
      if (match != null) {
        tax = double.tryParse(
          match.group(1)!.replaceAll(',', ''),
        );
        break;
      }
    }

    // Extract payment method
    String? paymentMethod;
    final lowerText = text.toLowerCase();
    if (lowerText.contains('upi') ||
        lowerText.contains('gpay') ||
        lowerText.contains('phonepe') ||
        lowerText.contains('paytm')) {
      paymentMethod = 'UPI';
    } else if (lowerText.contains('cash')) {
      paymentMethod = 'Cash';
    } else if (lowerText.contains('card') ||
        lowerText.contains('visa') ||
        lowerText.contains('mastercard')) {
      paymentMethod = 'Card';
    }

    // Extract items (lines with price patterns)
    final items = <ReceiptItem>[];
    final itemRegex = RegExp(
      r'(.+?)\s+[₹]?\s*([\d,]+(?:\.\d{1,2})?)\s*$',
    );
    for (final line in lines) {
      final match = itemRegex.firstMatch(line.trim());
      if (match != null) {
        final name = match.group(1)!.trim();
        final price = double.tryParse(
          match.group(2)!.replaceAll(',', ''),
        );
        if (price != null && price > 0 && name.length > 1) {
          items.add(ReceiptItem(name: name, quantity: 1, price: price));
        }
      }
    }

    return ReceiptData(
      merchant: merchant,
      date: date,
      items: items,
      total: total,
      tax: tax,
      paymentMethod: paymentMethod,
      category: TransactionCategorizer.categorize('$merchant $text'),
    );
  }

  // ─────────────────────────────────────────────────────────
  //  Deduplication
  // ─────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _deduplicateTransactions(
    List<Map<String, dynamic>> transactions,
  ) {
    final seen = <String>{};
    final result = <Map<String, dynamic>>[];

    for (final tx in transactions) {
      final key = '${tx['date']}_${tx['amount']}_${tx['description']}';
      if (!seen.contains(key)) {
        seen.add(key);
        result.add(tx);
      }
    }

    debugPrint(
      '[VisionOCR] Deduplicated: ${transactions.length} → ${result.length}',
    );
    return result;
  }

  // ─────────────────────────────────────────────────────────
  //  Normalisation
  // ─────────────────────────────────────────────────────────

  List<Map<String, dynamic>> normalizeTransactions(
    List<Map<String, dynamic>> raw,
  ) {
    final result = <Map<String, dynamic>>[];
    final today = DateTime.now();

    for (final tx in raw) {
      try {
        // Parse date
        String dateStr = tx['date']?.toString() ?? '';
        if (dateStr.isEmpty) dateStr = _formatDate(today);

        // Ensure date is well-formed
        if (!dateStr.contains('-') && dateStr.length == 8) {
          dateStr =
              '${dateStr.substring(0, 4)}-${dateStr.substring(4, 6)}-${dateStr.substring(6, 8)}';
        }

        // Parse amount
        double amount = 0.0;
        final rawAmount = tx['amount'];
        if (rawAmount is num) {
          amount = rawAmount.toDouble().abs();
        } else if (rawAmount is String) {
          amount =
              double.tryParse(
                rawAmount.replaceAll(RegExp(r'[^0-9.]'), ''),
              )?.abs() ??
              0.0;
        }
        if (amount <= 0) continue;

        // Normalize type
        final type = (tx['type']?.toString() ?? 'expense').toLowerCase();
        final normalizedType =
            (type.contains('income') || type.contains('credit'))
            ? 'income'
            : 'expense';

        result.add({
          'date': dateStr,
          'description': tx['description']?.toString() ?? 'Unknown',
          'amount': amount,
          'type': normalizedType,
          'category': tx['category']?.toString() ?? 'Other',
          'merchant': tx['description']?.toString() ?? 'Unknown',
          'confidence': 0.92,
        });
      } catch (e) {
        debugPrint('[VisionOCR] Failed to normalize transaction: $e');
      }
    }

    return result;
  }

  String _formatDate(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  void dispose() {
    _latinRecognizer.close();
    _devaRecognizer.close();
  }
}

// ─────────────────────────────────────────────────────────
//  Receipt Data Models
// ─────────────────────────────────────────────────────────

class ReceiptData {
  final String merchant;
  final String? date;
  final List<ReceiptItem> items;
  final double? subtotal;
  final double? tax;
  final double? total;
  final String? paymentMethod;
  final String category;

  const ReceiptData({
    required this.merchant,
    this.date,
    this.items = const [],
    this.subtotal,
    this.tax,
    this.total,
    this.paymentMethod,
    this.category = 'Other',
  });

  factory ReceiptData.fromMap(Map<String, dynamic> map) {
    return ReceiptData(
      merchant: map['merchant']?.toString() ?? 'Unknown Store',
      date: map['date']?.toString(),
      items:
          (map['items'] as List?)
              ?.map((e) => ReceiptItem.fromMap(e))
              .toList() ??
          [],
      subtotal: (map['subtotal'] as num?)?.toDouble(),
      tax: (map['tax'] as num?)?.toDouble(),
      total: (map['total'] as num?)?.toDouble(),
      paymentMethod: map['payment_method']?.toString(),
      category: map['category']?.toString() ?? 'Other',
    );
  }

  /// Get effective total (total > subtotal > sum of items)
  double get effectiveTotal {
    if (total != null && total! > 0) return total!;
    if (subtotal != null && subtotal! > 0) return subtotal!;
    return items.fold(0.0, (sum, item) => sum + item.price * item.quantity);
  }
}

class ReceiptItem {
  final String name;
  final int quantity;
  final double price;

  const ReceiptItem({
    required this.name,
    this.quantity = 1,
    required this.price,
  });

  factory ReceiptItem.fromMap(Map<String, dynamic> map) {
    return ReceiptItem(
      name: map['name']?.toString() ?? 'Item',
      quantity: (map['quantity'] as num?)?.toInt() ?? 1,
      price: (map['price'] as num?)?.toDouble() ?? 0,
    );
  }
}

final visionOcrService = VisionOcrService();
