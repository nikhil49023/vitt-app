import '../services/ocr_privacy_service.dart';
import '../services/consent_service.dart';
import '../services/native_pdf_parser.dart' show PdfPasswordRequiredException;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:vitt_app/core/widgets/vitt_animate.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/sovereign_theme.dart';
import '../../main.dart' show dataService;
import '../services/vision_ocr_service.dart' show visionOcrService;

/// Dialog for importing transactions from PDF/Image files
/// - PDF icon: For structured bank statements (HDFC, SBI, ICICI, Axis)
/// - Image icon: For receipts, handwritten notes, scanned documents
class ImportTransactionsDialog extends StatefulWidget {
  final String userId;

  const ImportTransactionsDialog({
    super.key,
    required this.userId,
  });

  @override
  State<ImportTransactionsDialog> createState() =>
      _ImportTransactionsDialogState();
}

class _ImportTransactionsDialogState extends State<ImportTransactionsDialog> {
  bool _isLoading = false;
  bool _isSaving = false; // Prevent double-tap on save
  String? _fileName;
  Uint8List? _fileBytes;
  String _importType = ''; // 'pdf' or 'image'
  List<Map<String, dynamic>> _extractedTransactions = [];
  String? _error;
  bool _showPreview = false;
  String? _bankDetected;
  final Set<int> _excluded = {}; // row indexes the user unticked
  int _skippedRows = 0;

