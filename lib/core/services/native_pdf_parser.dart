import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'local_ai_service.dart';
import 'vision_ocr_service.dart';
import 'transaction_categorizer.dart';

/// Document type detected from PDF
/// Thrown when a PDF is encrypted and the password is missing or wrong.
class PdfPasswordRequiredException implements Exception {
  final bool wrongPassword;
  const PdfPasswordRequiredException({this.wrongPassword = false});
  @override
  String toString() => wrongPassword
      ? 'The password is incorrect.'
      : 'This PDF is password protected.';
}

enum DocumentType {
  bankStatement,
  creditCardStatement,
  receipt,
  ticket,
  invoice,
  utilityBill,
  billOfSupply,
  billOfMaterials,
  unknown,
}

/// Parsed transaction result
class ParsedTransaction {
  final String date;
  final String description;
  final double amount;
  final String type;
  final String category;
  final String? merchant;
  final double? confidence;

  ParsedTransaction({
    required this.date,
    required this.description,
    required this.amount,
    required this.type,
    required this.category,
    this.merchant,
    this.confidence,
  });

  Map<String, dynamic> toMap() => {
    'date': date,
    'description': description,
    'amount': amount,
    'type': type,
    'category': category,
    'merchant': merchant ?? description,
    'confidence': confidence ?? 0.8,
  };
}

/// Layout analysis result from spatial processing
class _LayoutAnalysis {
  final bool hasTableStructure;
  final int estimatedColumns;
  final List<_TextBlock> blocks;
  final String? detectedOrientation;

  _LayoutAnalysis({
    this.hasTableStructure = false,
    this.estimatedColumns = 0,
    this.blocks = const [],
    this.detectedOrientation,
  });
}

/// Represents a block of text with spatial positioning
class _TextBlock {
  final String text;
  final double x;
  final double y;
  final double width;
  final double height;
  final bool isHeader;
  final bool isFooter;

  _TextBlock({
    required this.text,
    this.x = 0,
    this.y = 0,
    this.width = 0,
    this.height = 0,
    this.isHeader = false,
    this.isFooter = false,
  });
}

/// Battle-ready native Dart PDF & text parser
/// Follows Docling-inspired architecture: layout analysis → document classification → type-specific extraction → AI enhancement
class NativePdfParser {
  /// Parse any PDF document and extract financial transactions
  static Future<List<Map<String, dynamic>>> parseStatement(
    String filePath, {
    String? password,
  }) async {
    try {
      debugPrint('[NativePDF] ═══════════════════════════════════════');
      debugPrint('[NativePDF] Parsing: $filePath');

      final file = File(filePath);
      if (!await file.exists()) {
        debugPrint('[NativePDF] ❌ File not found');
        return [];
      }

      final bytes = await file.readAsBytes();
      final PdfDocument document;
      try {
        document = password == null || password.isEmpty
            ? PdfDocument(inputBytes: bytes)
            : PdfDocument(inputBytes: bytes, password: password);
      } catch (e) {
        final message = e.toString().toLowerCase();
        if (message.contains('password') || message.contains('encrypt')) {
          throw PdfPasswordRequiredException(
            wrongPassword: password != null && password.isNotEmpty,
          );
        }
        rethrow;
      }

      final pageCount = document.pages.count;
      debugPrint('[NativePDF] 📄 Found $pageCount page(s)');

      if (pageCount > 50) {
        debugPrint('[NativePDF] ⚠️ PDF too large ($pageCount pages)');
        document.dispose();
        return [];
      }

      // Stage 1: Extract text from all pages
      final StringBuffer fullText = StringBuffer();
      for (int i = 0; i < pageCount; i++) {
        final text = PdfTextExtractor(
          document,
        ).extractText(startPageIndex: i, endPageIndex: i);
        fullText.writeln(text);
        debugPrint('[NativePDF] Page ${i + 1}: ${text.length} chars');
      }

      final text = fullText.toString();
      debugPrint('[NativePDF] 📝 Total extracted: ${text.length} chars');

      // Stage 2: Try text-based parsing first
      if (text.trim().isNotEmpty) {
        final transactions = parseTextForTransactions(text);
        if (transactions.isNotEmpty) {
          document.dispose();
          debugPrint(
            '[NativePDF] ✅ Parsed ${transactions.length} transactions via regex pipeline',
          );
          debugPrint('[NativePDF] ═══════════════════════════════════════');
          return transactions;
        }

        // Stage 3: Try spatial layout analysis if regex yielded nothing
        debugPrint(
          '[NativePDF] Regex parsed 0. Trying spatial layout analysis...',
        );
        try {
          final layoutTxs = await _parseViaLayoutAnalysis(document);
          if (layoutTxs.isNotEmpty) {
            document.dispose();
            debugPrint(
              '[NativePDF] ✅ Parsed ${layoutTxs.length} transactions via layout analysis',
            );
            debugPrint('[NativePDF] ═══════════════════════════════════════');
            return layoutTxs;
          }
        } catch (e) {
          debugPrint('[NativePDF] Layout analysis failed: $e');
        }

        // Stage 4: Try AI-enhanced extraction for ambiguous text
        debugPrint('[NativePDF] Trying AI-enhanced extraction...');
        try {
          final aiTxs = await _parseViaAI(text);
          if (aiTxs.isNotEmpty) {
            document.dispose();
            debugPrint(
              '[NativePDF] ✅ Parsed ${aiTxs.length} transactions via AI enhancement',
            );
            debugPrint('[NativePDF] ═══════════════════════════════════════');
            return aiTxs;
          }
        } catch (e) {
          debugPrint('[NativePDF] AI enhancement failed: $e');
        }
      }

      document.dispose();

      // Stage 5: Scanned PDF fallback via page rendering + OCR
      debugPrint(
        '[NativePDF] ❌ No text extracted. Running native PDF page-to-image OCR fallback...',
      );
      try {
        final ocrTxs = await _ocrFallback(filePath);
        if (ocrTxs.isNotEmpty) {
          debugPrint(
            '[NativePDF] ✅ Parsed ${ocrTxs.length} transactions via OCR fallback',
          );
          debugPrint('[NativePDF] ═══════════════════════════════════════');
          return ocrTxs;
        }
      } catch (e) {
        debugPrint('[NativePDF] OCR fallback failed: $e');
      }

      debugPrint('[NativePDF] ═══════════════════════════════════════');
      return [];
    } on PdfPasswordRequiredException {
      rethrow;
    } catch (e, stack) {
      debugPrint('[NativePDF] ❌ Error: $e');
      debugPrint('[NativePDF] Stack: $stack');
      return [];
    }
  }

  /// Parse raw text (from OCR or any source) into transactions
  static List<Map<String, dynamic>> parseTextForTransactions(String text) {
    if (text.trim().isEmpty) return [];
    try {
      final docType = _detectDocumentType(text);
      final source = _detectSource(text);
      debugPrint(
        '[NativePDF] Detected DocType: ${docType.name}, Source: $source',
      );

      final lines = text
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();

      List<ParsedTransaction> transactions;
      switch (docType) {
        case DocumentType.bankStatement:
          if (['PHONEPE', 'PAYTM', 'GPAY', 'AMAZON_PAY'].contains(source)) {
            transactions = _parseUPIStatement(lines, source);
          } else {
            transactions = _parseTraditionalBankStatement(lines, source);
          }
          break;
        case DocumentType.creditCardStatement:
          transactions = _parseCreditCardStatement(lines, source);
          break;
        case DocumentType.utilityBill:
          transactions = _parseUtilityBill(text);
          break;
        case DocumentType.receipt:
          transactions = _parseReceipt(text);
          break;
        case DocumentType.ticket:
          transactions = _parseTicket(text);
          break;
        case DocumentType.invoice:
          transactions = _parseInvoice(text);
          break;
        case DocumentType.billOfSupply:
          transactions = _parseBillOfSupply(text);
          break;
        case DocumentType.billOfMaterials:
          transactions = _parseBillOfMaterials(text);
          break;
        case DocumentType.unknown:
          transactions = _parseGeneric(text);
          break;
      }

      if (transactions.isEmpty) {
        transactions = _parseGenericStatement(lines);
      }

      if (transactions.isEmpty) {
        debugPrint(
          '[NativePDF] Generic statement parser failed. Running aggressive line-by-line fallback...',
        );
        transactions = _parseAggressiveLineByLine(lines);
      }

      final deduped = _deduplicateTransactions(transactions);
      final filtered = deduped
          .where((t) => !_isPromotionalOrBanner(t.description))
          .toList();
      return filtered.map((t) => t.toMap()).toList();
    } catch (e) {
      debugPrint('[NativePDF] parseTextForTransactions error: $e');
      return [];
    }
  }

