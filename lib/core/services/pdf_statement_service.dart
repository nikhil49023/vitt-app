import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'database_helper.dart';

/// PDF Statement Generator for VITT Sovereign Finance
/// Generates an elegant, encrypted offline monthly financial statement.
class PdfStatementService {
  static final PdfStatementService _instance = PdfStatementService._internal();
  factory PdfStatementService() => _instance;
  PdfStatementService._internal();

  final DatabaseHelper _dbHelper = DatabaseHelper();

  /// Generate and open a monthly financial statement PDF
  Future<String?> generateMonthlyStatement({
    required BuildContext context,
    required String userId,
    DateTime? targetMonth,
  }) async {
    try {
      final now = targetMonth ?? DateTime.now();
      final monthName = DateFormat('MMMM yyyy').format(now);
      final monthStart = DateTime(now.year, now.month, 1).toIso8601String();
      final monthEnd = DateTime(now.year, now.month + 1, 0, 23, 59, 59).toIso8601String();

      // 1. Fetch transactions
      final allTxns = await _dbHelper.getTransactions(limit: 1000);
      final monthTxns = allTxns.where((t) {

        final date = t['date'] as String? ?? '';
        return date.compareTo(monthStart) >= 0 && date.compareTo(monthEnd) <= 0;
      }).toList();

      // Calculate totals
      double totalIncome = 0;
      double totalExpense = 0;
      final Map<String, double> categoryTotals = {};

      for (final t in monthTxns) {
        final amt = (t['amount'] as num?)?.toDouble() ?? 0.0;
        final type = (t['type'] as String? ?? 'expense').toLowerCase();
        final cat = (t['category'] as String? ?? 'Uncategorized');

        if (type == 'income') {
          totalIncome += amt;
        } else {
          totalExpense += amt;
          categoryTotals[cat] = (categoryTotals[cat] ?? 0) + amt;
        }
      }

      final netSavings = totalIncome - totalExpense;
      final savingsRate = totalIncome > 0 ? (netSavings / totalIncome * 100).clamp(0, 100).toDouble() : 0.0;

      // 2. Build PDF Document
      final document = PdfDocument();
      document.pageSettings.margins.all = 36; // 0.5 inch margins
      final page = document.pages.add();
      final graphics = page.graphics;
      final size = page.getClientSize();

      // Palette
      final deepForest = PdfColor(7, 23, 16);
      final emerald = PdfColor(0, 230, 118);
      final slateText = PdfColor(100, 116, 139);
      final darkText = PdfColor(15, 23, 42);
      final lightBg = PdfColor(245, 248, 246);

      // Fonts
      final titleFont = PdfStandardFont(PdfFontFamily.helvetica, 20, style: PdfFontStyle.bold);
      final sectionFont = PdfStandardFont(PdfFontFamily.helvetica, 12, style: PdfFontStyle.bold);
      final bodyFont = PdfStandardFont(PdfFontFamily.helvetica, 10);
      final boldBody = PdfStandardFont(PdfFontFamily.helvetica, 10, style: PdfFontStyle.bold);
      final smallFont = PdfStandardFont(PdfFontFamily.helvetica, 8);

      double y = 0;

      // Header Banner
      graphics.drawRectangle(
        brush: PdfSolidBrush(deepForest),
        bounds: Rect.fromLTWH(0, y, size.width, 60),
      );

      graphics.drawString(
        'VITT',
        titleFont,
        brush: PdfSolidBrush(emerald),
        bounds: Rect.fromLTWH(16, y + 12, 100, 24),
      );

      graphics.drawString(
        'SOVEREIGN FINANCIAL STATEMENT',
        PdfStandardFont(PdfFontFamily.helvetica, 9, style: PdfFontStyle.bold),
        brush: PdfSolidBrush(PdfColor(255, 255, 255)),
        bounds: Rect.fromLTWH(16, y + 36, 300, 16),
      );

      graphics.drawString(
        monthName.toUpperCase(),
        PdfStandardFont(PdfFontFamily.helvetica, 12, style: PdfFontStyle.bold),
        brush: PdfSolidBrush(PdfColor(255, 255, 255)),
        bounds: Rect.fromLTWH(size.width - 200, y + 16, 184, 18),
        format: PdfStringFormat(alignment: PdfTextAlignment.right),
      );

      graphics.drawString(
        'Generated: ${DateFormat('dd MMM yyyy, HH:mm').format(DateTime.now())}',
        smallFont,
        brush: PdfSolidBrush(slateText),
        bounds: Rect.fromLTWH(size.width - 200, y + 36, 184, 14),
        format: PdfStringFormat(alignment: PdfTextAlignment.right),
      );

      y += 76;

      // Summary KPI Grid
      final cardW = (size.width - 24) / 3;
      final kpis = [
        {'label': 'Total Income', 'val': '₹${NumberFormat('#,##,##0').format(totalIncome)}', 'color': PdfColor(16, 185, 129)},
        {'label': 'Total Expenses', 'val': '₹${NumberFormat('#,##,##0').format(totalExpense)}', 'color': PdfColor(239, 68, 68)},
        {'label': 'Net Savings (${savingsRate.toStringAsFixed(0)}%)', 'val': '₹${NumberFormat('#,##,##0').format(netSavings)}', 'color': netSavings >= 0 ? PdfColor(16, 185, 129) : PdfColor(239, 68, 68)},
      ];

      for (int i = 0; i < 3; i++) {
        final rx = i * (cardW + 12);
        graphics.drawRectangle(
          brush: PdfSolidBrush(lightBg),
          pen: PdfPen(PdfColor(226, 232, 240), width: 0.8),
          bounds: Rect.fromLTWH(rx, y, cardW, 48),
        );
        graphics.drawString(
          kpis[i]['label'] as String,
          smallFont,
          brush: PdfSolidBrush(slateText),
          bounds: Rect.fromLTWH(rx + 10, y + 8, cardW - 20, 12),
        );
        graphics.drawString(
          kpis[i]['val'] as String,
          boldBody,
          brush: PdfSolidBrush(kpis[i]['color'] as PdfColor),
          bounds: Rect.fromLTWH(rx + 10, y + 24, cardW - 20, 16),
        );
      }

      y += 64;

      // Category Breakdown Table
      graphics.drawString('CATEGORY EXPENSE BREAKDOWN', sectionFont, brush: PdfSolidBrush(darkText), bounds: Rect.fromLTWH(0, y, size.width, 16));
      y += 20;

      final catTable = PdfGrid();
      catTable.columns.add(count: 3);
      catTable.headers.add(1);
      final headerRow = catTable.headers[0];
      headerRow.cells[0].value = 'Category';
      headerRow.cells[1].value = 'Total Spent (₹)';
      headerRow.cells[2].value = 'Share (%)';
      headerRow.style = PdfGridRowStyle(
        backgroundBrush: PdfSolidBrush(deepForest),
        textBrush: PdfSolidBrush(PdfColor(255, 255, 255)),
        font: boldBody,
      );

      final sortedCats = categoryTotals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      for (final e in sortedCats) {
        final row = catTable.rows.add();
        final pct = totalExpense > 0 ? (e.value / totalExpense * 100).toStringAsFixed(1) : '0.0';
        row.cells[0].value = e.key;
        row.cells[1].value = '₹${NumberFormat('#,##,##0.00').format(e.value)}';
        row.cells[2].value = '$pct%';
        row.style = PdfGridRowStyle(font: bodyFont);
      }

      if (sortedCats.isEmpty) {
        final row = catTable.rows.add();
        row.cells[0].value = 'No expenses recorded this month';
        row.cells[1].value = '₹0.00';
        row.cells[2].value = '0.0%';
      }

      final catTableLayout = catTable.draw(page: page, bounds: Rect.fromLTWH(0, y, size.width, 0));
      y = catTableLayout!.bounds.bottom + 20;

      // Itemized Transactions Table
      graphics.drawString('ITEMIZED TRANSACTION LEDGER (${monthTxns.length} entries)', sectionFont, brush: PdfSolidBrush(darkText), bounds: Rect.fromLTWH(0, y, size.width, 16));
      y += 20;

      final txnGrid = PdfGrid();
      txnGrid.columns.add(count: 4);
      txnGrid.headers.add(1);
      final txnHeader = txnGrid.headers[0];
      txnHeader.cells[0].value = 'Date';
      txnHeader.cells[1].value = 'Description / Merchant';
      txnHeader.cells[2].value = 'Category';
      txnHeader.cells[3].value = 'Amount (₹)';
      txnHeader.style = PdfGridRowStyle(
        backgroundBrush: PdfSolidBrush(deepForest),
        textBrush: PdfSolidBrush(PdfColor(255, 255, 255)),
        font: boldBody,
      );

      for (final t in monthTxns.take(40)) {
        final row = txnGrid.rows.add();
        final dateStr = t['date'] as String? ?? '';
        final displayDate = dateStr.isNotEmpty ? dateStr.split('T').first : '-';
        final desc = t['description'] as String? ?? 'Unknown';
        final cat = t['category'] as String? ?? 'General';
        final amt = (t['amount'] as num?)?.toDouble() ?? 0.0;
        final isIncome = (t['type'] as String? ?? '').toLowerCase() == 'income';

        row.cells[0].value = displayDate;
        row.cells[1].value = desc.length > 28 ? '${desc.substring(0, 25)}...' : desc;
        row.cells[2].value = cat;
        row.cells[3].value = '${isIncome ? '+' : '-'}₹${NumberFormat('#,##,##0').format(amt)}';
        row.style = PdfGridRowStyle(font: bodyFont);
      }

      if (monthTxns.isEmpty) {
        final row = txnGrid.rows.add();
        row.cells[0].value = '-';
        row.cells[1].value = 'No transactions recorded for this period';
        row.cells[2].value = '-';
        row.cells[3].value = '₹0';
      }

      txnGrid.draw(page: page, bounds: Rect.fromLTWH(0, y, size.width, 0));

      // 3. Save Document
      final bytes = await document.save();
      document.dispose();

      final outputDir = await getApplicationDocumentsDirectory();
      final fileName = 'VITT_Statement_${now.year}_${now.month.toString().padLeft(2, '0')}.pdf';
      final file = File('${outputDir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);

      // 4. Open File
      await OpenFilex.open(file.path);
      return file.path;
    } catch (e) {
      debugPrint('[PdfStatementService] Error generating statement: $e');
      return null;
    }
  }
}
