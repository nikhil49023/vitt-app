import '../../core/widgets/vitt_motion.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/sovereign_theme.dart';
import '../../core/widgets/import_dialog.dart';
import '../../core/widgets/material_widgets.dart';
import '../../core/widgets/sovereign_app_logo.dart';
import '../../core/widgets/vitt_design.dart';
import '../../core/widgets/interactive_haptic_widgets.dart';
import '../../core/services/database_helper.dart';
import '../../core/services/app_widget_sync_service.dart';
import '../../core/services/notification_transaction_service.dart';
import '../../main.dart' show authService;

import '../ai_advisor/chat_screen.dart';
import '../profile/profile_screen.dart';
import '../transactions/sovereign_transactions.dart';
import '../budgets/budgets_screen.dart';
import '../goals/goals_screen.dart';
import '../investment/investment_calculator_screen.dart';
import '../split/sovereign_split_lend.dart';
import 'widgets/notification_tracker_card.dart';

class SovereignHome extends StatefulWidget {
  const SovereignHome({super.key});

  @override
  State<SovereignHome> createState() => _SovereignHomeState();
}

class _SovereignHomeState extends State<SovereignHome> {
  final DatabaseHelper _db = DatabaseHelper();
  double _income = 0.0;
  double _expenses = 0.0;
  List<Map<String, dynamic>> _recentTransactions = [];
  bool _isLoading = true;
  bool _loadFailed = false;
  int _loadGeneration = 0;
  StreamSubscription? _ledgerSub;
  bool _hideCurrencyValues = true;
  Timer? _privacyTimer;
  StreamSubscription? _notifSub;

  @override
  void initState() {
    super.initState();
    _loadPrivacyPreference();
    _loadData();
    _ledgerSub = _db.changes.listen((_) {
      if (mounted) _loadData();
    });
    _notifSub = NotificationTransactionService.onTransactionDetected.stream
        .listen((_) {
          if (mounted) _loadData();
        });
  }