  // ==================== LAYOUT ANALYSIS (Docling-inspired spatial processing) ====================

  /// Analyze document layout using Syncfusion text line coordinates
  static _LayoutAnalysis _analyzeLayout(PdfDocument document) {
    try {
      final extractor = PdfTextExtractor(document);
      final allBlocks = <_TextBlock>[];
      bool hasTableStructure = false;
      final columnCounts = <int>[];
      String? orientation;

      for (
        int pageIndex = 0;
        pageIndex < (document.pages.count < 5 ? document.pages.count : 5);
        pageIndex++
      ) {
        final textLines = extractor.extractTextLines(
          startPageIndex: pageIndex,
          endPageIndex: pageIndex,
        );

        if (textLines.isEmpty) continue;

        // Detect page orientation from line positions
        final xPositions = textLines.map((l) => l.bounds.left).toList();
        final yPositions = textLines.map((l) => l.bounds.top).toList();
        if (xPositions.isNotEmpty && yPositions.isNotEmpty) {
          final xSpread =
              xPositions.reduce((a, b) => a > b ? a : b) -
              xPositions.reduce((a, b) => a < b ? a : b);
          final ySpread =
              yPositions.reduce((a, b) => a > b ? a : b) -
              yPositions.reduce((a, b) => a < b ? a : b);
          if (xSpread > ySpread) {
            orientation = 'landscape';
          } else {
            orientation = 'portrait';
          }
        }

        // Detect column structure by clustering X positions
        final xClusters = _clusterPositions(xPositions);
        if (xClusters.length > 1) {
          columnCounts.add(xClusters.length);
          hasTableStructure = true;
        }

        // Detect aligned columns (table-like structure)
        final alignedCount = _countAlignedColumns(textLines);
        if (alignedCount > 1) {
          hasTableStructure = true;
        }

        for (final line in textLines) {
          final yCenter = line.bounds.top + line.bounds.height / 2;
          final pageHeight = document.pages[pageIndex].size.height;
          final isHeader = yCenter < pageHeight * 0.1;
          final isFooter = yCenter > pageHeight * 0.9;

          allBlocks.add(
            _TextBlock(
              text: line.text,
              x: line.bounds.left,
              y: line.bounds.top,
              width: line.bounds.width,
              height: line.bounds.height,
              isHeader: isHeader,
              isFooter: isFooter,
            ),
          );
        }
      }

      final avgColumns = columnCounts.isEmpty
          ? 0
          : (columnCounts.reduce((a, b) => a + b) / columnCounts.length)
                .round();

      return _LayoutAnalysis(
        hasTableStructure: hasTableStructure,
        estimatedColumns: avgColumns,
        blocks: allBlocks,
        detectedOrientation: orientation,
      );
    } catch (e) {
      debugPrint('[NativePDF] Layout analysis error: $e');
      return _LayoutAnalysis();
    }
  }

  /// Cluster X positions to detect column boundaries
  static List<List<double>> _clusterPositions(
    List<double> values, {
    double threshold = 50,
  }) {
    if (values.isEmpty) return [];
    final sorted = List<double>.from(values)..sort();
    final clusters = <List<double>>[
      [sorted.first],
    ];

    for (int i = 1; i < sorted.length; i++) {
      if ((sorted[i] - clusters.last.last).abs() > threshold) {
        clusters.add([sorted[i]]);
      } else {
        clusters.last.add(sorted[i]);
      }
    }
    return clusters;
  }

  /// Count how many lines have well-aligned columns
  static int _countAlignedColumns(List<TextLine> lines) {
    if (lines.length < 3) return 0;
    int alignedCount = 0;
    for (int i = 0; i < lines.length - 1; i++) {
      final diff = (lines[i].bounds.left - lines[i + 1].bounds.left).abs();
      if (diff < 20) alignedCount++;
    }
    return alignedCount > lines.length * 0.6 ? alignedCount : 0;
  }

  /// Parse via spatial layout analysis (table column detection)
  static Future<List<Map<String, dynamic>>> _parseViaLayoutAnalysis(
    PdfDocument document,
  ) async {
    final layout = _analyzeLayout(document);

    if (!layout.hasTableStructure || layout.blocks.isEmpty) {
      return [];
    }

    // Extract text respecting layout (filter headers/footers, preserve reading order)
    final bodyBlocks = layout.blocks
        .where((b) => !b.isHeader && !b.isFooter)
        .toList();

    // Sort by Y (top-to-bottom), then X (left-to-right for multi-column)
    bodyBlocks.sort((a, b) {
      final yDiff = a.y.compareTo(b.y);
      if (yDiff != 0) return yDiff;
      return a.x.compareTo(b.x);
    });

    final bodyText = bodyBlocks.map((b) => b.text).join('\n');
    if (bodyText.trim().isEmpty) return [];

    return parseTextForTransactions(bodyText);
  }

  /// AI-enhanced extraction for ambiguous text
  static Future<List<Map<String, dynamic>>> _parseViaAI(String text) async {
    try {
      final aiResult = await localAIService.extractTransactionsWithAICore(text);
      if (aiResult.isEmpty) return [];

      return aiResult.map((tx) {
        final amt = (tx['amount'] as num?)?.toDouble() ?? 0;
        return ParsedTransaction(
          date:
              tx['date'] as String? ??
              DateTime.now().toIso8601String().substring(0, 10),
          description:
              tx['description'] as String? ??
              tx['merchant'] as String? ??
              'Transaction',
          amount: amt,
          type: tx['type'] as String? ?? 'expense',
          category: tx['category'] as String? ?? 'Other',
          merchant: tx['merchant'] as String?,
          confidence: 0.75,
        ).toMap();
      }).toList();
    } catch (e) {
      debugPrint('[NativePDF] AI extraction error: $e');
      return [];
    }
  }

  // ==================== SCANNED PDF OCR FALLBACK ====================

  static Future<List<Map<String, dynamic>>> _ocrFallback(
    String filePath,
  ) async {
    const channel = MethodChannel('com.vitt/pdf_renderer');
    final List<dynamic>? imagePaths = await channel.invokeMethod<List<dynamic>>(
      'renderPdfToImages',
      {'pdfPath': filePath},
    );

    if (imagePaths == null || imagePaths.isEmpty) return [];

    debugPrint(
      '[NativePDF] Rendered ${imagePaths.length} pages to images. Running ML Kit OCR...',
    );
    final StringBuffer ocrBuffer = StringBuffer();

    try {
      for (final path in imagePaths) {
        final recognizedText = await visionOcrService.extractTextFromImage(
          path.toString(),
        );
        ocrBuffer.writeln(recognizedText);
      }
    } finally {
      // Rendered statement pages are plaintext financial data: always remove
      // them, even when OCR consent is missing or OCR throws.
      for (final path in imagePaths) {
        try {
          final tempFile = File(path.toString());
          if (await tempFile.exists()) await tempFile.delete();
        } catch (e) {
          debugPrint('[NativePDF] Error deleting temp image: $e');
        }
      }
    }

    final ocrText = ocrBuffer.toString();
    if (ocrText.trim().isEmpty) return [];

    debugPrint('[NativePDF] OCR extracted ${ocrText.length} chars');
    return parseTextForTransactions(ocrText);
  }

  // ==================== DOCUMENT TYPE DETECTION ====================