  Future<void> _pickPdf() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        withData: true,
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.bytes != null) {
          if (file.bytes!.length > 15 * 1024 * 1024) {
            setState(() {
              _error =
                  'PDF file exceeds 15 MB size limit. Please upload a smaller bank statement (up to 50 pages / 15 MB).';
              _isLoading = false;
            });
            return;
          }
          setState(() {
            _fileName = file.name;
            _fileBytes = file.bytes;
            _importType = 'pdf';
            _error = null;
          });
          await _extractFromPdf();
        }
      }
    } catch (e) {
      setState(() {
        _error = 'Failed to pick PDF: $e';
      });
    }
  }

  Future<void> pickImage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
        withData: true,
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.bytes != null) {
          setState(() {
            _fileName = file.name;
            _fileBytes = file.bytes;
            _importType = 'image';
            _error = null;
          });
          await _extractFromImage();
        }
      }
    } catch (e) {
      setState(() {
        _error = 'Failed to pick image: $e';
      });
    }
  }

  Future<void> _extractFromPdf() async {
    if (_fileBytes == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Save PDF to temp file
      final tempDir = await getTemporaryDirectory();
      final tempPath =
          '${tempDir.path}/statement_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final tempFile = File(tempPath);
      await tempFile.writeAsBytes(_fileBytes!);


      // Use local parser flow via DataService; ask for the password when the
      // statement is encrypted (most bank statements are).
      var transactions = <dynamic>[];
      String? password;
      for (var attempt = 0; ; attempt++) {
        try {
          transactions = await dataService.scanBankStatement(
            tempPath,
            password: password,
          );
          break;
        } on PdfPasswordRequiredException catch (e) {
          if (!mounted || attempt >= 3) {
            throw Exception('Could not unlock this PDF.');
          }
          password = await _askPassword(wrong: e.wrongPassword);
          if (password == null) {
            try {
              await tempFile.delete();
            } catch (_) {}
            if (mounted) setState(() => _isLoading = false);
            return;
          }
        }
      }
      _skippedRows = dataService.lastScanSkippedRows;

      List<Map<String, dynamic>> transactionMaps = [];
      if (transactions.isNotEmpty) {
        transactionMaps = transactions
            .map(
              (tx) => {
                'date': tx.date.toIso8601String().substring(0, 10),
                'description': tx.description,
                'amount': tx.amount,
                'type': tx.type,
                'category': tx.category,
                'merchant': tx.merchant,
              },
            )
            .toList()
            .cast<Map<String, dynamic>>();
      }

      // Clean up temp file
      try {
        await tempFile.delete();
      } catch (e) {
        debugPrint('[ImportDialog] Temp file cleanup failed: $e');
      }

      if (transactionMaps.isNotEmpty) {
        setState(() {
          _bankDetected = _detectBank(_fileName);
          _extractedTransactions = transactionMaps;
          _excluded.clear();
          _showPreview = true;
          _isLoading = false;
        });
        debugPrint(
          '[ImportDialog] Found ${transactionMaps.length} transactions',
        );
      } else {
        throw Exception(
          'No transactions found. Ensure the PDF has selectable text with dates and amounts.',
        );
      }

      if (_extractedTransactions.isEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No transactions found in the PDF. Try a different bank statement.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      setState(() {
        _error = 'Failed to extract from PDF: $e';
        _isLoading = false;
      });
    }
  }

  Future<String?> _askPassword({required bool wrong}) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Password protected PDF'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Statement password',
            helperText: 'Often your date of birth or card/account digits. '
                'It is only used on this device.',
            errorText: wrong ? 'That password did not work.' : null,
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
  }

  double _amountOf(Map<String, dynamic> t) => t['amount'] is num
      ? (t['amount'] as num).toDouble()
      : double.tryParse(t['amount'].toString()) ?? 0;

  List<Map<String, dynamic>> get _selectedRows => [
    for (var i = 0; i < _extractedTransactions.length; i++)
      if (!_excluded.contains(i)) _extractedTransactions[i],
  ];

  String _reviewSummary() {
    var debit = 0.0, credit = 0.0;
    for (final t in _selectedRows) {
      if (t['type'] == 'income') {
        credit += _amountOf(t);
      } else {
        debit += _amountOf(t);
      }
    }
    final skipped = _skippedRows > 0
        ? ' · $_skippedRows unreadable row(s) skipped'
        : '';
    return '${_selectedRows.length} of ${_extractedTransactions.length} selected · '
        'Out ₹${debit.toStringAsFixed(0)} · In ₹${credit.toStringAsFixed(0)}$skipped\n'
        'Check the totals against your statement. Tap a row to leave it out.';
  }

  Future<void> _extractFromImage() async {
    if (!await ConsentService().isCurrent('ocr_diagnostics')) {
      if (!mounted || !await OcrPrivacyService.request(context)) return;
    }
    if (!mounted) return;
    if (_fileBytes == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    File? tempFile;
    try {
      final tempDir = await getTemporaryDirectory();
      final ext = _fileName?.split('.').last ?? 'jpg';
      tempFile = File(
        '${tempDir.path}/scan_${DateTime.now().millisecondsSinceEpoch}.$ext',
      );
      await tempFile.writeAsBytes(_fileBytes!);

      // Consented local OCR and local structuring; no cloud vision.
      final transactions = await visionOcrService.extractTransactionsFromImage(
        tempFile.path,
      );

      setState(() {
        if (transactions.isNotEmpty) {
          _extractedTransactions = transactions;
          _showPreview = true;
          _bankDetected = _detectBank(_fileName);
        } else {
          _error =
              'Could not extract transactions from this image.\n'
              'Try a clearer photo or import as PDF instead.\n'
              'Tip: Set a Gemini API key in Settings for best results.';
          _showPreview = false;
        }
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Failed to extract from image: $e';
        _isLoading = false;
      });
    } finally {
      try {
        await tempFile?.delete();
      } catch (e) {
        debugPrint('[ImportDialog] Temp file cleanup failed: $e');
      }
    }
  }

  void _resetState() {
    setState(() {
      _fileName = null;
      _fileBytes = null;
      _importType = '';
      _extractedTransactions = [];
      _showPreview = false;
      _bankDetected = null;
      _error = null;
    });
  }

  /// Detect bank/source from filename
  String _detectBank(String? filename) {
    if (filename == null) return 'Statement';
    final lower = filename.toLowerCase();

    if (lower.contains('phonepe')) return 'PhonePe';
    if (lower.contains('gpay') || lower.contains('googlepay')) {
      return 'Google Pay';
    }
    if (lower.contains('paytm')) return 'Paytm';
    if (lower.contains('hdfc')) return 'HDFC Bank';
    if (lower.contains('sbi')) return 'SBI';
    if (lower.contains('icici')) return 'ICICI Bank';
    if (lower.contains('axis')) return 'Axis Bank';
    if (lower.contains('kotak')) return 'Kotak Bank';
    if (lower.contains('upi')) return 'UPI History';

    return 'Statement';
  }

  Widget _buildTipRow(ThemeData theme, IconData icon, String text) {
    return Row(
      children: [
        Icon(
          icon,
          size: 14,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final textPrimary = SovereignTheme.getTextPrimary(context);
    final textSecondary = SovereignTheme.getTextSecondary(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    return Dialog(
      backgroundColor: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: borderCol, width: 0.9),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 700),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark
                          ? SovereignTheme.darkForestMist
                          : SovereignTheme.forestMist,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.document_scanner_rounded,
                      color: accentCol,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Import Transactions',
                          style: SovereignTheme.displaySerif(
                            fontSize: 19,
                            context: context,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Local & Private · Zero Cloud Upload',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            color: textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_showPreview)
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded),
                      color: textSecondary,
                      onPressed: _resetState,
                      tooltip: 'Start over',
                    ),
                ],
              ).vittAnimate(context).fadeIn(),
              const SizedBox(height: 20),

              // Scrollable content area
              Expanded(
                child: _showPreview
                    ? (_extractedTransactions.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.search_off_rounded,
                                    size: 56,
                                    color: textSecondary.withValues(alpha: 0.4),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    'No transactions found',
                                    style: SovereignTheme.displaySerif(
                                      fontSize: 16,
                                      context: context,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Try a different statement or clear digital PDF',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12,
                                      color: textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Status Banner with Detected Bank & Transaction Count Chips
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? SovereignTheme.darkSurfaceRaised
                                        : SovereignTheme.parchment,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: borderCol,
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      if (_bankDetected != null) ...[
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isDark
                                                ? SovereignTheme.darkForestMist
                                                : SovereignTheme.forestMist,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: isDark
                                                  ? SovereignTheme.sageGreen
                                                        .withValues(alpha: 0.3)
                                                  : SovereignTheme.sageGreen
                                                        .withValues(alpha: 0.2),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.account_balance_rounded,
                                                size: 13,
                                                color: isDark
                                                    ? SovereignTheme.darkEmerald
                                                    : SovereignTheme.deepForest,
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                _bankDetected!.toUpperCase(),
                                                style:
                                                    GoogleFonts.plusJakartaSans(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: isDark
                                                          ? SovereignTheme
                                                                .darkEmerald
                                                          : SovereignTheme
                                                                .deepForest,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                      ],
                                      Expanded(
                                        child: Text(
                                          _reviewSummary(),
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: textPrimary,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Expanded(
                                  child: ListView.builder(
                                    itemCount: _extractedTransactions.length,
                                    itemBuilder: (context, index) {
                                      final t = _extractedTransactions[index];
                                      final isIncome = t['type'] == 'income';
                                      final amount = t['amount'] is num
                                          ? (t['amount'] as num).toDouble()
                                          : double.tryParse(
                                                  t['amount'].toString(),
                                                ) ??
                                                0;

                                      final tileBody = Container(
                                        margin: const EdgeInsets.only(
                                          bottom: 10,
                                        ),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? SovereignTheme.darkSurfaceRaised
                                              : Colors.white,
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: borderCol,
                                            width: 0.8,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.all(8),
                                              decoration: BoxDecoration(
                                                color: isIncome
                                                    ? (isDark
                                                          ? SovereignTheme
                                                                .darkForestMist
                                                          : SovereignTheme
                                                                .forestMist)
                                                    : (isDark
                                                          ? SovereignTheme
                                                                .darkTerracottaWash
                                                          : SovereignTheme
                                                                .terracottaWash),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Icon(
                                                isIncome
                                                    ? Icons.arrow_upward_rounded
                                                    : Icons
                                                          .arrow_downward_rounded,
                                                color: isIncome
                                                    ? SovereignTheme.sageGreen
                                                    : SovereignTheme.terracotta,
                                                size: 16,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    t['merchant'] ??
                                                        t['description'] ??
                                                        'Transaction',
                                                    style:
                                                        GoogleFonts.plusJakartaSans(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: textPrimary,
                                                        ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Row(
                                                    children: [
                                                      Text(
                                                        t['date'] ?? 'No date',
                                                        style:
                                                            GoogleFonts.plusJakartaSans(
                                                              fontSize: 11,
                                                              color:
                                                                  textSecondary,
                                                            ),
                                                      ),
                                                      if (t['category'] !=
                                                          null) ...[
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Container(
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                                horizontal: 7,
                                                                vertical: 2,
                                                              ),
                                                          decoration: BoxDecoration(
                                                            color: isDark
                                                                ? SovereignTheme
                                                                      .darkForestMist
                                                                : const Color(
                                                                    0xFFF1F5F2,
                                                                  ),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  6,
                                                                ),
                                                            border: Border.all(
                                                              color: borderCol
                                                                  .withValues(
                                                                    alpha: 0.5,
                                                                  ),
                                                            ),
                                                          ),
                                                          child: Text(
                                                            t['category'],
                                                            style: GoogleFonts.plusJakartaSans(
                                                              fontSize: 10,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w500,
                                                              color:
                                                                  textSecondary,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              '${isIncome ? '+' : '-'}₹${amount.toStringAsFixed(0)}',
                                              style: GoogleFonts.jetBrainsMono(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: isIncome
                                                    ? SovereignTheme.sageGreen
                                                    : SovereignTheme.terracotta,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );

                                      final tile = Opacity(
                                        opacity: _excluded.contains(index)
                                            ? 0.4
                                            : 1,
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () => setState(() {
                                            if (!_excluded.remove(index)) {
                                              _excluded.add(index);
                                            }
                                          }),
                                          child: tileBody,
                                        ),
                                      );

                                      if (index < 8) {
                                        return tile
                                            .vittAnimate(context)
                                            .fadeIn(delay: (40 * index).ms);
                                      }
                                      return tile;
                                    },
                                  ),
                                ),
                              ],
                            ))
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Choose import source:',
                              style: SovereignTheme.displaySerif(
                                fontSize: 15,
                                context: context,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: _ImportOptionCard(
                                    icon: Icons.picture_as_pdf_rounded,
                                    iconColor: SovereignTheme.terracotta,
                                    title: 'Bank Statement',
                                    subtitle:
                                        'Digital PDF from HDFC, SBI, ICICI, Axis, Paytm, GPay',
                                    isLoading:
                                        _isLoading && _importType == 'pdf',
                                    isSelected:
                                        _importType == 'pdf' &&
                                        _fileName != null,
                                    onTap: () {
                                      if (!_isLoading) _pickPdf();
                                    },
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: _ImportOptionCard(
                                    icon: Icons.receipt_long_rounded,
                                    iconColor: isDark
                                        ? SovereignTheme.darkEmerald
                                        : SovereignTheme.deepForest,
                                    title: 'Bill Receipt',
                                    subtitle:
                                        'Scan receipt or screenshot with on-device OCR',
                                    isLoading:
                                        _isLoading && _importType == 'image',
                                    isSelected:
                                        _importType == 'image' &&
                                        _fileName != null,
                                    onTap: () {
                                      if (!_isLoading) _extractFromImage();
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            // Quick tip card
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? SovereignTheme.darkSurfaceRaised
                                    : SovereignTheme.parchment,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: borderCol,
                                  width: 0.8,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.lightbulb_outline_rounded,
                                        size: 16,
                                        color: isDark
                                            ? SovereignTheme.ochreAmber
                                            : const Color(0xFFB45309),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Pro-Tip for Best Results',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  _buildTipRow(
                                    theme,
                                    Icons.check_circle_outline_rounded,
                                    'Direct digital PDFs downloaded from banking apps work instantly.',
                                  ),
                                  const SizedBox(height: 4),
                                  _buildTipRow(
                                    theme,
                                    Icons.shield_outlined,
                                    '100% on-device parsing. Your financial files never leave your phone.',
                                  ),
                                ],
                              ),
                            ),
                            if (_fileName != null) ...[
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? SovereignTheme.darkForestMist
                                      : SovereignTheme.forestMist,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isDark
                                        ? SovereignTheme.sageGreen.withValues(
                                            alpha: 0.3,
                                          )
                                        : SovereignTheme.sageGreen.withValues(
                                            alpha: 0.2,
                                          ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      _importType == 'pdf'
                                          ? Icons.picture_as_pdf_rounded
                                          : Icons.image_rounded,
                                      color: accentCol,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _fileName!,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: textPrimary,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            _isLoading
                                                ? 'Parsing transactions...'
                                                : 'Ready to extract',
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 11,
                                              color: textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (_isLoading)
                                      SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: accentCol,
                                        ),
                                      ),
                                  ],
                                ),
                              ).vittAnimate(context).fadeIn(),
                            ],
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? SovereignTheme.darkTerracottaWash
                                      : SovereignTheme.terracottaWash,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: SovereignTheme.terracotta.withValues(
                                      alpha: 0.3,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.error_outline_rounded,
                                      color: SovereignTheme.terracotta,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        _error!,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11.5,
                                          color: SovereignTheme.terracotta,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
              ),

              const SizedBox(height: 20),

              // Action buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: borderCol),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                    ),
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(
                      'Cancel',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (_showPreview && _extractedTransactions.isNotEmpty)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accentCol,
                        foregroundColor: isDark
                            ? SovereignTheme.darkObsidian
                            : Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      onPressed: () async {
                        if (_isSaving || _isLoading || _selectedRows.isEmpty) {
                          return;
                        }
                        setState(() {
                          _isSaving = true;
                          _isLoading = true;
                        });

                        final nav = Navigator.of(context);
                        final scaffold = ScaffoldMessenger.of(context);

                        var savedCount = 0;
                        var skippedCount = 0;
                        try {
                          final result = await dataService
                              .importTransactionsBatch(_selectedRows);
                          savedCount = result.saved;
                          skippedCount = result.duplicates;
                        } catch (e) {
                          debugPrint('Import batch failed: $e');
                          scaffold.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Import failed and nothing was saved. Please try again.',
                              ),
                            ),
                          );
                          if (mounted) {
                            setState(() {
                              _isSaving = false;
                              _isLoading = false;
                            });
                          }
                          return;
                        }

                        nav.pop(true);

                        final msg = skippedCount > 0
                            ? 'Saved $savedCount transaction(s) · $skippedCount duplicate(s) skipped'
                            : 'Saved $savedCount transaction(s) successfully';

                        scaffold.showSnackBar(
                          SnackBar(
                            content: Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    msg,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            backgroundColor: SovereignTheme.deepForest,
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            duration: const Duration(seconds: 3),
                          ),
                        );
                      },
                      icon: _isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 18,
                            ),
                      label: Text(
                        _isLoading
                            ? 'Saving...'
                            : 'Save (${_selectedRows.length})',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Card widget for import option selection
class _ImportOptionCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool isLoading;
  final bool isSelected;
  final VoidCallback? onTap;

  const _ImportOptionCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.isLoading = false,
    this.isSelected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final textPrimary = SovereignTheme.getTextPrimary(context);
    final textSecondary = SovereignTheme.getTextSecondary(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark
                      ? SovereignTheme.darkForestMist
                      : SovereignTheme.forestMist)
                : (isDark ? SovereignTheme.darkSurfaceRaised : cardBg),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? accentCol : borderCol,
              width: isSelected ? 1.8 : 0.8,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: accentCol.withValues(alpha: 0.15),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              isLoading
                  ? SizedBox(
                      width: 44,
                      height: 44,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: accentCol,
                      ),
                    )
                  : Container(
                      width: 52,
                      height: 52,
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
                        icon,
                        size: 26,
                        color: isDark
                            ? SovereignTheme.darkEmerald
                            : SovereignTheme.deepForest,
                      ),
                    ),
              const SizedBox(height: 12),
              Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  color: textSecondary,
                  height: 1.3,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