  Future<void> _loadPrivacyPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _hideCurrencyValues = prefs.getBool('privacy_mode_enabled') ?? true;
      });
    }
  }

  void _startPrivacyTimer() {
    _privacyTimer?.cancel();
    _privacyTimer = Timer(const Duration(seconds: 5), () async {
      if (mounted && !_hideCurrencyValues) {
        setState(() {
          _hideCurrencyValues = true;
        });
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('privacy_mode_enabled', true);
      }
    });
  }

  Future<void> _togglePrivacy() async {
    final newStatus = !_hideCurrencyValues;
    setState(() {
      _hideCurrencyValues = newStatus;
    });
    if (!newStatus) {
      // Values are now visible — start 5-second auto-hide countdown
      _startPrivacyTimer();
    } else {
      _privacyTimer?.cancel();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('privacy_mode_enabled', newStatus);
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    _ledgerSub?.cancel();
    _privacyTimer?.cancel();
    super.dispose();
  }

  String _formatAmount(
    double amt, {
    bool showSign = false,
    bool isPositive = true,
  }) {
    if (_hideCurrencyValues) {
      return showSign ? '${isPositive ? '+' : '-'}₹ •••••' : '₹ •••••';
    }
    final formatted = amt.abs().toStringAsFixed(amt % 1 == 0 ? 0 : 2);
    if (showSign) {
      return '${isPositive ? '+' : '-'}₹$formatted';
    }
    return '₹$formatted';
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    final generation = ++_loadGeneration;
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });
    try {
      final now = DateTime.now();
      final monthStart = DateTime(now.year, now.month).toIso8601String();
      final monthEnd = DateTime(
        now.year,
        now.month + 1,
      ).subtract(const Duration(microseconds: 1)).toIso8601String();
      final rows = await _db.getTransactions(limit: 5);
      final summary = await _db.getTransactionSummary(
        startDate: monthStart,
        endDate: monthEnd,
      );
      final inc = (summary?['total_income'] as num?)?.toDouble() ?? 0;
      final exp = (summary?['total_expenses'] as num?)?.toDouble() ?? 0;

      if (mounted && generation == _loadGeneration) {
        setState(() {
          _income = inc;
          _expenses = exp;
          _recentTransactions = rows
              .take(5)
              .map(
                (r) => {
                  'title': r['description'] ?? 'Transaction',
                  'category': r['category'] ?? 'Other',
                  'amount': r['amount'] ?? 0.0,
                  'date': r['date'] != null
                      ? r['date'].toString().split('T').first
                      : 'Today',
                  'type': r['type'] ?? 'expense',
                },
              )
              .toList();
          _isLoading = false;
        });
        AppWidgetSyncService.syncWidgetData(userId: authService.currentUserId);
      }
    } catch (e) {
      debugPrint('[SovereignHome] Error loading transactions: $e');
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _isLoading = false;
          _loadFailed = true;
        });
      }
    }
  }

  void _showScoreCalculationDialog(
    BuildContext context,
    int totalScore,
    int basePts,
    int savingsPts,
    int runwayPts,
    double savingsRate,
    double runwayMonths,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.analytics_outlined, color: accentCol),
            const SizedBox(width: 8),
            Text(
              'Score Formula & Criteria',
              style: SovereignTheme.displaySerif(
                fontSize: 18,
                context: context,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Your Resilience Score (0–100) measures personal financial safety using real local cashflow data.',
                style: SovereignTheme.bodySans(
                  fontSize: 13,
                  color: SovereignTheme.getTextSecondary(context),
                  context: context,
                ),
              ),
              const SizedBox(height: 16),
              _scoreFormulaTile(
                context,
                title: '1. Net Cashflow Base (Max 30 pts)',
                subtitle:
                    'Positive monthly net cashflow grants 30 pts. Deficit grants 10 pts.',
                pointsText: '$basePts / 30 pts',
                accentColor: basePts == 30
                    ? accentCol
                    : SovereignTheme.terracotta,
              ),
              const SizedBox(height: 12),
              _scoreFormulaTile(
                context,
                title: '2. Savings Rate Weight (Max 40 pts)',
                subtitle:
                    'Formula: (Savings Rate % / 100) × 40. Current: ${savingsRate.toStringAsFixed(0)}%.',
                pointsText: '$savingsPts / 40 pts',
                accentColor: accentCol,
              ),
              const SizedBox(height: 12),
              _scoreFormulaTile(
                context,
                title: '3. Emergency Runway (Max 30 pts)',
                subtitle:
                    'Formula: min(Runway Months / 6.0, 1.0) × 30. Current: ${runwayMonths.toStringAsFixed(1)} mos.',
                pointsText: '$runwayPts / 30 pts',
                accentColor: accentCol,
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Total Resilience Score:',
                    style: SovereignTheme.bodySans(
                      fontWeight: FontWeight.bold,
                      context: context,
                    ),
                  ),
                  Text(
                    '$totalScore / 100',
                    style: SovereignTheme.monoNumeric(
                      fontSize: 18,
                      color: accentCol,
                      context: context,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accentCol,
              foregroundColor: isDark
                  ? SovereignTheme.darkObsidian
                  : Colors.white,
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text('Got It'),
          ),
        ],
      ),
    );
  }

  Widget _scoreFormulaTile(
    BuildContext context, {
    required String title,
    required String subtitle,
    required String pointsText,
    required Color accentColor,
  }) {
    final borderCol = SovereignTheme.getBorder(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderCol, width: 0.8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: SovereignTheme.bodySans(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    context: context,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: SovereignTheme.bodySans(
                    fontSize: 11,
                    color: SovereignTheme.getTextSecondary(context),
                    context: context,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            pointsText,
            style: SovereignTheme.monoNumeric(
              fontSize: 12,
              color: accentColor,
              context: context,
            ),
          ),
        ],
      ),
    );
  }

  void _showImportDialog() {
    final userId = authService.currentUserId;
    showDialog(
      context: context,
      builder: (context) => ImportTransactionsDialog(userId: userId),
    ).then((result) {
      if (result == true) {
        _loadData();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final double net = _income - _expenses;
    final bool isPositive = net >= 0;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = SovereignTheme.getPageBg(context);
    final textPrimary = SovereignTheme.getTextPrimary(context);

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: const Padding(
          padding: EdgeInsets.all(12),
          child: SovereignAppLogo(size: 32),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'vitt.',
              style: SovereignTheme.displaySerif(
                fontSize: 30,
                color: SovereignTheme.getHeadingColor(context),
                context: context,
              ),
            ),
            Text(
              'Your money, clearly.',
              style: SovereignTheme.bodySans(
                fontSize: 11,
                color: SovereignTheme.getTextSecondary(context),
                context: context,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              _hideCurrencyValues
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: isDark
                  ? SovereignTheme.darkEmerald
                  : SovereignTheme.deepForest,
            ),
            tooltip: _hideCurrencyValues ? 'Show values' : 'Hide values',
            onPressed: _togglePrivacy,
          ),
          IconButton(
            tooltip: 'Settings',
            icon: Icon(Icons.settings_outlined, color: textPrimary),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: SovereignTheme.darkEmerald,
              ),
            )
          : _loadFailed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.storage_outlined, size: 36),
                    const SizedBox(height: 16),
                    Text(
                      'Your ledger is unavailable',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'We could not read your saved records. Retry to load your totals.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _loadData,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadData,
              color: SovereignTheme.darkEmerald,
              child: ListView(
                padding: const EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 8,
                  bottom: 100,
                ),
                children: [
                  const VittPageIntro(
                    eyebrow: 'The everyday, well considered',
                    title: 'Your money,\nin perspective.',
                  ),
                  VittReveal(
                    index: 2,
                    child: _buildHeroCard(context, net, isPositive),
                  ),
                  const SizedBox(height: 20),
                  VittReveal(index: 3, child: _buildQuickActions(context)),
                  const SizedBox(height: 28),
                  VittReveal(index: 0, child: _buildResilienceScore(context)),
                  const SizedBox(height: 20),
                  NotificationTrackerCard(
                    onTransactionAdded: _loadData,
                  ),
                  const SizedBox(height: 20),
                  VittReveal(index: 0, child: _buildFeatureShortcuts(context)),
                  const SizedBox(height: 20),
                  VittReveal(index: 0, child: _buildRecentActivity(context)),
                ],
              ),
            ),
    );
  }

  Widget _buildHeroCard(BuildContext context, double net, bool isPositive) {
    return Semantics(
      button: true,
      label: _hideCurrencyValues
          ? 'Show monthly cashflow'
          : 'Hide monthly cashflow',
      child: InteractiveBounce(
        scaleFactor: 0.99,
        onTap: _togglePrivacy,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: SovereignTheme.ink,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -30,
                top: -30,
                child: VittParallax(
                  child: VittOrbit(
                    size: 190,
                    color: SovereignTheme.citron.withValues(alpha: .15),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'MONTHLY CASHFLOW',
                            style: SovereignTheme.overline(
                              color: SovereignTheme.onInkMuted,
                            ),
                          ),
                        ),
                        Icon(
                          _hideCurrencyValues
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: SovereignTheme.onInkMuted,
                          size: 18,
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _formatAmount(
                            net,
                            showSign: true,
                            isPositive: isPositive,
                          ),
                          style: SovereignTheme.monoNumeric(
                            fontSize: 38,
                            fontWeight: FontWeight.w500,
                            color: SovereignTheme.onInk,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _hideCurrencyValues
                          ? 'Your balance. For your eyes only.'
                          : (_income > 0
                                ? '${((_income - _expenses) / _income * 100).toStringAsFixed(0)}% of your income stays with you.'
                                : 'A fresh start for your financial story.'),
                      style: SovereignTheme.bodySans(
                        fontSize: 12,
                        color: SovereignTheme.onInkMuted,
                      ),
                    ),
                    const SizedBox(height: 28),
                    Divider(color: SovereignTheme.onInk.withValues(alpha: .15)),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: _heroMetric(
                            'Money in',
                            _income,
                            Icons.south_west,
                            SovereignTheme.citron,
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: _heroMetric(
                            'Money out',
                            _expenses,
                            Icons.north_east,
                            const Color(0xFFF2AF96),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heroMetric(String label, double value, IconData icon, Color color) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: SovereignTheme.bodySans(
                    fontSize: 11,
                    color: SovereignTheme.onInkMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _formatAmount(value),
              style: SovereignTheme.monoNumeric(
                fontSize: 17,
                fontWeight: FontWeight.w500,
                color: SovereignTheme.onInk,
              ),
            ),
          ),
        ],
      );

  Widget _buildResilienceScore(BuildContext context) {
    final bool hasData = _income > 0 || _expenses > 0;
    final double net = _income - _expenses;
    final double runwayMonths = _expenses > 0
        ? ((net > 0 ? net : 0.0) / _expenses)
        : 0.0;
    final double savingsRate = _income > 0
        ? (((_income - _expenses) / _income) * 100).clamp(0.0, 100.0)
        : 0.0;

    int score = 0;
    int basePts = net >= 0 ? 30 : 10;
    int savingsPts = (savingsRate / 100 * 40).round();
    int runwayPts = ((runwayMonths / 6.0).clamp(0.0, 1.0) * 30).round();
    if (hasData) {
      score = (basePts + savingsPts + runwayPts).clamp(0, 100);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    return InteractiveBounce(
      scaleFactor: 0.98,
      onTap: () {
        HapticHelper.light();
        _showScoreCalculationDialog(
          context,
          score,
          basePts,
          savingsPts,
          runwayPts,
          savingsRate,
          runwayMonths,
        );
      },
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: SovereignTheme.cardDecoration(context: context),
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: accentCol, width: 4),
              ),
              alignment: Alignment.center,
              child: Text(
                hasData ? '$score' : '--',
                style: SovereignTheme.displaySerif(
                  fontSize: 22,
                  context: context,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Resilience Score',
                          style: SovereignTheme.displaySerif(
                            fontSize: 18,
                            context: context,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.info_outline,
                        size: 14,
                        color: SovereignTheme.getTextSecondary(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hasData
                        ? '${runwayMonths.toStringAsFixed(1)} months runway · ${savingsRate.toStringAsFixed(0)}% savings rate'
                        : 'Import bank statements to calculate your resilience score & emergency runway.',
                    style: SovereignTheme.bodySans(
                      fontSize: 12,
                      color: SovereignTheme.getTextSecondary(context),
                      context: context,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _actionCard(
            context,
            Icons.file_upload_outlined,
            'Import Doc',
            _showImportDialog,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _actionCard(
            context,
            Icons.add,
            'Add Entry',
            () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      const SovereignTransactions(autoOpenAdd: true),
                ),
              ).then((_) => _loadData());
            },
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _actionCard(
            context,
            Icons.auto_awesome,
            'AI Companion',
            () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ChatScreen()),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFeatureShortcuts(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Shortcuts',
          style: SovereignTheme.displaySerif(fontSize: 23, context: context),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _actionCard(
                context,
                Icons.pie_chart_outline,
                'Budgets',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BudgetsScreen()),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _actionCard(
                context,
                Icons.flag_outlined,
                'Goals',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const GoalsScreen()),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _actionCard(
                context,
                Icons.calculate_outlined,
                'Calculators',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const InvestmentCalculatorScreen(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _actionCard(
                context,
                Icons.handshake_outlined,
                'Split/Khata',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SovereignSplitLend()),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _actionCard(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final iconBg = isDark
        ? SovereignTheme.darkForestMist
        : SovereignTheme.forestMist;

    return Semantics(
      button: true,
      label: label,
      child: InteractiveBounce(
        scaleFactor: 0.93,
        onTap: () {
          HapticHelper.light();
          onTap();
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 84),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: SovereignTheme.cardDecoration(context: context),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconCol, size: 20),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: SovereignTheme.bodySans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  context: context,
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

  Widget _buildRecentActivity(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final viewAllCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final borderCol = SovereignTheme.getBorder(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'The latest',
              style: SovereignTheme.displaySerif(
                fontSize: 23,
                context: context,
              ),
            ),
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SovereignTransactions(),
                  ),
                ).then((_) => _loadData());
              },
              child: Text(
                'View All',
                style: SovereignTheme.bodySans(
                  fontSize: 13,
                  color: viewAllCol,
                  fontWeight: FontWeight.bold,
                  context: context,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _recentTransactions.isEmpty
            ? Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 24,
                  horizontal: 16,
                ),
                decoration: SovereignTheme.cardDecoration(context: context),
                child: Column(
                  children: [
                    const Icon(
                      Icons.receipt_long_outlined,
                      color: SovereignTheme.ashGrey,
                      size: 32,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No recent activity',
                      style: SovereignTheme.bodySans(
                        fontWeight: FontWeight.bold,
                        color: SovereignTheme.getTextSecondary(context),
                        context: context,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Import a bank statement PDF or add a transaction to get started.',
                      style: SovereignTheme.bodySans(
                        fontSize: 12,
                        color: SovereignTheme.ashGrey,
                        context: context,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            : Container(
                decoration: SovereignTheme.cardDecoration(context: context),
                child: Column(
                  children: _recentTransactions.asMap().entries.map((entry) {
                    final index = entry.key;
                    final tx = entry.value;
                    final isExpense = tx['type'] == 'expense';
                    final double amt =
                        (tx['amount'] as num?)?.toDouble() ?? 0.0;
                    final expBg = isDark
                        ? SovereignTheme.darkTerracottaWash
                        : SovereignTheme.terracottaWash;
                    final incBg = isDark
                        ? SovereignTheme.darkForestMist
                        : SovereignTheme.forestMist;
                    final incFg = isDark
                        ? SovereignTheme.darkEmerald
                        : SovereignTheme.sageGreen;
                    return SlideFadeItem(
                      index: index,
                      child: Column(
                        children: [
                          _transactionTile(
                            context,
                            isExpense
                                ? Icons.arrow_downward
                                : Icons.arrow_upward,
                            isExpense ? expBg : incBg,
                            isExpense ? SovereignTheme.terracotta : incFg,
                            tx['title'] as String,
                            '${tx['category']} · ${tx['date']}',
                            _formatAmount(
                              amt,
                              showSign: true,
                              isPositive: !isExpense,
                            ),
                          ),
                          if (index < _recentTransactions.length - 1)
                            Divider(color: borderCol, height: 1),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
      ],
    );
  }

  Widget _transactionTile(
    BuildContext context,
    IconData icon,
    Color bg,
    Color fg,
    String title,
    String subtitle,
    String amount,
  ) {
    final bool isIncome = amount.startsWith('+');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final incColor = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.sageGreen;

    return SovereignMaterialBadgeTile(
      icon: icon,
      iconColor: fg,
      iconBackgroundColor: bg,
      title: title,
      subtitle: subtitle,
      trailing: Text(
        amount,
        style: SovereignTheme.monoNumeric(
          fontSize: 15,
          color: isIncome ? incColor : SovereignTheme.terracotta,
          context: context,
        ),
      ),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SovereignTransactions()),
        ).then((_) => _loadData());
      },
    );
  }
}