  static DocumentType _detectDocumentType(String text) {
    final lower = text.toLowerCase();

    final ccKeywords = [
      'credit card statement',
      'card statement',
      'payment due date',
      'minimum amount due',
      'total amount due',
      'credit limit',
      'available credit',
      'outstanding balance',
      'statement period',
      'card summary',
      'domestic transactions',
      'international transactions',
      'reward points',
      'cash limit',
    ];

    final utilityKeywords = [
      'utility',
      'electricity',
      'water bill',
      'power distribution',
      'gas bill',
      'telecom',
      'broadband',
      'postpaid',
      'telephone',
      'bescom',
      'tneb',
      'mseb',
      'kseb',
      'cesc',
      'uppcl',
      'sbpdcl',
      'indane',
      'hp gas',
      'bharat gas',
      'act fibernet',
      'hathway',
      'airtel fiber',
      'jio fiber',
      'bsnl',
      'bill payment receipt',
      'consumer no',
      'consumer id',
      'connection no',
      'account no',
      'due date',
      'bill date',
      'billing cycle',
      'units consumed',
      'utility bill',
    ];

    final bankKeywords = [
      'statement',
      'account summary',
      'transaction history',
      'opening balance',
      'closing balance',
      'available balance',
      'phonepe',
      'paytm',
      'gpay',
      'google pay',
      'hdfc',
      'sbi',
      'icici',
      'axis',
      'kotak',
      'bank',
      'debit',
      'credit',
      'upi',
      'imps',
      'neft',
      'rtgs',
      'passbook',
      'ledger',
    ];

    final receiptKeywords = [
      'receipt',
      'invoice no',
      'bill no',
      'order id',
      'tax invoice',
      'subtotal',
      'grand total',
      'cgst',
      'sgst',
      'igst',
      'gst',
      'payment successful',
      'thank you for',
      'purchase',
      'successful',
      'transaction successful',
      'paid to',
      'ref no',
      'upi ref',
      'paid successfully',
      'payment receipt',
      'sent successfully',
    ];

    final ticketKeywords = [
      'ticket',
      'booking',
      'pnr',
      'seat',
      'passenger',
      'boarding',
      'flight',
      'train',
      'bus',
      'departure',
      'arrival',
      'journey',
      'irctc',
      'makemytrip',
      'goibibo',
      'redbus',
      'ixigo',
    ];

    final invoiceKeywords = [
      'invoice',
      'bill to',
      'ship to',
      'due date',
      'payment terms',
      'amount due',
      'total due',
      'balance due',
    ];

    final billOfSupplyKeywords = [
      'bill of supply',
      'composition scheme',
      'exempted supply',
      'composition dealer',
      'non-taxable supply',
      'gst bill of supply',
      'composition taxable person',
    ];

    final bomKeywords = [
      'bill of materials',
      'bom',
      'part number',
      'part no',
      'item code',
      'unit price',
      'extended price',
      'sub-assembly',
      'component list',
      'assembly name',
    ];

    int ccScore = ccKeywords.where((k) => lower.contains(k)).length;
    int utilityScore = utilityKeywords.where((k) => lower.contains(k)).length;
    int bankScore = bankKeywords.where((k) => lower.contains(k)).length;
    int receiptScore = receiptKeywords.where((k) => lower.contains(k)).length;
    int ticketScore = ticketKeywords.where((k) => lower.contains(k)).length;
    int invoiceScore = invoiceKeywords.where((k) => lower.contains(k)).length;
    int supplyScore = billOfSupplyKeywords
        .where((k) => lower.contains(k))
        .length;
    int bomScore = bomKeywords.where((k) => lower.contains(k)).length;

    debugPrint(
      '[NativePDF] Scores - CC: $ccScore, Utility: $utilityScore, Bank: $bankScore, Receipt: $receiptScore, Ticket: $ticketScore, Invoice: $invoiceScore, Supply: $supplyScore, BOM: $bomScore',
    );

    if (supplyScore >= 3) {
      return DocumentType.billOfSupply;
    } else if (bomScore >= 2) {
      return DocumentType.billOfMaterials;
    } else if (ccScore >= 2) {
      return DocumentType.creditCardStatement;
    } else if (utilityScore >= 3 && utilityScore > bankScore) {
      return DocumentType.utilityBill;
    } else if (bankScore >= 3 &&
        (bankScore > receiptScore && bankScore > ticketScore)) {
      return DocumentType.bankStatement;
    } else if (ticketScore >= 2 && ticketScore >= receiptScore) {
      return DocumentType.ticket;
    } else if (invoiceScore >= 2 && invoiceScore > receiptScore) {
      return DocumentType.invoice;
    } else if (receiptScore >= 2) {
      return DocumentType.receipt;
    }

    return DocumentType.unknown;
  }

  static String _detectSource(String text) {
    final lower = text.toLowerCase();
    final sources = {
      'PHONEPE': ['phonepe', 'phone pe'],
      'PAYTM': ['paytm'],
      'GPAY': ['google pay', 'gpay', 'g-pay'],
      'HDFC': ['hdfc bank', 'hdfcbank'],
      'SBI': ['state bank of india', 'sbi '],
      'ICICI': ['icici bank', 'icicibank'],
      'AXIS': ['axis bank', 'axisbank'],
      'KOTAK': ['kotak mahindra', 'kotak bank'],
      'YES': ['yes bank'],
      'BOB': ['bank of baroda'],
      'PNB': ['punjab national bank', 'pnb'],
      'CANARA': ['canara bank'],
      'IDBI': ['idbi bank'],
      'IDFC': ['idfc first', 'idfc bank'],
      'FEDERAL': ['federal bank'],
      'INDUSIND': ['indusind bank'],
      'RBL': ['rbl bank'],
      'CRED': ['cred'],
      'AMAZON_PAY': ['amazon pay'],
      'FREECHARGE': ['freecharge'],
      'MOBIKWIK': ['mobikwik'],
    };

    for (final entry in sources.entries) {
      if (entry.value.any((k) => lower.contains(k))) {
        return entry.key;
      }
    }
    return 'UNKNOWN';
  }

  // ==================== BANK STATEMENT STATE-MACHINE PARSER ====================

  static List<ParsedTransaction> _parseTraditionalBankStatement(
    List<String> lines,
    String source,
  ) {
    debugPrint(
      '[NativePDF] Using traditional bank state-machine parser for $source',
    );
    final transactions = <ParsedTransaction>[];

    final skipPatterns = [
      'opening balance',
      'closing balance',
      'available balance',
      'total debit',
      'total credit',
      'total balance',
      'account summary',
      'account number',
      'account no',
      'branch',
      'ifsc',
      'micr',
      'customer id',
      'cif no',
      'statement period',
      'generated on',
      'page no',
      'page ',
      'narration',
      'particulars',
      'description',
      'value date',
      'chq no',
      'cheque no',
      'instrument',
      'carries interest',
      'email',
      'phone',
      'address',
      'statement of account',
    ];

    String? currentTransactionDate;
    List<String> currentTransactionDescriptionLines = [];
    double? currentTransactionAmount;
    String currentTransactionType = 'expense';

    void finalizeCurrentTransaction() {
      if (currentTransactionDate != null && currentTransactionAmount != null) {
        final rawDesc = currentTransactionDescriptionLines
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .join(' ');

        final cleanMerchant = TransactionCategorizer.extractCleanMerchant(
          rawDesc,
        );
        final cleanDesc = _cleanDescription(rawDesc);

        final String description;
        if (cleanMerchant != 'Transaction' && cleanMerchant.isNotEmpty) {
          description = cleanMerchant;
        } else if (cleanDesc.isNotEmpty &&
            TransactionCategorizer.isValidDescription(cleanDesc)) {
          description = cleanDesc;
        } else {
          description = '$source Transaction';
        }

        if (currentTransactionType == 'unknown') {
          final descLower = ('$rawDesc $description').toLowerCase();
          if (RegExp(r'\bcr\b').hasMatch(descLower) ||
              descLower.contains('credit') ||
              descLower.contains('deposit') ||
              descLower.contains('received') ||
              descLower.contains('salary') ||
              descLower.contains('refund') ||
              descLower.contains('interest credit') ||
              descLower.contains('+')) {
            currentTransactionType = 'income';
          } else {
            currentTransactionType = 'expense';
          }
        }

        final category = _resolveCategory(description, rawDesc);

        transactions.add(
          ParsedTransaction(
            date: currentTransactionDate!,
            description: description,
            amount: currentTransactionAmount!,
            type: currentTransactionType,
            category: category,
            merchant: cleanMerchant != 'Transaction'
                ? cleanMerchant
                : description,
            confidence: 0.90,
          ),
        );
      }

      currentTransactionDate = null;
      currentTransactionDescriptionLines = [];

      currentTransactionAmount = null;
      currentTransactionType = 'expense';
    }

    for (final line in lines) {
      final lineLower = line.toLowerCase();
      if (skipPatterns.any((p) => lineLower.contains(p)) ||
          _isPromotionalOrBanner(lineLower)) {
        continue;
      }

      final dateMatch = _extractDate(line);
      if (dateMatch != null) {
        finalizeCurrentTransaction();

        currentTransactionDate = dateMatch;

        final amountResult = _extractTransactionAmount(line);
        if (amountResult != null) {
          currentTransactionAmount = amountResult['amount'] as double;
          currentTransactionType = amountResult['type'] as String? ?? 'unknown';
        }

        final cleanedLine = _removeDateAndAmount(line, dateMatch);
        if (cleanedLine.isNotEmpty) {
          currentTransactionDescriptionLines.add(cleanedLine);
        }
      } else {
        if (currentTransactionDate != null) {
          final amountResult = _extractTransactionAmount(line);
          if (amountResult != null && currentTransactionAmount == null) {
            currentTransactionAmount = amountResult['amount'] as double;
            currentTransactionType =
                amountResult['type'] as String? ?? 'unknown';
          }

          final cleanedLine = _removeAmount(line);
          if (cleanedLine.isNotEmpty) {
            currentTransactionDescriptionLines.add(cleanedLine);
          }
        }
      }
    }

    finalizeCurrentTransaction();

    return transactions;
  }

