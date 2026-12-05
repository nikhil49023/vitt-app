import '../../core/services/financial_calculator.dart';
import '../../core/widgets/vitt_design.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/services/interaction_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../core/theme/sovereign_theme.dart';
import '../../core/widgets/import_dialog.dart';
import '../../core/widgets/interactive_haptic_widgets.dart';
import '../../core/services/database_helper.dart';
import '../../main.dart' show authService;

/// Time sections available for deep financial analysis
enum TimeHorizon {
  thisMonth('This Month', '1M'),
  lastMonth('Last Month', 'Prev M'),
  threeMonths('3 Months', '3M'),
  sixMonths('6 Months', '6M'),
  oneYear('1 Year', '1Y'),
  allTime('All Time', 'All'),
  custom('Custom', 'Custom 📅');

  final String label;
  final String shortLabel;
  const TimeHorizon(this.label, this.shortLabel);
}

class SovereignAnalyticsScreen extends StatefulWidget {
  const SovereignAnalyticsScreen({super.key});

  @override
  State<SovereignAnalyticsScreen> createState() =>
      _SovereignAnalyticsScreenState();
}

class _SovereignAnalyticsScreenState extends State<SovereignAnalyticsScreen>
    with SingleTickerProviderStateMixin {
  TimeHorizon _selectedHorizon = TimeHorizon.thisMonth;
  DateTimeRange? _customDateRange;

  double _totalIncome = 0.0;
  double _totalExpenses = 0.0;
  int _transactionCount = 0;
  List<Map<String, dynamic>> _categoryData = [];
  List<Map<String, dynamic>> _monthlyTrends = [];
  List<Map<String, dynamic>> _topMerchants = [];
  bool _isLoading = true;

  late AnimationController _animController;
  bool _hasRevealedCharts = false;
  late Animation<double> _animation;

  static const List<Color> _categoryPalette = [
    SovereignTheme.deepForest,
    SovereignTheme.terracotta,
    SovereignTheme.ochreAmber,
    SovereignTheme.sageGreen,
    Color(0xFF7B4F3A),
    Color(0xFF4A7A5E),
    Color(0xFFB06A2C),
    Color(0xFF5A7080),
    Color(0xFF8C5A5A),
    Color(0xFF3D6B58),
  ];

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: AppMotion.reveal,
    );
    _animation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) _animController.value = 1;
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  DateTimeRange _computeActiveRange() {
    final now = DateTime.now();
    switch (_selectedHorizon) {
      case TimeHorizon.thisMonth:
        return DateTimeRange(
          start: DateTime(now.year, now.month, 1),
          end: DateTime(now.year, now.month, now.day, 23, 59, 59),
        );
      case TimeHorizon.lastMonth:
        final lastDayPrevMonth = DateTime(now.year, now.month, 0);
        final firstDayPrevMonth = DateTime(
          lastDayPrevMonth.year,
          lastDayPrevMonth.month,
          1,
        );
        return DateTimeRange(
          start: firstDayPrevMonth,
          end: DateTime(
            lastDayPrevMonth.year,
            lastDayPrevMonth.month,
            lastDayPrevMonth.day,
            23,
            59,
            59,
          ),
        );
      case TimeHorizon.threeMonths:
        return DateTimeRange(
          start: now.subtract(const Duration(days: 90)),
          end: now,
        );
      case TimeHorizon.sixMonths:
        return DateTimeRange(
          start: now.subtract(const Duration(days: 180)),
          end: now,
        );
      case TimeHorizon.oneYear:
        return DateTimeRange(
          start: now.subtract(const Duration(days: 365)),
          end: now,
        );
      case TimeHorizon.allTime:
        return DateTimeRange(
          start: DateTime(2000, 1, 1),
          end: now,
        );
      case TimeHorizon.custom:
        return _customDateRange ??
            DateTimeRange(
              start: now.subtract(const Duration(days: 30)),
              end: now,
            );
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final db = DatabaseHelper();
      final range = _computeActiveRange();
      final isAllTime = _selectedHorizon == TimeHorizon.allTime;

      final startDateStr = isAllTime
          ? null
          : DateFormat('yyyy-MM-dd').format(range.start);
      final endDateStr = isAllTime
          ? null
          : DateFormat('yyyy-MM-dd').format(range.end);

      final rows = await db.getTransactions(
        limit: 5000,
        startDate: startDateStr,
        endDate: endDateStr,
      );

      double inc = 0.0;
      double exp = 0.0;
      final Map<String, double> catTotals = {};
      final Map<String, Map<String, dynamic>> merchantTotals = {};
      final Map<String, Map<String, double>> monthlyMap = {};

      for (final r in rows) {
        final amt = (r['amount'] as num?)?.toDouble() ?? 0.0;
        final type = (r['type']?.toString() ?? 'expense').toLowerCase();
        final cat = r['category']?.toString() ?? 'Other';
        final rawDate = r['date']?.toString() ?? '';
        final merchant =
            (r['merchant']?.toString() ??
                    r['description']?.toString() ??
                    'Other')
                .trim();

        // Month key for monthly trends (e.g. '2026-06')
        String monthKey = '';
        if (rawDate.length >= 7) {
          monthKey = rawDate.substring(0, 7);
        }

        if (type == 'income' || type == 'credit' || type == 'deposit') {
          inc += amt;
          if (monthKey.isNotEmpty) {
            monthlyMap.putIfAbsent(
              monthKey,
              () => {'income': 0.0, 'expense': 0.0},
            );
            monthlyMap[monthKey]!['income'] =
                (monthlyMap[monthKey]!['income'] ?? 0.0) + amt;
          }
        } else {
          exp += amt;
          catTotals[cat] = (catTotals[cat] ?? 0.0) + amt;

          if (merchant.isNotEmpty) {
            merchantTotals.putIfAbsent(
              merchant,
              () => {'name': merchant, 'amount': 0.0, 'count': 0},
            );
            merchantTotals[merchant]!['amount'] =
                (merchantTotals[merchant]!['amount'] as double) + amt;
            merchantTotals[merchant]!['count'] =
                (merchantTotals[merchant]!['count'] as int) + 1;
          }

          if (monthKey.isNotEmpty) {
            monthlyMap.putIfAbsent(
              monthKey,
              () => {'income': 0.0, 'expense': 0.0},
            );
            monthlyMap[monthKey]!['expense'] =
                (monthlyMap[monthKey]!['expense'] ?? 0.0) + amt;
          }
        }
      }

      // Format category distribution
      final List<Map<String, dynamic>> cats = [];
      if (exp > 0) {
        catTotals.forEach((cat, amt) {
          cats.add({
            'name': cat,
            'amount': amt.toStringAsFixed(0),
            'pct': (amt / exp).clamp(0.0, 1.0),
            'raw': amt,
          });
        });
        cats.sort((a, b) => (b['pct'] as double).compareTo(a['pct'] as double));
      }

      // Format top merchants
      final List<Map<String, dynamic>> merchants = merchantTotals.values
          .toList();
      merchants.sort(
        (a, b) => (b['amount'] as double).compareTo(a['amount'] as double),
      );

      // Format monthly trends sorted chronologically
      final sortedMonthKeys = monthlyMap.keys.toList()..sort();
      final List<Map<String, dynamic>> trends = sortedMonthKeys.map((k) {
        DateTime? dt;
        try {
          dt = DateTime.parse('$k-01');
        } catch (_) {}
        final label = dt != null ? DateFormat('MMM yy').format(dt) : k;
        return {
          'key': k,
          'label': label,
          'income': monthlyMap[k]!['income'] ?? 0.0,
          'expense': monthlyMap[k]!['expense'] ?? 0.0,
          'net':
              (monthlyMap[k]!['income'] ?? 0.0) -
              (monthlyMap[k]!['expense'] ?? 0.0),
        };
      }).toList();

      if (mounted) {
        setState(() {
          _totalIncome = inc;
          _totalExpenses = exp;
          _transactionCount = rows.length;
          _categoryData = cats;
          _monthlyTrends = trends;
          _topMerchants = merchants.take(5).toList();
          _isLoading = false;
        });
        if (AppMotion.reduced(context) || _hasRevealedCharts) {
          _animController.value = 1;
        } else {
          _animController.forward(from: 0);
        }
        _hasRevealedCharts = true;
      }
    } catch (e) {
      debugPrint('[SovereignAnalytics] Error loading analytics: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange:
          _customDateRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 30)),
            end: now,
          ),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.fromSeed(
              seedColor: SovereignTheme.deepForest,
              brightness: Theme.of(context).brightness,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _customDateRange = picked;
        _selectedHorizon = TimeHorizon.custom;
      });
      _loadData();
    }
  }

  void _showImportDialog() {
    showDialog(
      context: context,
      builder: (_) =>
          ImportTransactionsDialog(userId: authService.currentUserId),
    ).then((_) => _loadData());
  }

  @override
  Widget build(BuildContext context) {
    final bool hasData =
        _totalIncome > 0 || _totalExpenses > 0 || _categoryData.isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = SovereignTheme.getPageBg(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Insights',
          style: GoogleFonts.lora(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: headingCol,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range_outlined),
            tooltip: 'Custom Date Range',
            onPressed: _pickCustomDateRange,
          ),
          IconButton(
            icon: const Icon(Icons.file_upload_outlined),
            tooltip: 'Import Statements',
            onPressed: _showImportDialog,
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: accentCol))
          : RefreshIndicator(
              onRefresh: _loadData,
              color: accentCol,
              child: ListView(
                padding: const EdgeInsets.only(
                  left: 18,
                  right: 18,
                  top: 8,
                  bottom: 100,
                ),
                children: [
                  const VittPageIntro(
                    eyebrow: 'Read between the numbers',
                    title: 'Every rupee tells a story.',
                    description: 'See the patterns. Find your balance.',
                  ),
                  _buildTimeHorizonSelector(),
                  const SizedBox(height: 12),
                  _buildDateRangeBadge(),
                  const SizedBox(height: 16),
                  _buildHealthScoreCard(hasData),
                  const SizedBox(height: 20),
                  if (!hasData)
                    _buildCleanEmptyState()
                  else ...[
                    _buildIncomeExpenseChart(),
                    const SizedBox(height: 20),
                    if (_monthlyTrends.length > 1) ...[
                      _buildMonthlyCashflowTrendSection(),
                      const SizedBox(height: 20),
                    ],
                    if (_categoryData.isNotEmpty) ...[
                      _buildDonutChartSection(),
                      const SizedBox(height: 20),
                    ],
                    _buildCategorySpending(),
                    if (_topMerchants.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _buildTopMerchantsCard(),
                    ],
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildTimeHorizonSelector() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: TimeHorizon.values.map((horizon) {
          final isSelected = _selectedHorizon == horizon;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final accentCol = isDark
              ? SovereignTheme.darkEmerald
              : SovereignTheme.deepForest;
          final borderCol = SovereignTheme.getBorder(context);

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InteractiveBounce(
              scaleFactor: 0.93,
              onTap: () {
                HapticHelper.selection();
                if (horizon == TimeHorizon.custom) {
                  _pickCustomDateRange();
                } else {
                  setState(() => _selectedHorizon = horizon);
                  _loadData();
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? accentCol.withValues(alpha: 0.15)
                      : SovereignTheme.getCardBg(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected
                        ? accentCol
                        : borderCol.withValues(alpha: 0.6),
                    width: isSelected ? 1.4 : 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      horizon.label,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: isSelected
                            ? accentCol
                            : SovereignTheme.getTextSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDateRangeBadge() {
    final range = _computeActiveRange();
    final secondaryText = SovereignTheme.getTextSecondary(context);

    String dateText;
    if (_selectedHorizon == TimeHorizon.thisMonth) {
      dateText = DateFormat('MMMM yyyy').format(range.start);
    } else if (_selectedHorizon == TimeHorizon.lastMonth) {
      dateText = DateFormat('MMMM yyyy').format(range.start);
    } else if (_selectedHorizon == TimeHorizon.allTime) {
      dateText = 'All Time Financial History';
    } else {
      dateText =
          '${DateFormat('d MMM yyyy').format(range.start)} – ${DateFormat('d MMM yyyy').format(range.end)}';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: SovereignTheme.cardDecoration(context: context),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(Icons.calendar_today_outlined, size: 14, color: secondaryText),
          Text(
            dateText,
            style: SovereignTheme.bodySans(fontSize: 12, context: context),
          ),
          Text(
            '$_transactionCount entries',
            style: SovereignTheme.monoNumeric(
              fontSize: 11,
              color: secondaryText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHealthScoreCard(bool hasData) {
    final double net = _totalIncome - _totalExpenses;
    final double savingsRate = _totalIncome > 0
        ? (((_totalIncome - _totalExpenses) / _totalIncome) * 100).clamp(
            0.0,
            100.0,
          )
        : 0.0;
    final healthScore = hasData
        ? FinancialCalculator.calculateCashFlowScore(
            _totalIncome,
            _totalExpenses,
          )
        : 0;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final secondaryText = SovereignTheme.getTextSecondary(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final scoreColor = !hasData
        ? secondaryText
        : healthScore >= 70
        ? accentCol
        : healthScore >= 40
        ? SovereignTheme.ochreAmber
        : SovereignTheme.terracotta;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol, width: 0.8),
      ),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: _animation,
            builder: (context, _) {
              return SizedBox(
                width: 72,
                height: 72,
                child: CustomPaint(
                  painter: _RadialGaugePainter(
                    progress: hasData
                        ? (healthScore / 100.0) * _animation.value
                        : 0.0,
                    trackColor: borderCol,
                    fillColor: scoreColor,
                    strokeWidth: 7,
                  ),
                  child: Center(
                    child: Text(
                      hasData ? '$healthScore' : '--',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: hasData ? scoreColor : secondaryText,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Cash-flow Score',
                      style: GoogleFonts.lora(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: headingCol,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scoreColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        !hasData
                            ? 'Awaiting records'
                            : healthScore >= 70
                            ? 'Strong'
                            : (healthScore >= 40 ? 'Moderate' : 'Watch Out'),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: scoreColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  hasData
                      ? '${savingsRate.toStringAsFixed(0)}% savings rate · ${net >= 0 ? "+₹${_compactAmount(net)} surplus" : "-₹${_compactAmount(net.abs())} deficit"}\nBased on recorded income and expenses for this period.'
                      : 'Import bank statements or add transactions to compute metrics.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: secondaryText,
                  ),
                ),
                if (hasData) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: AnimatedBuilder(
                      animation: _animation,
                      builder: (context, _) => LinearProgressIndicator(
                        value: (healthScore / 100.0) * _animation.value,
                        minHeight: 4,
                        backgroundColor: borderCol,
                        valueColor: AlwaysStoppedAnimation<Color>(scoreColor),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIncomeExpenseChart() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final secondaryText = SovereignTheme.getTextSecondary(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final net = _totalIncome - _totalExpenses;
    final maxVal = math.max(_totalIncome, _totalExpenses);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Income vs Expenses',
          style: GoogleFonts.lora(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: headingCol,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderCol, width: 0.8),
          ),
          child: Column(
            children: [
              AnimatedBuilder(
                animation: _animation,
                builder: (context, _) => Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _buildBar(
                      label: 'Income',
                      amount: _totalIncome,
                      maxVal: maxVal,
                      color: accentCol,
                      progress: _animation.value,
                      secondaryText: secondaryText,
                    ),
                    const SizedBox(width: 16),
                    _buildBar(
                      label: 'Expenses',
                      amount: _totalExpenses,
                      maxVal: maxVal,
                      color: SovereignTheme.terracotta,
                      progress: _animation.value,
                      secondaryText: secondaryText,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(height: 0.8, color: borderCol),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Net Cashflow',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      color: secondaryText,
                    ),
                  ),
                  Text(
                    '${net >= 0 ? '+' : '-'}₹${net.abs().toStringAsFixed(0)}',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: net >= 0 ? accentCol : SovereignTheme.terracotta,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBar({
    required String label,
    required double amount,
    required double maxVal,
    required Color color,
    required double progress,
    required Color secondaryText,
  }) {
    final ratio = maxVal > 0 ? (amount / maxVal).clamp(0.0, 1.0) : 0.0;
    const barMaxHeight = 110.0;
    final barHeight = (ratio * barMaxHeight * progress).clamp(
      4.0,
      barMaxHeight,
    );

    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            '₹${_compactAmount(amount)}',
            style: GoogleFonts.jetBrainsMono(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            height: barMaxHeight,
            alignment: Alignment.bottomCenter,
            child: Container(
              height: barHeight,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color: secondaryText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthlyCashflowTrendSection() {
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final secondaryText = SovereignTheme.getTextSecondary(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final incColor = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final expColor = SovereignTheme.terracotta;

    double maxMonthVal = 0.0;
    for (final m in _monthlyTrends) {
      maxMonthVal = math.max(
        maxMonthVal,
        math.max(m['income'] as double, m['expense'] as double),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Monthly Cashflow Trend',
              style: GoogleFonts.lora(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: headingCol,
              ),
            ),
            Row(
              children: [
                _buildLegendPill('Income', incColor),
                const SizedBox(width: 8),
                _buildLegendPill('Expense', expColor),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderCol, width: 0.8),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: _monthlyTrends.map((point) {
                final inc = point['income'] as double;
                final exp = point['expense'] as double;
                final label = point['label'] as String;
                final net = point['net'] as double;

                const maxH = 100.0;
                final incH = maxMonthVal > 0
                    ? ((inc / maxMonthVal) * maxH).clamp(4.0, maxH)
                    : 4.0;
                final expH = maxMonthVal > 0
                    ? ((exp / maxMonthVal) * maxH).clamp(4.0, maxH)
                    : 4.0;

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: InteractiveBounce(
                    scaleFactor: 0.94,
                    onTap: () {
                      HapticHelper.light();
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '$label: Income ₹${inc.toStringAsFixed(0)} · Expenses ₹${exp.toStringAsFixed(0)} · Net: ${net >= 0 ? "+" : "-"}₹${net.abs().toStringAsFixed(0)}',
                          ),
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                    child: Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            // Income Bar
                            Container(
                              width: 14,
                              height: incH,
                              decoration: BoxDecoration(
                                color: incColor,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            // Expense Bar
                            Container(
                              width: 14,
                              height: expH,
                              decoration: BoxDecoration(
                                color: expColor,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: secondaryText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${net >= 0 ? '+' : ''}${_compactAmount(net)}',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: net >= 0 ? incColor : expColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLegendPill(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11,
            color: SovereignTheme.getTextSecondary(context),
          ),
        ),
      ],
    );
  }

  Widget _buildDonutChartSection() {
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final textPrimary = SovereignTheme.getTextPrimary(context);
    final secondaryText = SovereignTheme.getTextSecondary(context);
    final visibleCats = _categoryData.take(8).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Category Distribution',
          style: GoogleFonts.lora(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: headingCol,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderCol, width: 0.8),
          ),
          child: Column(
            children: [
              AnimatedBuilder(
                animation: _animation,
                builder: (context, _) => SizedBox(
                  width: 170,
                  height: 170,
                  child: CustomPaint(
                    painter: _DonutChartPainter(
                      categoryData: visibleCats,
                      palette: _categoryPalette,
                      progress: _animation.value,
                      trackColor: borderCol,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '₹${_compactAmount(_totalExpenses)}',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: SovereignTheme.terracotta,
                            ),
                          ),
                          Text(
                            'total spend',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              color: secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: List.generate(visibleCats.length, (i) {
                  final cat = visibleCats[i];
                  final color = _categoryPalette[i % _categoryPalette.length];
                  final pct = ((cat['pct'] as double) * 100).toStringAsFixed(0);
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${cat['name']} $pct%',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCategorySpending() {
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final headingCol = SovereignTheme.getHeadingColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Category Breakdown',
          style: GoogleFonts.lora(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: headingCol,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderCol, width: 0.8),
          ),
          child: Column(
            children: _categoryData.asMap().entries.map((entry) {
              final i = entry.key;
              final cat = entry.value;
              return _buildCategoryRow(
                cat['name'] as String,
                '₹${cat['amount']}',
                (cat['pct'] as num).toDouble(),
                _categoryPalette[i % _categoryPalette.length],
                i < _categoryData.length - 1 ? borderCol : null,
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryRow(
    String title,
    String amount,
    double progress,
    Color color,
    Color? dividerColor,
  ) {
    final textPrimary = SovereignTheme.getTextPrimary(context);
    final headingCol = SovereignTheme.getHeadingColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                ),
              ],
            ),
            Text(
              amount,
              style: GoogleFonts.jetBrainsMono(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: headingCol,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        AnimatedBuilder(
          animation: _animation,
          builder: (context, _) => ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: progress * _animation.value,
              minHeight: 4,
              backgroundColor: SovereignTheme.getBorder(context),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        if (dividerColor != null) ...[
          const SizedBox(height: 12),
          Container(height: 0.5, color: dividerColor),
          const SizedBox(height: 12),
        ] else
          const SizedBox(height: 4),
      ],
    );
  }

  Widget _buildTopMerchantsCard() {
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final textPrimary = SovereignTheme.getTextPrimary(context);
    final secondaryText = SovereignTheme.getTextSecondary(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Top Spending Destinations',
          style: GoogleFonts.lora(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: headingCol,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderCol, width: 0.8),
          ),
          child: Column(
            children: _topMerchants.map((m) {
              final name = m['name'] as String;
              final amt = m['amount'] as double;
              final count = m['count'] as int;

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: SovereignTheme.terracotta.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.storefront_outlined,
                            size: 16,
                            color: SovereignTheme.terracotta,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: textPrimary,
                              ),
                            ),
                            Text(
                              '$count transactions',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                color: secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Text(
                      '₹${amt.toStringAsFixed(0)}',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: headingCol,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildCleanEmptyState() => VittEmptyState(
    icon: Icons.insights_outlined,
    title: 'Your story starts here.',
    description:
        'Import a statement or add transactions for this period. Your spending patterns will appear here.',
    actionLabel: 'Import Transactions',
    onAction: _showImportDialog,
  );

  String _compactAmount(double amount) {
    if (amount >= 100000) return '${(amount / 100000).toStringAsFixed(1)}L';
    if (amount >= 1000) return '${(amount / 1000).toStringAsFixed(1)}K';
    return amount.toStringAsFixed(0);
  }
}

// ─── Custom Painters ──────────────────────────────────────────────────────────

class _DonutChartPainter extends CustomPainter {
  final List<Map<String, dynamic>> categoryData;
  final List<Color> palette;
  final double progress;
  final Color trackColor;

  _DonutChartPainter({
    required this.categoryData,
    required this.palette,
    required this.progress,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 8;
    const strokeWidth = 26.0;
    const gapAngle = 0.025;

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawCircle(center, radius, trackPaint);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    double startAngle = -math.pi / 2;
    for (int i = 0; i < categoryData.length; i++) {
      final pct = (categoryData[i]['pct'] as num).toDouble();
      final sweepAngle = (pct * 2 * math.pi - gapAngle) * progress;
      if (sweepAngle <= 0) continue;
      paint.color = palette[i % palette.length];
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        paint,
      );
      startAngle += pct * 2 * math.pi;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter old) =>
      old.progress != progress;
}

class _RadialGaugePainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color fillColor;
  final double strokeWidth;

  _RadialGaugePainter({
    required this.progress,
    required this.trackColor,
    required this.fillColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - strokeWidth / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = trackColor,
    );

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      progress * 2 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..color = fillColor,
    );
  }

  @override
  bool shouldRepaint(covariant _RadialGaugePainter old) =>
      old.progress != progress;
}