  // ==================== CREDIT CARD STATE-MACHINE PARSER ====================

  static List<ParsedTransaction> _parseCreditCardStatement(
    List<String> lines,
    String source,
  ) {
    debugPrint(
      '[NativePDF] Using credit card state-machine parser for $source',
    );
    final transactions = <ParsedTransaction>[];

    final skipPatterns = [
      'opening balance',
      'minimum amount',
      'total amount due',
      'credit limit',
      'available credit',
      'outstanding balance',
      'statement period',
      'card summary',
      'statement date',
      'due date',
    ];

    String? currentTransactionDate;
    List<String> currentTransactionDescriptionLines = [];
    double? currentTransactionAmount;
    String currentTransactionType = 'expense';

    void finalizeCurrentTransaction() {
      if (currentTransactionDate != null && currentTransactionAmount != null) {
        final rawDesc = currentTransactionDescriptionLines
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .join(' ');

        final cleanMerchant = TransactionCategorizer.extractCleanMerchant(
          rawDesc,
        );
        final cleanDesc = _cleanDescription(rawDesc);

        final String description;
        if (cleanMerchant != 'Transaction' && cleanMerchant.isNotEmpty) {
          description = cleanMerchant;
        } else if (cleanDesc.isNotEmpty &&
            TransactionCategorizer.isValidDescription(cleanDesc)) {
          description = cleanDesc;
        } else {
          description = '$source CC Transaction';
        }

        final descLower = ('$rawDesc $description').toLowerCase();
        if (descLower.contains('payment received') ||
            descLower.contains('payment cr') ||
            descLower.contains('cashback') ||
            descLower.contains('refund') ||
            descLower.contains('promo credit') ||
            descLower.contains('reversal') ||
            descLower.contains('payt-to-card')) {
          currentTransactionType = 'income';
        } else {
          currentTransactionType = 'expense';
        }

        final category = _resolveCategory(description, rawDesc);

        transactions.add(
          ParsedTransaction(
            date: currentTransactionDate!,
            description: description,
            amount: currentTransactionAmount!,
            type: currentTransactionType,
            category: category,
            merchant: cleanMerchant != 'Transaction'
                ? cleanMerchant
                : description,
            confidence: 0.90,
          ),
        );
      }

      currentTransactionDate = null;
      currentTransactionDescriptionLines = [];

      currentTransactionAmount = null;
      currentTransactionType = 'expense';
    }

    for (final line in lines) {
      final lineLower = line.toLowerCase();
      if (skipPatterns.any((p) => lineLower.contains(p)) ||
          _isPromotionalOrBanner(lineLower)) {
        continue;
      }

      final dateMatch = _extractDate(line);
      if (dateMatch != null) {
        finalizeCurrentTransaction();

        currentTransactionDate = dateMatch;

        final amountResult = _extractTransactionAmount(line);
        if (amountResult != null) {
          currentTransactionAmount = amountResult['amount'] as double;
        }

        final cleanedLine = _removeDateAndAmount(line, dateMatch);
        if (cleanedLine.isNotEmpty) {
          currentTransactionDescriptionLines.add(cleanedLine);
        }
      } else {
        if (currentTransactionDate != null) {
          final amountResult = _extractTransactionAmount(line);
          if (amountResult != null && currentTransactionAmount == null) {
            currentTransactionAmount = amountResult['amount'] as double;
          }

          final cleanedLine = _removeAmount(line);
          if (cleanedLine.isNotEmpty) {
            currentTransactionDescriptionLines.add(cleanedLine);
          }
        }
      }
    }

    finalizeCurrentTransaction();

    return transactions;
  }

  // ==================== UPI APP STATEMENT PARSER ====================

  static List<ParsedTransaction> _parseUPIStatement(
    List<String> lines,
    String source,
  ) {
    debugPrint('[NativePDF] Using UPI statement parser for $source');
    final transactions = <ParsedTransaction>[];

    final skipPatterns = [
      'opening balance',
      'closing balance',
      'available balance',
      'total debit',
      'total credit',
      'total balance',
      'account summary',
      'statement period',
      'generated on',
      'page ',
      'narration',
      'particulars',
      'description',
      'value date',
      'statement of account',
      'period from',
      'opening bal',
      'closing bal',
    ];

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineLower = line.toLowerCase();
      if (skipPatterns.any((p) => lineLower.contains(p)) ||
          _isPromotionalOrBanner(lineLower)) {
        continue;
      }

      final dateMatch = _extractDate(line);
      if (dateMatch != null) {
        String? txType;
        if (RegExp(
          r'\b(?:credited|credit|salary|refund|received|cr)\b',
          caseSensitive: false,
        ).hasMatch(line)) {
          txType = 'income';
        } else if (RegExp(
          r'\b(?:debited|debit|paid|withdrawal|dr)\b',
          caseSensitive: false,
        ).hasMatch(line)) {
          txType = 'expense';
        }
        double? amount;
        String? description;
        String rawNarration = line;

        final lineDesc = _cleanDescription(
          _removeDateAndAmount(line, dateMatch),
        );
        final cleanLineMerchant = TransactionCategorizer.extractCleanMerchant(
          line,
        );
        if (cleanLineMerchant != 'Transaction' &&
            cleanLineMerchant.isNotEmpty) {
          description = cleanLineMerchant;
        } else if (lineDesc.isNotEmpty &&
            !_isPromotionalOrBanner(lineDesc) &&
            TransactionCategorizer.isValidDescription(lineDesc)) {
          description = lineDesc;
        }

        for (int j = i + 1; j < (i + 10).clamp(0, lines.length); j++) {
          final nextLine = lines[j];
          if (_extractDate(nextLine) != null) break;
          if (_isPromotionalOrBanner(nextLine)) continue;
          final nextLineLower = nextLine.toLowerCase();
          rawNarration = '$rawNarration $nextLine';

          if (txType == null) {
            if (nextLineLower.contains('debit') ||
                nextLineLower.contains('debited') ||
                nextLineLower.contains('paid to')) {
              txType = 'expense';
            } else if (nextLineLower.contains('credit') ||
                nextLineLower.contains('credited') ||
                nextLineLower.contains('received from')) {
              txType = 'income';
            }
          }

          if (amount == null) {
            final amtRes = _extractTransactionAmount(nextLine);
            if (amtRes != null) {
              amount = amtRes['amount'] as double?;
              if (amtRes['type'] != 'unknown') {
                txType ??= amtRes['type'] as String?;
              }
            }
          }

          if (description == null ||
              description.startsWith('UPI/') ||
              !TransactionCategorizer.isValidDescription(description)) {
            final nextCleanMerchant =
                TransactionCategorizer.extractCleanMerchant(nextLine);
            if (nextCleanMerchant != 'Transaction' &&
                nextCleanMerchant.isNotEmpty) {
              description = nextCleanMerchant;
            } else {
              final desc = _extractDescription(nextLine);
              if (desc != null &&
                  !_isPromotionalOrBanner(desc) &&
                  TransactionCategorizer.isValidDescription(desc)) {
                description = desc;
              }
            }
          }

          if (amount != null &&
              description != null &&
              TransactionCategorizer.isValidDescription(description)) {
            break;
          }
        }

        if (amount != null && amount >= 1) {
          txType ??= 'expense';
          description ??= '$source Transaction';

          if (!_isPromotionalOrBanner(description)) {
            final category = _resolveCategory(description, rawNarration);
            transactions.add(
              ParsedTransaction(
                date: dateMatch,
                description: description,
                amount: amount,
                type: txType,
                category: category,
                merchant: description,
                confidence: 0.9,
              ),
            );
          }
        }
      }
    }

    return transactions;
  }

  // ==================== UTILITY BILL PARSER ====================

  static List<ParsedTransaction> _parseUtilityBill(String text) {
    debugPrint('[NativePDF] Using utility bill parser');
    final transactions = <ParsedTransaction>[];
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final lower = text.toLowerCase();

    String merchant = 'Utility Biller';

    final billers = {
      'BESCOM': ['bescom', 'bangalore electricity'],
      'TNEB': ['tneb', 'tangedco', 'tamil nadu electricity'],
      'MSEB': ['mseb', 'mahadiscom', 'maharashtra electricity'],
      'KSEB': ['kseb', 'kerala state electricity'],
      'Airtel': ['airtel', 'bharti airtel'],
      'Jio': ['jio', 'reliance jio'],
      'Vi': ['vodafone idea', ' idea ', ' vi '],
      'ACT Fibernet': ['act fibernet', 'atria convergence'],
      'Hathway': ['hathway'],
      'Tata Play': ['tata play', 'tata sky'],
      'Indane Gas': ['indane'],
      'HP Gas': ['hp gas', 'hindustan petroleum'],
      'Bharat Gas': ['bharat gas'],
      'LIC': ['lic ', 'life insurance corporation'],
    };

    for (final entry in billers.entries) {
      if (entry.value.any((k) => lower.contains(k))) {
        merchant = entry.key;
        break;
      }
    }

    String category = 'Utilities';
    if (RegExp(
      r'insurance|lic|premium',
      caseSensitive: false,
    ).hasMatch(lower)) {
      category = 'Insurance';
    }

    String? billDate;

    for (final line in lines) {
      final lineLower = line.toLowerCase();
      if (lineLower.contains('bill date') ||
          lineLower.contains('statement date') ||
          lineLower.contains('invoice date')) {
        billDate ??= _extractDate(line);
      }
    }

    billDate ??= _extractDate(text);
    final finalDate =
        billDate ?? DateTime.now().toIso8601String().substring(0, 10);

    double? billAmount;
    final amountPatterns = [
      RegExp(
        r'(?:total\s+amount\s+due|amount\s+payable|net\s+payable|total\s+due|amount\s+due|bill\s+amount|total\s+payable|payable\s+amount|current\s+charges|total\s+charges|gross\s+amount)[\s:]*₹?\s*([\d,]+(?:\.\d{1,2})?)',
        caseSensitive: false,
      ),
      RegExp(r'(?:₹|Rs\.?|INR)\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false),
    ];

    for (final pattern in amountPatterns) {
      for (final line in lines) {
        final match = pattern.firstMatch(line);
        if (match != null) {
          final amtStr = match.group(1)?.replaceAll(',', '');
          if (amtStr != null) {
            final amt = double.tryParse(amtStr);
            if (amt != null && amt > 10) {
              billAmount = amt;
              break;
            }
          }
        }
      }
      if (billAmount != null) break;
    }

    if (billAmount == null) {
      double maxAmt = 0;
      for (final line in lines) {
        final amt = _extractAmount(line);
        if (amt != null && amt > maxAmt && amt < 1000000) {
          maxAmt = amt;
        }
      }
      if (maxAmt > 0) billAmount = maxAmt;
    }

    if (billAmount != null && billAmount > 0) {
      transactions.add(
        ParsedTransaction(
          date: finalDate,
          description: '$merchant Bill Payment',
          amount: billAmount,
          type: 'expense',
          category: category,
          merchant: merchant,
          confidence: 0.9,
        ),
      );
    }

    return transactions;
  }

  // ==================== ADVANCED RECEIPT/SCREENSHOT PARSER ====================

  static List<ParsedTransaction> _parseReceipt(String text) {
    debugPrint('[NativePDF] Using advanced receipt parser');
    final transactions = <ParsedTransaction>[];

    final lower = text.toLowerCase();

    bool isUPI =
        lower.contains('upi') ||
        lower.contains('payment successful') ||
        lower.contains('successful') ||
        lower.contains('transaction successful') ||
        lower.contains('paid successfully') ||
        lower.contains('sent successfully') ||
        lower.contains('sent to') ||
        lower.contains('paid to');

    if (isUPI) {
      final upiTx = _parseUPIReceipt(text);
      if (upiTx != null) {
        transactions.add(upiTx);
        return transactions;
      }
    }

    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    String? merchantName;
    String? date;
    double? totalAmount;

    for (int i = 0; i < lines.length && i < 20; i++) {
      final line = lines[i];
      final lineLower = line.toLowerCase();

      if (merchantName == null && i < 10) {
        if (!_isNoiseOrTimestampLine(line) && !_isPromotionalOrBanner(line)) {
          final amt = _extractAmount(line);
          if (amt == null) {
            final clean = TransactionCategorizer.extractCleanMerchant(line);
            if (clean != 'Transaction' && clean.isNotEmpty) {
              merchantName = clean;
            }
          }
        }
      }

      date ??= _extractDate(line);

      if (totalAmount == null) {
        if (lineLower.contains('total') ||
            lineLower.contains('grand total') ||
            lineLower.contains('amount due') ||
            lineLower.contains('amount paid') ||
            lineLower.contains('net payable') ||
            lineLower.contains('to pay')) {
          totalAmount = _extractAmount(line);
        }
      }
    }

    if (totalAmount == null) {
      double maxAmount = 0;
      for (final line in lines) {
        final amt = _extractAmount(line);
        if (amt != null && amt > maxAmount && amt < 1000000) {
          maxAmount = amt;
        }
      }
      if (maxAmount > 0) totalAmount = maxAmount;
    }

    if (totalAmount != null && totalAmount > 0) {
      transactions.add(
        ParsedTransaction(
          date: date ?? DateTime.now().toIso8601String().substring(0, 10),
          description: merchantName ?? 'Receipt Purchase',
          amount: totalAmount,
          type: 'expense',
          category: _categorize(merchantName ?? text, totalAmount),
          merchant: merchantName,
          confidence: 0.85,
        ),
      );
    }

    return transactions;
  }

  static ParsedTransaction? _parseUPIReceipt(String text) {
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final lower = text.toLowerCase();

    double? amount;
    final amtPatterns = [
      RegExp(r'₹\s*([\d,]+(?:\.\d{1,2})?)'),
      RegExp(r'Rs\.?\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false),
      RegExp(r'INR\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false),
      RegExp(r'\b(\d{2,5}\.\d{2})\b'),
      RegExp(r'\b(\d{2,5})\b'),
    ];

    for (final pattern in amtPatterns) {
      for (final line in lines) {
        final match = pattern.firstMatch(line);
        if (match != null) {
          final amtStr = match.group(1)?.replaceAll(',', '');
          if (amtStr != null) {
            final amt = double.tryParse(amtStr);
            if (amt != null && amt >= 1 && amt <= 100000) {
              amount = amt;
              break;
            }
          }
        }
      }
      if (amount != null) break;
    }

    if (amount == null) return null;

    String merchant = 'UPI Recipient';

    final merchantPatterns = [
      RegExp(
        r'(?:paid to|successfully paid to|to|sent to|payment to|transfer to)\s+([^\n]+)',
        caseSensitive: false,
      ),
      RegExp(r'([^\n]+)\s+(?:received|refunded)', caseSensitive: false),
    ];

    for (final pattern in merchantPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final candidate = match.group(1)?.trim();
        if (candidate != null &&
            candidate.length > 2 &&
            candidate.length < 50) {
          final clean = TransactionCategorizer.extractCleanMerchant(candidate);
          if (clean != 'Transaction' && clean.isNotEmpty) {
            merchant = clean;
            break;
          } else if (!_isNoiseOrTimestampLine(candidate)) {
            merchant = candidate;
            break;
          }
        }
      }
    }

    if (merchant == 'UPI Recipient') {
      for (final line in lines) {
        if (_isNoiseOrTimestampLine(line) || _isPromotionalOrBanner(line)) {
          continue;
        }
        final clean = TransactionCategorizer.extractCleanMerchant(line);
        if (clean != 'Transaction' && clean.isNotEmpty) {
          merchant = clean;
          break;
        }
      }
    }

    String? date = _extractDate(text);

    String type = 'expense';
    if (lower.contains('received from') ||
        lower.contains('refunded') ||
        lower.contains('credited')) {
      type = 'income';
    }

    return ParsedTransaction(
      date: date ?? DateTime.now().toIso8601String().substring(0, 10),
      description: merchant,
      amount: amount,
      type: type,
      category: _categorize(merchant, amount),
      merchant: merchant,
      confidence: 0.9,
    );
  }

  // ==================== TICKET PARSER ====================

  static List<ParsedTransaction> _parseTicket(String text) {
    debugPrint('[NativePDF] Using ticket parser');
    final transactions = <ParsedTransaction>[];
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final lower = text.toLowerCase();

    String? date;
    double? amount;
    String description = 'Ticket Booking';
    String category = 'Travel';

    if (lower.contains('flight') ||
        lower.contains('airline') ||
        lower.contains('boarding')) {
      description = 'Flight Ticket';
      category = 'Travel';
    } else if (lower.contains('train') ||
        lower.contains('irctc') ||
        lower.contains('pnr')) {
      description = 'Train Ticket';
      category = 'Travel';
    } else if (lower.contains('bus') || lower.contains('redbus')) {
      description = 'Bus Ticket';
      category = 'Travel';
    } else if (lower.contains('movie') ||
        lower.contains('cinema') ||
        lower.contains('bookmyshow')) {
      description = 'Movie Ticket';
      category = 'Entertainment';
    } else if (lower.contains('event') ||
        lower.contains('concert') ||
        lower.contains('show')) {
      description = 'Event Ticket';
      category = 'Entertainment';
    }

    for (final line in lines) {
      date ??= _extractDate(line);

      final lineLower = line.toLowerCase();
      if (amount == null &&
          (lineLower.contains('total') ||
              lineLower.contains('fare') ||
              lineLower.contains('amount') ||
              lineLower.contains('price'))) {
        amount = _extractAmount(line);
      }
    }

    if (amount == null) {
      double maxAmount = 0;
      for (final line in lines) {
        final amt = _extractAmount(line);
        if (amt != null && amt > maxAmount && amt < 1000000) {
          maxAmount = amt;
        }
      }
      if (maxAmount > 0) amount = maxAmount;
    }

    if (amount != null && amount > 0) {
      transactions.add(
        ParsedTransaction(
          date: date ?? DateTime.now().toIso8601String().substring(0, 10),
          description: description,
          amount: amount,
          type: 'expense',
          category: category,
          merchant: description,
          confidence: 0.85,
        ),
      );
    }

    return transactions;
  }

  // ==================== BILL OF SUPPLY PARSER ====================

  static List<ParsedTransaction> _parseBillOfSupply(String text) {
    debugPrint('[NativePDF] Using Bill of Supply parser');
    final transactions = <ParsedTransaction>[];
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    String? supplierName;
    String? date = _extractDate(text);
    double? totalAmount;

    for (int i = 0; i < lines.length && i < 15; i++) {
      final line = lines[i];
      final lineLower = line.toLowerCase();

      if (supplierName == null && i < 6) {
        if (!lineLower.contains('bill of supply') &&
            !lineLower.contains('gstin') &&
            !lineLower.contains('date') &&
            !lineLower.contains('original') &&
            !lineLower.contains('tax') &&
            line.length > 3 &&
            line.length < 50) {
          if (RegExp(r'^[A-Za-z]').hasMatch(line)) {
            supplierName = line;
          }
        }
      }

      if (totalAmount == null) {
        if (lineLower.contains('total amount') ||
            lineLower.contains('net amount') ||
            lineLower.contains('grand total') ||
            lineLower.contains('total payable')) {
          totalAmount = _extractAmount(line);
        }
      }
    }

    if (totalAmount == null) {
      double maxAmt = 0;
      for (final line in lines) {
        if (_isTaxOrCalculationNoise(line)) continue;
        final amt = _extractAmount(line);
        if (amt != null && amt > maxAmt && amt < 5000000) {
          maxAmt = amt;
        }
      }
      if (maxAmt > 0) totalAmount = maxAmt;
    }

    if (totalAmount != null && totalAmount > 0) {
      transactions.add(
        ParsedTransaction(
          date: date ?? DateTime.now().toIso8601String().substring(0, 10),
          description: supplierName != null
              ? 'Bill of Supply - $supplierName'
              : 'Bill of Supply',
          amount: totalAmount,
          type: 'expense',
          category: 'Business Expenses',
          merchant: supplierName,
          confidence: 0.9,
        ),
      );
    }

    return transactions;
  }

  // ==================== BILL OF MATERIALS (BOM) PARSER ====================

  static List<ParsedTransaction> _parseBillOfMaterials(String text) {
    debugPrint('[NativePDF] Using Bill of Materials (BOM) parser');
    final transactions = <ParsedTransaction>[];
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    String? date = _extractDate(text);
    double? totalCost;
    String bomTitle = 'Bill of Materials';

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineLower = line.toLowerCase();

      if (i < 5 &&
          (lineLower.contains('assembly') ||
              lineLower.contains('bom') ||
              lineLower.contains('project'))) {
        bomTitle = line;
      }

      if (totalCost == null) {
        if (lineLower.contains('total cost') ||
            lineLower.contains('total bom cost') ||
            lineLower.contains('extended total') ||
            lineLower.contains('grand total')) {
          totalCost = _extractAmount(line);
        }
      }
    }

    if (totalCost == null) {
      double maxAmt = 0;
      for (final line in lines) {
        if (_isTaxOrCalculationNoise(line)) continue;
        final amt = _extractAmount(line);
        if (amt != null && amt > maxAmt && amt < 10000000) {
          maxAmt = amt;
        }
      }
      if (maxAmt > 0) totalCost = maxAmt;
    }

    if (totalCost != null && totalCost > 0) {
      transactions.add(
        ParsedTransaction(
          date: date ?? DateTime.now().toIso8601String().substring(0, 10),
          description: bomTitle,
          amount: totalCost,
          type: 'expense',
          category: 'Business Expenses',
          merchant: 'BOM Component Supplier',
          confidence: 0.88,
        ),
      );
    }

    return transactions;
  }

  static bool _isTaxOrCalculationNoise(String text) {
    final lower = text.toLowerCase().trim();
    if (lower.isEmpty) return true;

    final taxNoiseKeywords = [
      'cgst',
      'sgst',
      'igst',
      'vat',
      'cess',
      'hsn/sac',
      'sac code',
      'subtotal',
      'sub-total',
      'total tax',
      'taxable value',
      'tax amount',
      'tax rate',
      'round off',
      'rounded off',
      'cgst@',
      'sgst@',
      'igst@',
      'cgst (',
      'sgst (',
      'igst (',
      'gst %',
      'gst rate',
      'tax percentage',
      'tax breakdown',
    ];

    if (taxNoiseKeywords.any((kw) => lower.contains(kw))) {
      if (lower.contains('grand total') ||
          lower.contains('net payable') ||
          lower.contains('total amount due')) {
        return false;
      }
      return true;
    }
    return false;
  }

  // ==================== INVOICE PARSER ====================

  static List<ParsedTransaction> _parseInvoice(String text) {
    debugPrint('[NativePDF] Using invoice parser');
    return _parseReceipt(text);
  }

  // ==================== GENERIC PARSER ====================

  static List<ParsedTransaction> _parseGeneric(String text) {
    debugPrint('[NativePDF] Using smart generic fallback parser');

    final lower = text.toLowerCase();
    final isStatement = RegExp(
      r'statement|transaction\s+history|closing\s+balance|opening\s+balance|ledger|passbook',
      caseSensitive: false,
    ).hasMatch(lower);

    if (isStatement) {
      final lines = text
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      final source = _detectSource(text);
      return _parseTraditionalBankStatement(lines, source);
    }

    final utilityTx = _parseUtilityBill(text);
    if (utilityTx.isNotEmpty) {
      return utilityTx;
    }

    final receiptTx = _parseReceipt(text);
    if (receiptTx.isNotEmpty) {
      return receiptTx;
    }

    return [];
  }

  static List<ParsedTransaction> _parseGenericStatement(List<String> lines) {
    return _parseTraditionalBankStatement(lines, 'Generic');
  }

  /// Extremely robust fallback: parses each line independently.
  /// If a line contains both a date and a valid transaction amount,
  /// it constructs a standalone transaction for that line.
  static List<ParsedTransaction> _parseAggressiveLineByLine(
    List<String> lines,
  ) {
    final transactions = <ParsedTransaction>[];

    for (final line in lines) {
      final lineLower = line.toLowerCase();
      if (lineLower.contains('opening balance') ||
          lineLower.contains('closing balance') ||
          lineLower.contains('available balance') ||
          lineLower.contains('page ') ||
          lineLower.contains('statement period') ||
          lineLower.contains('generated on') ||
          _isPromotionalOrBanner(lineLower) ||
          _isNoiseOrTimestampLine(line)) {
        continue;
      }

      final date = _extractDate(line);
      if (date == null) continue;

      final amountResult = _extractTransactionAmount(line);
      if (amountResult == null) continue;

      final double amount = amountResult['amount'] as double;
      final String type = amountResult['type'] as String? ?? 'unknown';

      String rawDescription = _removeDateAndAmount(line, date);
      final cleanMerchant = TransactionCategorizer.extractCleanMerchant(
        rawDescription,
      );
      final cleanDesc = _cleanDescription(rawDescription);

      final String description;
      if (cleanMerchant != 'Transaction' && cleanMerchant.isNotEmpty) {
        description = cleanMerchant;
      } else if (cleanDesc.isNotEmpty &&
          TransactionCategorizer.isValidDescription(cleanDesc)) {
        description = cleanDesc;
      } else {
        description = 'Transaction';
      }

      final category = _resolveCategory(description, rawDescription);

      transactions.add(
        ParsedTransaction(
          date: date,
          description: description,
          amount: amount,
          type: type,
          category: category,
          merchant: cleanMerchant != 'Transaction'
              ? cleanMerchant
              : description,
          confidence: 0.7,
        ),
      );
    }

    return transactions;
  }

  // ==================== UTILITY FUNCTIONS ====================

  /// Detect whether a line is OCR noise, timestamp (e.g. "10==13 am", "10:13 AM"), status bar indicator, or generic UI label
  static bool _isNoiseOrTimestampLine(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return true;
    final lower = trimmed.toLowerCase();

    // 1. Time strings with normal or OCR corrupted delimiters (10:13 AM, 10==13 am, 02≡55 pm, 10.13 am, 10-13-am)
    if (RegExp(
      r'^\s*\d{1,2}\s*[:=.\-_~☰≡―—–]{0,3}\s*\d{2}(?:\s*[:=.\-_~☰≡―—–]{0,3}\s*\d{2})?\s*(?:am|pm|hrs|hours)?\s*$',
      caseSensitive: false,
    ).hasMatch(lower)) {
      return true;
    }
    // 2. Standalone indicators (AM/PM, Battery 100%, 5G, VoLTE, WiFi)
    if (RegExp(
      r'^\s*(?:am|pm|hrs|\d{1,3}%|5g|4g|3g|lte|volte|wifi)\s*$',
      caseSensitive: false,
    ).hasMatch(lower)) {
      return true;
    }
    // 3. Dates
    if (RegExp(
      r'^\s*(?:\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}|\d{4}[/\-.]\d{1,2}[/\-.]\d{1,2})\s*$',
    ).hasMatch(lower)) {
      return true;
    }
    // 4. Standalone row numbers (e.g. "06=", "05", "06 ☰", "01"), pure numbers or non-alphanumeric noise
    if (RegExp(
          r'^\s*0*\d{1,3}\s*[:=.\-_|~]*\s*$',
          caseSensitive: false,
        ).hasMatch(trimmed) ||
        RegExp(r'^\s*\d+\s*$').hasMatch(trimmed) ||
        RegExp(r'^[^a-zA-Z0-9]+$').hasMatch(trimmed) ||
        !RegExp(r'[a-zA-Z]').hasMatch(trimmed)) {
      return true;
    }
    // 5. Common UI buttons / status bar headers
    final uiNoise = [
      'receipt',
      'tax invoice',
      'invoice',
      'bill of supply',
      'bill of materials',
      'payment successful',
      'transaction successful',
      'paid successfully',
      'sent successfully',
      'payment details',
      'transaction details',
      'view details',
      'order id',
      'upi ref',
      'status',
      'completed',
      'pending',
      'failed',
      'welcome',
      'thank you',
      'thanks for',
      'total amount',
      'grand total',
      'amount due',
      'amount paid',
      'net payable',
      'to pay',
      'back',
      'done',
      'share',
      'close',
      'cancel',
      'screenshot',
      'google pay',
      'phonepe',
      'paytm',
    ];
    if (uiNoise.any((noise) => lower == noise || lower == '$noise:')) {
      return true;
    }

    return false;
  }

  /// Detect if a line or description is a promotional offer, cashback ad, or banner text
  static bool _isPromotionalOrBanner(String text) {
    if (text.trim().isEmpty) return false;
    final lower = text.toLowerCase();

    final promoKeywords = [
      'promotional', 'sponsored', 'special offer', 'promo banner', 'banner:',
      'cashback', 'scratch card', 'scratchcard', 'reward points', 'rewards',
      'discount of', 'discount on', 'flat cashback', 'win up to', 'get up to',
      'earn up to', 'save up to', 'use code', 'coupon code', 'apply coupon',
      'valid till', 't&c apply', 'terms & conditions', 'terms and conditions',
      'download app', 'refer and earn', 'invite friends', 'personal loan',
      'pre-approved', 'instant loan', '0% emi', 'no cost emi', 'scratch & win',
      'claimed scratch card', 'offer valid', 'limited period offer',
      'click here to claim', 'gift voucher', 'cashback offer', 'promo discount',
      'banner ad', 'spin & win', 'scratchcard', 'claim now', 'offer expires',
      'instant discount', 'zero processing fee', 'interest starting from',
      // Insurance & Policy Ads Filter
      'insurance policy',
      'policy no',
      'policy number',
      'sum insured',
      'nominee',
      'irdai',
      'policyholder',
      'insurance coverage',
      'term insurance',
      'health insurance',
      'accident cover',
      'premium payable',
      'policy term',
      'plan name',
      'certificate no',
      'life cover', 'insured amount', 'policy tenure', 'insurance partner',
      // Legal & Disclaimer Footers Filter
      'disclaimer', 'this is a computer generated', 'subject to realization',
      'statutory warning', 'regd office', 'registered office', 'cin:', 'gstin:',
      'toll free',
      'customer care',
      'grievance officer',
      'ombudsman',
      'bank statement generated',
      'apply now',
      'credit card offer',
      'pre-approved credit',
      'zero annual fee',
    ];

    return promoKeywords.any((kw) => lower.contains(kw));
  }

  /// Fuzzy normalize raw bank/UPI merchant string to clean display name
  static String fuzzyNormalizeMerchant(String description) {
    return TransactionCategorizer.extractCleanMerchant(description);
  }

  /// Extract date from text - supports many formats
  static String? _extractDate(String text) {
    final monthMap = {
      'jan': '01',
      'january': '01',
      'feb': '02',
      'february': '02',
      'mar': '03',
      'march': '03',
      'apr': '04',
      'april': '04',
      'may': '05',
      'jun': '06',
      'june': '06',
      'jul': '07',
      'july': '07',
      'aug': '08',
      'august': '08',
      'sep': '09',
      'sept': '09',
      'september': '09',
      'oct': '10',
      'october': '10',
      'nov': '11',
      'november': '11',
      'dec': '12',
      'december': '12',
    };

    final patterns = [
      RegExp(
        r'(\d{1,2})[\s\-\/.]+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?[\s\-\/.]+(\d{2,4})',
        caseSensitive: false,
      ),
      RegExp(
        r'(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?\s+(\d{1,2})[,.]?\s*(\d{4})',
        caseSensitive: false,
      ),
      RegExp(r'(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4})'),
      RegExp(r'(\d{4})[/\-.](\d{1,2})[/\-.](\d{1,2})'),
      RegExp(r'\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2})\b'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        try {
          String day, month, year;
          final groups = match.groups([1, 2, 3]);

          if (groups[0] != null && RegExp(r'^[a-zA-Z]').hasMatch(groups[0]!)) {
            final monthKey = groups[0]!.toLowerCase().substring(0, 3);
            month = monthMap[monthKey] ?? '01';
            day = groups[1]!.padLeft(2, '0');
            year = groups[2]!.length == 4 ? groups[2]! : '20${groups[2]}';
          } else if (groups[1] != null &&
              RegExp(r'^[a-zA-Z]').hasMatch(groups[1]!)) {
            day = groups[0]!.padLeft(2, '0');
            final monthKey = groups[1]!.toLowerCase().substring(0, 3);
            month = monthMap[monthKey] ?? '01';
            year = groups[2]!.length == 4 ? groups[2]! : '20${groups[2]}';
          } else if (groups[0]!.length == 4) {
            year = groups[0]!;
            month = groups[1]!.padLeft(2, '0');
            day = groups[2]!.padLeft(2, '0');
          } else {
            day = groups[0]!.padLeft(2, '0');
            month = groups[1]!.padLeft(2, '0');
            year = groups[2]!.length == 4 ? groups[2]! : '20${groups[2]}';
          }

          final d = int.tryParse(day);
          final m = int.tryParse(month);
          final y = int.tryParse(year);
          if (d != null &&
              m != null &&
              y != null &&
              d >= 1 &&
              d <= 31 &&
              m >= 1 &&
              m <= 12 &&
              y >= 2000) {
            return '$year-$month-$day';
          }
        } catch (e) {
          debugPrint('[NativePDF] Date component parse error: $e');
        }
      }
    }

    return null;
  }

  /// Extract a single amount from text (currency-prefixed only, robust against phone numbers & tax components)
  static double? _extractAmount(String text) {
    final lower = text.toLowerCase();

    if (lower.contains('cgst') ||
        lower.contains('sgst') ||
        lower.contains('igst') ||
        lower.contains('gstin')) {
      if (!lower.contains('total') &&
          !lower.contains('grand total') &&
          !lower.contains('amount paid')) {
        return null;
      }
    }

    final patterns = [
      RegExp(r'₹\s*([\d,]+(?:\.\d{1,2})?)'),
      RegExp(r'Rs\.?\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false),
      RegExp(r'INR\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false),
      RegExp(r'[\$€£]\s*([\d,]+(?:\.\d{1,2})?)'),
      RegExp(r'AED\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false),
      RegExp(r'([\d,]+\.\d{2})\s*(?:Cr|Dr|CR|DR)\b'),
      RegExp(r'[+\-]\s*₹\s*([\d,]+(?:\.\d{1,2})?)'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final amtStr = match.group(1)?.replaceAll(',', '');
        if (amtStr != null) {
          if (amtStr.length >= 10 && !amtStr.contains('.')) {
            continue;
          }
          final amt = double.tryParse(amtStr);
          if (amt != null && amt > 0 && amt < 10000000) return amt;
        }
      }
    }

    return null;
  }

  /// Extract transaction amount with type info from a bank statement line.
  static Map<String, dynamic>? _extractTransactionAmount(String text) {
    final currencyPatterns = [
      RegExp(r'₹\s*([\d,]+(?:\.\d{1,2})?)'),
      RegExp(r'Rs\.?\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false),
      RegExp(r'INR\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false),
    ];

    for (final pattern in currencyPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final amtStr = match.group(1)?.replaceAll(',', '');
        if (amtStr != null) {
          final amt = double.tryParse(amtStr);
          if (amt != null && amt > 0) {
            return {'amount': amt, 'type': 'unknown'};
          }
        }
      }
    }

    final decimalAmounts = <double>[];
    final decimalPattern = RegExp(r'(?<![\d])([\d,]+\.\d{2})(?![\d])');
    for (final match in decimalPattern.allMatches(text)) {
      final amtStr = match.group(1)?.replaceAll(',', '');
      if (amtStr != null) {
        final amt = double.tryParse(amtStr);
        if (amt != null && amt >= 1 && amt <= 10000000) {
          decimalAmounts.add(amt);
        }
      }
    }

    if (decimalAmounts.isEmpty) return null;

    String txType = 'unknown';
    if (RegExp(
      r'\bCr\b|\bCR\b|\bcredit\b',
      caseSensitive: false,
    ).hasMatch(text)) {
      txType = 'income';
    } else if (RegExp(
      r'\bDr\b|\bDR\b|\bdebit\b',
      caseSensitive: false,
    ).hasMatch(text)) {
      txType = 'expense';
    }

    if (decimalAmounts.length == 1) {
      return {'amount': decimalAmounts[0], 'type': txType};
    }

    if (decimalAmounts.length >= 2) {
      if (decimalAmounts.length >= 3) {
        return {'amount': decimalAmounts[0], 'type': txType};
      }

      return {'amount': decimalAmounts[0], 'type': txType};
    }

    return null;
  }

  /// Extract description from line
  static String? _extractDescription(String text) {
    final skipPatterns = [
      'transaction id',
      'utr no',
      'reference no',
      'ref no',
      'paid by',
      'credited to',
      'debited from',
      'xxxx',
      'page',
      'date',
      'amount',
      'balance',
      'upi',
      'support',
      'help',
      'contact',
      'generated',
    ];

    final lower = text.toLowerCase();
    if (skipPatterns.any((p) => lower.contains(p))) return null;
    if (_isNoiseOrTimestampLine(text)) return null;
    if (text.length < 4) return null;

    final patterns = [
      RegExp(r'Paid to\s+(.+)', caseSensitive: false),
      RegExp(r'Received from\s+(.+)', caseSensitive: false),
      RegExp(r'Transfer to\s+(.+)', caseSensitive: false),
      RegExp(r'Payment to\s+(.+)', caseSensitive: false),
      RegExp(r'Recharge\s+(.+)', caseSensitive: false),
      RegExp(r'Bill Payment\s+(.+)', caseSensitive: false),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        return match.group(1)?.trim();
      }
    }

    if (text.length > 5 && text.length < 100) {
      return text.length > 60 ? text.substring(0, 60) : text;
    }

    return null;
  }

  /// Clean a line to get description
  static String _cleanDescription(String text) {
    String cleaned = text
        .replaceAll(
          RegExp(r'^\s*0*\d{1,3}\s*[:=.\-_|~]*\s*', caseSensitive: false),
          ' ',
        ) // Strip leading row numbers (06=, 05, etc.)
        .replaceAll(
          RegExp(r'[☰≡―—–❚●▪■□▲▼►◄◆◇*#=_~|\\^/]+'),
          ' ',
        ) // Strip OCR menu and table borders
        .replaceAll(RegExp(r'₹[\d,\.]+'), '')
        .replaceAll(RegExp(r'Rs\.?\s*[\d,\.]+', caseSensitive: false), '')
        .replaceAll(RegExp(r'INR\s*[\d,\.]+', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b\d{1,4}[/\-.]\d{1,2}[/\-.]\d{1,4}\b'), '')
        .replaceAll(
          RegExp(
            r'\b\d{1,2}[\s\-\/.]+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?[\s\-\/.]*\d{2,4}\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(
          RegExp(
            r'\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?\s+\d{1,2}[,.]?\s+\d{2,4}\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(
          RegExp(
            r'\b\d{1,2}\s*[:=.\-_~☰≡―—–]{0,3}\s*\d{2}(?:\s*[:=.\-_~☰≡―—–]{0,3}\s*\d{2})?\s*(?:am|pm|hrs|hours)?\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(r'\b(?:am|pm|hrs|a\.m\.|p\.m\.)\b', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'\b\d{1,3}%\b'), '')
        .replaceAll(
          RegExp(
            r'\b(?:5G|4G|3G|2G|LTE|VoLTE|WiFi|Wi-Fi|Kb/s|Mb/s|GB/s|KB/s|MB/s|GB/s|kbps|mbps)\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\b(?:Cr|Dr|CR|DR)\b'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    // If cleaned string has no valid letters or is just leftover digits/symbols, reject it
    if (!RegExp(r'[a-zA-Z].*[a-zA-Z]').hasMatch(cleaned)) {
      return '';
    }

    return cleaned.length > 60 ? cleaned.substring(0, 60) : cleaned;
  }

  static String _removeDateAndAmount(String line, String rawDateStr) {
    String result = line;
    result = result.replaceAll(
      RegExp(
        r'\d{1,2}[\s\-\/.]+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?[\s\-\/.]*\d{2,4}',
        caseSensitive: false,
      ),
      '',
    );
    result = result.replaceAll(
      RegExp(
        r'(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?\s*\d{1,2}[,.]?\s*\d{2,4}',
        caseSensitive: false,
      ),
      '',
    );
    result = result.replaceAll(
      RegExp(r'\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}'),
      '',
    );
    result = result.replaceAll(
      RegExp(
        r'\b\d{1,2}[/\-.](Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*[/\-.]\d{2,4}\b',
        caseSensitive: false,
      ),
      '',
    );
    result = _removeAmount(result);
    return result.trim();
  }

  static String _removeAmount(String line) {
    String result = line;
    result = result.replaceAll(RegExp(r'₹\s*[\d,]+(?:\.\d{1,2})?'), '');
    result = result.replaceAll(
      RegExp(r'Rs\.?\s*[\d,]+(?:\.\d{1,2})?', caseSensitive: false),
      '',
    );
    result = result.replaceAll(
      RegExp(r'INR\s*[\d,]+(?:\.\d{1,2})?', caseSensitive: false),
      '',
    );
    result = result.replaceAll(RegExp(r'\b[\d,]+\.\d{2}\b'), '');
    result = result.replaceAll(RegExp(r'\s+'), ' ').trim();
    return result;
  }

  /// Safely resolve transaction category by prioritizing clean merchant description,
  /// falling back to raw narration only if unclassified or generic transfer.
  static String _resolveCategory(String description, String rawNarration) {
    var category = TransactionCategorizer.categorize(description);
    if (category == 'Other' || category == 'Transfer') {
      final rawCategory = TransactionCategorizer.categorize(rawNarration);
      if (category == 'Other' && rawCategory != 'Other') {
        category = rawCategory;
      } else if (category == 'Transfer' &&
          rawCategory != 'Other' &&
          rawCategory != 'Transfer') {
        category = rawCategory;
      }
    }
    return category;
  }

  /// Categorize transaction based on description
  static String _categorize(String desc, double amount) {
    return TransactionCategorizer.categorize(desc);
  }

  /// Remove duplicate transactions
  static List<ParsedTransaction> _deduplicateTransactions(
    List<ParsedTransaction> transactions,
  ) {
    final seen = <String>{};
    final unique = <ParsedTransaction>[];

    for (final tx in transactions) {
      final descPrefix = tx.description.length > 40
          ? tx.description.substring(0, 40)
          : tx.description;
      final key = '${tx.date}_${tx.amount}_$descPrefix';
      if (!seen.contains(key)) {
        seen.add(key);
        unique.add(tx);
      }
    }

    unique.sort((a, b) => a.date.compareTo(b.date));

    return unique;
  }
}
