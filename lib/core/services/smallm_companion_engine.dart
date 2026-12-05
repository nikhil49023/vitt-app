import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'ai_agent_service.dart';
import 'financial_calculator.dart';
import 'database_helper.dart';
import 'transaction_categorizer.dart';

/// Smallm Companion Engine (V2 - Ultra-Intelligent On-Device Financial Intelligence)
/// 100% private, deterministic, and instant out-of-the-box execution.
/// Features:
/// 1. Precision Calculators: SIP (Regular & Step-Up), EMI, FD/RD, Lumpsum CAGR, Tax (Budget 2025/26), FIRE tiers, Emergency Fund, Inflation, Loan Prepay vs Invest
/// 2. Deep SQLite Data Diagnostics: Category/Merchant spends, Cashflow velocity, Budget radars, Goal timelines, Khata receivables/payables
/// 3. Natural Multi-Action Drafting: Add Expense/Income, Create Budget, Savings Goal, Scheduled Payment
/// 4. Multi-Turn Sequential Memory: Remembers context, updates specific parameters dynamically
/// 5. Complete Sovereign Schemes Directory: PMEGP, MUDRA, Stand-Up India, PM SVANidhi, PM Vishwakarma, CGTMSE, SSY, PPF, NPS, APY, SCSS, SGB
/// 6. Multi-Lingual & Hinglish Understanding
class SmallmCompanionEngine {
  static final SmallmCompanionEngine _instance = SmallmCompanionEngine._internal();
  factory SmallmCompanionEngine() => _instance;
  SmallmCompanionEngine._internal();

  final DatabaseHelper _db = DatabaseHelper();

  // Multi-turn sequential context session state
  String? _lastCalcType; // 'sip', 'step_up_sip', 'emi', 'fd', 'rd', 'lumpsum', 'tax', 'fire', 'emergency', 'inflation', 'prepay'
  double? _lastMonthlyInvestment;
  double? _lastPrincipal;
  double? _lastRate;
  int? _lastDurationMonths;
  double? _lastIncome;
  double? _lastMonthlyExpenses;
  double? _lastStepUpPct;

  /// Progressive streaming helper for instant out-of-the-box responses
  Future<void> _streamProgress(
    String fullResponse,
    String? thinking,
    void Function(String answer, {String? thinking, bool isFinal})? onProgress,
  ) async {
    if (onProgress == null) return;
    
    if (thinking != null) {
      onProgress('', thinking: thinking, isFinal: false);
      await Future.delayed(const Duration(milliseconds: 30));
    }

    final words = fullResponse.split(' ');
    final buffer = StringBuffer();
    for (int i = 0; i < words.length; i++) {
      buffer.write(words[i]);
      if (i < words.length - 1) buffer.write(' ');

      // Emit tokens in fast batches (3 words) for natural on-device streaming
      if (i % 3 == 0 || i == words.length - 1 || words[i].endsWith('.') || words[i].endsWith('\n')) {
        onProgress(buffer.toString(), thinking: null, isFinal: i == words.length - 1);
        if (i < words.length - 1) {
          await Future.delayed(const Duration(milliseconds: 5));
        }
      }
    }
  }

  /// Main execution method for out-of-the-box companion queries
  Future<AgentResponse> processQuery(
    String userQuery, {
    List<Map<String, dynamic>>? conversationHistory,
    Map<String, dynamic>? userContext,
    required String userId,
    void Function(String answer, {String? thinking, bool isFinal})? onProgress,
  }) async {
    final cleanQuery = userQuery.trim();
    final lower = cleanQuery.toLowerCase();

    debugPrint('[SmallmCompanionEngine] Processing query: "$cleanQuery"');

    if (onProgress != null) {
      onProgress('', thinking: 'Reasoning over local transactions and financial context...', isFinal: false);
    }

    // Hydrate multi-turn state from history if present
    _hydrateStateFromHistory(conversationHistory);

    // 1. GREETINGS & INTRODUCTIONS (English & Hinglish)
    final greetingWords = {
      'hi', 'hello', 'hey', 'namaste', 'namaskar', 'good morning', 'good afternoon', 'good evening', 'yo',
      'kaisa hai', 'kaise ho', 'pranam', 'kem cho', 'vanakkam'
    };
    if (greetingWords.contains(lower)) {
      final res = await _buildGreetingResponse(userId);
      await _streamProgress(res, 'Preparing assistant introduction...', onProgress);
      return AgentResponse(response: res, actionTaken: false, inferenceMode: 'smallm_instant');
    }

    if (lower.startsWith('who are you') || lower.startsWith('what can you do') || lower == 'help' || lower.contains('madad')) {
      final res = await _buildCapabilitiesResponse(userId);
      await _streamProgress(res, 'Loading on-device capabilities...', onProgress);
      return AgentResponse(response: res, actionTaken: false, inferenceMode: 'smallm_instant');
    }

    // 2. ACTION DRAFTING INTENTS (Add expense/income, create budget, set goal, schedule bill)
    final actionResponse = await _tryParseActionIntent(cleanQuery, lower, userId);
    if (actionResponse != null) {
      await _streamProgress(actionResponse.response, 'Formulating structured action...', onProgress);
      return actionResponse;
    }

    // 3. FINANCIAL CALCULATORS & PROJECTIONS (handles initial and follow-up sequential questions)
    if (_isCalculatorQuery(lower) || (_isFollowUpQuery(lower) && _lastCalcType != null)) {
      final calcResponse = _processCalculators(cleanQuery, lower);
      if (calcResponse != null) {
        await _streamProgress(calcResponse, 'Computing exact financial formula...', onProgress);
        return AgentResponse(response: calcResponse, actionTaken: false, inferenceMode: 'smallm_calculator');
      }
    }

    // 4. FINANCIAL ADVISORY, SCHEMES, RULES & FRAMEWORKS (Check domain knowledge first)
    final adviceResponse = await _processFinancialAdvisory(cleanQuery, lower, userId);
    if (adviceResponse != null) {
      await _streamProgress(adviceResponse, 'Analyzing financial intelligence...', onProgress);
      return AgentResponse(response: adviceResponse, actionTaken: false, inferenceMode: 'smallm_advisory');
    }

    // 5. USER DATABASE / SPENDING / BUDGET / GOALS / KHATA QUERIES (English & Hinglish)
    if (_isDataQuery(lower)) {
      final dataResponse = await _processDatabaseQuery(cleanQuery, lower, userId);
      if (dataResponse != null) {
        await _streamProgress(dataResponse, 'Scanning local encrypted database...', onProgress);
        return AgentResponse(response: dataResponse, actionTaken: false, inferenceMode: 'smallm_database');
      }
    }

    // 6. GENERAL SUMMARY FALLBACK WITH LIVE DATA CONTEXT
    final fallbackResponse = await _buildComprehensiveSummary(userId, cleanQuery);
    await _streamProgress(fallbackResponse, 'Synthesizing ledger summary...', onProgress);
    return AgentResponse(response: fallbackResponse, actionTaken: false, inferenceMode: 'smallm_instant');
  }

  // ==================== SAFE DB ACCESS ====================

  Future<List<Map<String, dynamic>>> _safeGetTransactions({int limit = 100}) async {
    try {
      return await _db.getTransactions(limit: limit);
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _safeGetBudgets() async {
    try {
      return await _db.getBudgets();
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _safeGetGoals() async {
    try {
      return await _db.getGoals();
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _safeGetKhataEntries() async {
    try {
      return await _db.getKhataEntries();
    } catch (_) {
      return [];
    }
  }

  // ==================== 1. GREETINGS & CAPABILITIES ====================

  Future<String> _buildGreetingResponse(String userId) async {
    final txList = await _safeGetTransactions(limit: 50);
    double totalSpent = 0;
    for (final tx in txList) {
      if (tx['type'] == 'expense') {
        totalSpent += (tx['amount'] as num?)?.toDouble() ?? 0.0;
      }
    }

    final buffer = StringBuffer();
    buffer.writeln('Hello! I am your **VITT AI Companion** — reasoning 100% on-device over your private financial ledger.');
    if (txList.isNotEmpty) {
      buffer.writeln('\n**Live Ledger Status**:');
      buffer.writeln('• **Tracked Transactions**: ${txList.length} entries');
      buffer.writeln('• **Recent Outflow**: ₹${_formatCurrency(totalSpent)}');
    } else {
      buffer.writeln('\nYour encrypted local vault is clean and ready to track.');
    }
    buffer.writeln('\nAsk me any question to analyze your spending, calculate investments (SIP, EMI, Tax), or record expenses.');
    return buffer.toString().trim();
  }

  Future<String> _buildCapabilitiesResponse(String userId) async {
    final txList = await _safeGetTransactions(limit: 100);
    final budgets = await _safeGetBudgets();
    final goals = await _safeGetGoals();

    final buffer = StringBuffer();
    buffer.writeln('### ⚡ Live On-Device Reasoning Engine\n');
    buffer.writeln('Your financial data is processed strictly locally with zero external network transmission:\n');
    buffer.writeln('• **Local Records**: ${txList.length} transactions, ${budgets.length} budgets, ${goals.length} goals');
    buffer.writeln('• **Precision Math**: Exact SIP compound growth, loan amortization tables, step-up models, tax comparisons');
    buffer.writeln('• **Dynamic Queries**: e.g., *"How much did I spend this week?"*, *"SIP 10k for 10 yrs at 12%"*, *"Add ₹500 grocery expense"*');
    return buffer.toString().trim();
  }

  // ==================== 2. ACTION PARSING ====================

  Future<AgentResponse?> _tryParseActionIntent(String query, String lower, String userId) async {
    // A. Add Transaction: "add expense 500 for coffee", "spent 1200 on fuel", "add income 50000 salary", "paise kharch hue 300 khane pe"
    if (lower.startsWith('add expense') ||
        lower.startsWith('add income') ||
        lower.startsWith('spent ') ||
        lower.startsWith('paid ') ||
        lower.startsWith('received ') ||
        lower.contains('add transaction') ||
        lower.contains('kharcha hua') ||
        lower.contains('kharch kiye')) {
      final isIncome = lower.contains('income') || lower.startsWith('received') || lower.contains('salary') || lower.contains('kamaye');
      final type = isIncome ? 'income' : 'expense';

      final amount = _extractAmount(query);
      if (amount != null && amount > 0) {
        String description = 'Transaction';
        final forMatch = RegExp(r'(?:for|on|from|pe|par)\s+([a-zA-Z0-9\s]+?)(?:\s+under|\s+category|\s+in\s+|$)', caseSensitive: false).firstMatch(query);
        if (forMatch != null && forMatch.group(1)!.trim().isNotEmpty) {
          description = forMatch.group(1)!.trim();
        } else {
          final words = query.replaceAll(RegExp(r'\b(?:add|expense|income|spent|paid|received|transaction|kharcha|kharch|hua|kiye)\b|₹|rs\.?', caseSensitive: false), '').trim();
          if (words.isNotEmpty) description = words;
        }

        final category = TransactionCategorizer.categorize(description);

        return AgentResponse(
          response: 'I have prepared this transaction for you. Please confirm to save it to your local vault:\n\n'
              '• **Type**: ${type.toUpperCase()}\n'
              '• **Amount**: ₹${_formatCurrency(amount)}\n'
              '• **Description**: $description\n'
              '• **Category**: $category\n'
              '• **Date**: ${DateFormat('yyyy-MM-dd').format(DateTime.now())}',
          actionTaken: true,
          actionType: 'add_transaction',
          actionData: {
            'amount': amount,
            'description': description,
            'category': category,
            'type': type,
            'date': DateFormat('yyyy-MM-dd').format(DateTime.now()),
          },
          needsConfirmation: true,
          inferenceMode: 'smallm_action',
        );
      }
    }

    // B. Create Budget: "set budget 5000 for Food", "create monthly budget 10000 for shopping", "budget banado 5000 khane ke liye"
    if ((lower.contains('budget') || lower.contains('limit')) && (lower.contains('create') || lower.contains('set') || lower.contains('add') || lower.contains('banado') || lower.contains('rakho'))) {
      final amount = _extractAmount(query);
      if (amount != null && amount > 0) {
        String category = 'Other';
        final forMatch = RegExp(r'(?:for|on|in|ke liye)\s+([a-zA-Z\s]+)', caseSensitive: false).firstMatch(query);
        if (forMatch != null) {
          category = forMatch.group(1)!.trim();
        }
        final period = lower.contains('year') ? 'yearly' : (lower.contains('week') ? 'weekly' : 'monthly');

        return AgentResponse(
          response: 'I have drafted a new budget for you. Tap confirm to activate it:\n\n'
              '• **Category**: $category\n'
              '• **Limit**: ₹${_formatCurrency(amount)}\n'
              '• **Period**: ${period.toUpperCase()}',
          actionTaken: true,
          actionType: 'create_budget',
          actionData: {
            'category': category,
            'amount': amount,
            'period': period,
            'name': '$category Budget',
          },
          needsConfirmation: true,
          inferenceMode: 'smallm_action',
        );
      }
    }

    // C. Create Savings Goal: "create goal emergency fund 1 lakh by dec", "set savings goal buy laptop 50000"
    if ((lower.contains('goal') || lower.contains('target')) && (lower.contains('create') || lower.contains('set') || lower.contains('add') || lower.contains('save') || lower.contains('banado'))) {
      final amount = _extractAmount(query);
      if (amount != null && amount > 0) {
        String name = 'Savings Goal';
        final goalMatch = RegExp(r'(?:goal|for|named|target)\s+([a-zA-Z0-9\s]+?)(?:of|for|₹|rs|\d|by|ke liye|$)', caseSensitive: false).firstMatch(query);
        if (goalMatch != null && goalMatch.group(1)!.trim().isNotEmpty) {
          name = goalMatch.group(1)!.trim();
        }

        String? deadline;
        if (lower.contains('by ') || lower.contains('in ') || lower.contains('tak')) {
          final year = DateTime.now().year;
          if (lower.contains('dec')) {
            deadline = '$year-12-31';
          } else if (lower.contains('diwali')) {
            deadline = '$year-11-15';
          } else if (lower.contains('next year')) {
            deadline = '${year + 1}-12-31';
          }
        }

        return AgentResponse(
          response: 'I have drafted your savings goal. Confirm to track it in your vault:\n\n'
              '• **Goal Name**: $name\n'
              '• **Target Amount**: ₹${_formatCurrency(amount)}\n'
              '• **Deadline**: ${deadline ?? 'Flexible'}',
          actionTaken: true,
          actionType: 'create_savings_goal',
          actionData: {
            'name': name,
            'target_amount': amount,
            'deadline': deadline,
          },
          needsConfirmation: true,
          inferenceMode: 'smallm_action',
        );
      }
    }

    // D. Scheduled Recurring Payment: "schedule electricity bill 2500 on 5th", "recurring payment 1500 for wifi"
    if (lower.contains('schedule') || lower.contains('recurring payment') || lower.contains('bill reminder')) {
      final amount = _extractAmount(query);
      if (amount != null && amount > 0) {
        String name = 'Recurring Payment';
        final billMatch = RegExp(r'(?:schedule|for|payment|bill)\s+([a-zA-Z0-9\s]+?)(?:of|for|₹|rs|\d|on|$)', caseSensitive: false).firstMatch(query);
        if (billMatch != null && billMatch.group(1)!.trim().isNotEmpty) {
          name = billMatch.group(1)!.trim();
        }

        final dueDate = DateFormat('yyyy-MM-dd').format(DateTime.now().add(const Duration(days: 1)));

        return AgentResponse(
          response: 'I have drafted a scheduled recurring payment for you. Please confirm to track it:\n\n'
              '• **Payment Name**: $name\n'
              '• **Amount**: ₹${_formatCurrency(amount)}\n'
              '• **Frequency**: MONTHLY\n'
              '• **Next Due Date**: $dueDate',
          actionTaken: true,
          actionType: 'create_scheduled_payment',
          actionData: {
            'name': name,
            'amount': amount,
            'category': 'Bills & Utilities',
            'due_date': dueDate,
            'frequency': 'monthly',
          },
          needsConfirmation: true,
          inferenceMode: 'smallm_action',
        );
      }
    }

    return null;
  }

  // ==================== 3. FINANCIAL CALCULATORS ====================

  bool _isCalculatorQuery(String lower) {
    return lower.contains('sip') ||
        lower.contains('step up') ||
        lower.contains('step-up') ||
        lower.contains('emi') ||
        lower.contains('fd') ||
        lower.contains('fixed deposit') ||
        lower.contains('recurring deposit') ||
        lower.contains('rd') ||
        lower.contains('tax') ||
        lower.contains('fire') ||
        lower.contains('lumpsum') ||
        lower.contains('compound') ||
        lower.contains('cagr') ||
        lower.contains('emergency fund') ||
        lower.contains('savings rate') ||
        lower.contains('inflation') ||
        lower.contains('prepay') ||
        lower.contains('prepayment') ||
        lower.contains('rent vs buy') ||
        lower.contains('loan') ||
        lower.contains('interest');
  }

  bool _isFollowUpQuery(String lower) {
    if (lower.contains('lumpsum') ||
        lower.contains('cagr') ||
        lower.contains('sip') ||
        lower.contains('emi') ||
        lower.contains('fd') ||
        lower.contains('fixed deposit') ||
        lower.contains('rd') ||
        lower.contains('recurring deposit') ||
        lower.contains('tax') ||
        lower.contains('fire') ||
        lower.contains('emergency') ||
        lower.contains('inflation') ||
        lower.contains('prepay') ||
        lower.contains('prepayment')) {
      return false;
    }
    return lower.startsWith('what if') ||
        lower.startsWith('what about') ||
        lower.startsWith('and if') ||
        lower.startsWith('and for') ||
        lower.startsWith('and what if') ||
        lower.startsWith('how about') ||
        lower.startsWith('if ') ||
        lower.startsWith('increase to') ||
        lower.startsWith('change to') ||
        lower.startsWith('now for') ||
        lower.startsWith('now with') ||
        (lower.contains('years') && !lower.contains('sip') && !lower.contains('emi')) ||
        (lower.contains('%') && !lower.contains('sip') && !lower.contains('emi'));
  }

  void _hydrateStateFromHistory(List<Map<String, dynamic>>? history) {
    if (history == null || history.isEmpty) return;
    for (final item in history.reversed) {
      final text = (item['content'] ?? item['message'] ?? item['text'] ?? '').toString().toLowerCase();
      if (_lastCalcType == null) {
        if (text.contains('sip')) {
          _lastCalcType = 'sip';
        } else if (text.contains('emi') || text.contains('loan')) {
          _lastCalcType = 'emi';
        } else if (text.contains('tax')) {
          _lastCalcType = 'tax';
        } else if (text.contains('fire')) {
          _lastCalcType = 'fire';
        } else if (text.contains('lumpsum')) {
          _lastCalcType = 'lumpsum';
        }
      }
    }
  }

  String? _processCalculators(String query, String lower) {
    // 1. Step-Up SIP Calculator: "SIP of 10000 with 10% annual step-up for 15 years at 12%"
    if (((lower.contains('step up') || lower.contains('step-up')) && lower.contains('sip')) || (_lastCalcType == 'step_up_sip' && _isFollowUpQuery(lower))) {
      _lastCalcType = 'step_up_sip';
      final monthly = _extractAmount(query) ?? _lastMonthlyInvestment ?? 10000.0;
      final stepUpPct = _extractPercentageAfterKeyword(query, 'step') ?? _lastStepUpPct ?? 10.0;
      final rate = _extractPercentage(query) ?? _lastRate ?? 12.0;
      final months = _extractDurationMonths(query) ?? _lastDurationMonths ?? 120;
      final years = (months / 12).round();

      _lastMonthlyInvestment = monthly;
      _lastStepUpPct = stepUpPct;
      _lastRate = rate;
      _lastDurationMonths = months;

      return _calculateStepUpSIP(monthly, stepUpPct, rate, years);
    }

    // 2. Regular SIP Calculator (initial or sequential follow-up)
    if (lower.contains('sip') || (_lastCalcType == 'sip' && _isFollowUpQuery(lower)) || (lower.contains('invest') && lower.contains('month'))) {
      _lastCalcType = 'sip';
      final monthly = _extractAmount(query) ?? _lastMonthlyInvestment ?? 5000.0;
      final rate = _extractPercentage(query) ?? _lastRate ?? 12.0;
      final months = _extractDurationMonths(query) ?? _lastDurationMonths ?? 60;

      _lastMonthlyInvestment = monthly;
      _lastRate = rate;
      _lastDurationMonths = months;

      final res = FinancialCalculator.calculateSIP(
        monthlyInvestment: monthly,
        expectedRate: rate,
        durationMonths: months,
      );

      final totalInvested = (res['total_invested'] as num).toDouble();
      final futureValue = (res['future_value'] as num).toDouble();
      final wealthGained = (res['wealth_gained'] as num).toDouble();
      final returnsPct = res['returns_percentage']?.toString() ?? '0.00';
      final years = (months / 12).toStringAsFixed(months % 12 == 0 ? 0 : 1);

      return '### 📈 SIP Investment Calculation\n\n'
          '| Parameter | Value |\n'
          '| :--- | :--- |\n'
          '| **Monthly Contribution** | ₹${_formatCurrency(monthly)} |\n'
          '| **Investment Duration** | $years years ($months months) |\n'
          '| **Expected Annual Return** | ${rate.toStringAsFixed(1)}% |\n'
          '| **Total Capital Invested** | **₹${_formatCurrency(totalInvested)}** |\n'
          '| **Wealth Gained (Returns)** | <font color="#10B981">+₹${_formatCurrency(wealthGained)}</font> |\n'
          '| **Total Corpus Value** | **₹${_formatCurrency(futureValue)}** |\n'
          '| **Overall Gain** | **+$returnsPct%** |\n\n'
          '💡 **Sovereign Tip**: Increasing your SIP by just 10% annually (Step-Up SIP) can nearly double your final corpus over 10+ years due to compounding!';
    }

    // 3. EMI Calculator (initial or sequential follow-up)
    if (lower.contains('emi') || (_lastCalcType == 'emi' && _isFollowUpQuery(lower)) || (lower.contains('loan') && (lower.contains('interest') || lower.contains('rate') || lower.contains('year')))) {
      _lastCalcType = 'emi';
      final principal = _extractAmount(query) ?? _lastPrincipal ?? 500000.0;
      final rate = _extractPercentage(query) ?? _lastRate ?? 9.5;
      final months = _extractDurationMonths(query) ?? _lastDurationMonths ?? 60;

      _lastPrincipal = principal;
      _lastRate = rate;
      _lastDurationMonths = months;

      final res = FinancialCalculator.calculateEMI(
        principal: principal,
        rate: rate,
        tenureMonths: months,
      );

      final emi = (res['emi'] as num).toDouble();
      final totalPayment = (res['total_payment'] as num).toDouble();
      final totalInterest = (res['total_interest'] as num).toDouble();
      final years = (months / 12).toStringAsFixed(months % 12 == 0 ? 0 : 1);

      return '### 💳 Loan EMI Calculation\n\n'
          '| Metric | Amount |\n'
          '| :--- | :--- |\n'
          '| **Loan Principal** | ₹${_formatCurrency(principal)} |\n'
          '| **Interest Rate** | ${rate.toStringAsFixed(2)}% p.a. |\n'
          '| **Tenure** | $years years ($months months) |\n'
          '| **Monthly EMI** | **₹${_formatCurrency(emi)}** |\n'
          '| **Total Interest Payable** | ₹${_formatCurrency(totalInterest)} |\n'
          '| **Total Repayment Amount** | **₹${_formatCurrency(totalPayment)}** |\n\n'
          '💡 **Sovereign Tip**: Paying just 1 extra EMI every year or increasing your monthly EMI by 5% can reduce a 20-year loan tenure by over 4.5 years and save lakhs in interest!';
    }

    // 4. Lumpsum / Compound Growth Calculator
    if (lower.contains('lumpsum') || (lower.contains('compound') && !lower.contains('sip')) || (lower.contains('cagr') && !lower.contains('sip'))) {
      _lastCalcType = 'lumpsum';
      final principal = _extractAmount(query) ?? _lastPrincipal ?? 100000.0;
      final rate = _extractPercentage(query) ?? _lastRate ?? 12.0;
      final months = _extractDurationMonths(query) ?? _lastDurationMonths ?? 120;
      final years = months / 12;

      _lastPrincipal = principal;
      _lastRate = rate;
      _lastDurationMonths = months;

      final futureValue = principal * math.pow(1 + (rate / 100), years);
      final wealthGained = futureValue - principal;

      return '### 💰 Lumpsum Compound Growth (CAGR)\n\n'
          '| Metric | Value |\n'
          '| :--- | :--- |\n'
          '| **Initial Investment** | ₹${_formatCurrency(principal)} |\n'
          '| **Expected CAGR** | ${rate.toStringAsFixed(1)}% p.a. |\n'
          '| **Duration** | ${years.toStringAsFixed(years % 1 == 0 ? 0 : 1)} years |\n'
          '| **Wealth Gained** | <font color="#10B981">+₹${_formatCurrency(wealthGained)}</font> |\n'
          '| **Maturity Corpus** | **₹${_formatCurrency(futureValue)}** |\n\n'
          '💡 **Rule of 72**: At ${rate.toStringAsFixed(1)}% CAGR, your money doubles in approximately **${(72 / rate).toStringAsFixed(1)} years**!';
    }

    // 5. Prepayment vs Investment Analysis
    if (lower.contains('prepay') || (lower.contains('loan') && lower.contains('invest'))) {
      return '### ⚖️ Home Loan Prepayment vs Equity SIP Comparison\n\n'
          '• **Loan Prepayment (e.g. @ 8.5% - 9.0%)**:\n'
          '  - Guaranteed risk-free return equal to your loan interest rate.\n'
          '  - Reduces tenure and psychological debt burden.\n\n'
          '• **Equity Index SIP (e.g. @ 12.0% - 14.0% CAGR)**:\n'
          '  - Historically outperforms loan interest rates over 7+ year horizons.\n'
          '  - Provides compounding wealth & liquidity.\n\n'
          '🏆 **Sovereign Sweet Spot Strategy**:\n'
          'Pay your regular EMI + allocate **50% of any surplus** toward loan prepayment (reducing tenure by ~6 years) and **50% toward Equity SIP** to build an independent retirement corpus simultaneously!';
    }

    // 6. Inflation Impact Calculator
    if (lower.contains('inflation')) {
      final amount = _extractAmount(query) ?? 10000000.0;
      final inflRate = _extractPercentage(query) ?? 6.0;
      final months = _extractDurationMonths(query) ?? 240;
      final years = months / 12;

      final futureCostOfLiving = amount * math.pow(1 + (inflRate / 100), years);
      final purchasingPower = amount / math.pow(1 + (inflRate / 100), years);

      return '### 📉 Inflation Impact Analysis\n\n'
          '| Metric | Value |\n'
          '| :--- | :--- |\n'
          '| **Current Base Amount** | ₹${_formatCurrency(amount)} |\n'
          '| **Assumed Inflation Rate** | ${inflRate.toStringAsFixed(1)}% p.a. |\n'
          '| **Time Horizon** | ${years.toStringAsFixed(0)} years |\n'
          '| **Equivalent Future Cost** | **₹${_formatCurrency(futureCostOfLiving)}** |\n'
          '| **Real Purchasing Power Remaining** | **₹${_formatCurrency(purchasingPower)}** |\n\n'
          '⚠️ Keeping money solely in bank savings or low-yield FDs guarantees purchasing power erosion. Equities and Sovereign Gold are essential inflation hedges.';
    }

    // 7. Tax Comparison (initial or sequential follow-up)
    if (lower.contains('tax') || (_lastCalcType == 'tax' && _isFollowUpQuery(lower))) {
      _lastCalcType = 'tax';
      final income = _extractAmount(query) ?? _lastIncome ?? 1200000.0;
      _lastIncome = income;
      final sec80C = lower.contains('80c') ? (_extractAmountAfterKeyword(query, '80c') ?? 150000.0) : 150000.0;
      final sec80D = lower.contains('80d') ? (_extractAmountAfterKeyword(query, '80d') ?? 25000.0) : 25000.0;
      final nps = lower.contains('nps') ? (_extractAmountAfterKeyword(query, 'nps') ?? 50000.0) : 50000.0;

      return _calculateTaxRegimesComparison(income, sec80C, sec80D, nps);
    }

    // 8. FIRE (initial or sequential follow-up)
    if (lower.contains('fire') || (_lastCalcType == 'fire' && _isFollowUpQuery(lower))) {
      _lastCalcType = 'fire';
      final monthlyExp = _extractAmount(query) ?? _lastMonthlyExpenses ?? 50000.0;
      _lastMonthlyExpenses = monthlyExp;
      final annualExp = monthlyExp * 12;

      final leanFire = annualExp * 20;
      final standardFire = annualExp * 25; // 4% rule
      final fatFire = annualExp * 33; // 3% rule

      return '### 🔥 FIRE (Financial Independence Retire Early) Analysis\n\n'
          'Based on estimated monthly expenses of **₹${_formatCurrency(monthlyExp)}** (Annual: **₹${_formatCurrency(annualExp)}**):\n\n'
          '| FIRE Tier | Multiplier | Required Corpus | Safe Withdrawal Rate |\n'
          '| :--- | :--- | :--- | :--- |\n'
          '| **Lean FIRE** (Minimalist) | 20x | **₹${_formatCurrency(leanFire)}** | 5.0% |\n'
          '| **Standard FIRE** (4% Rule) | 25x | **₹${_formatCurrency(standardFire)}** | 4.0% |\n'
          '| **Fat FIRE** (Abundant/Luxury) | 33x | **₹${_formatCurrency(fatFire)}** | 3.0% |\n\n'
          '📊 **Roadmap to ₹${_formatCurrency(standardFire)}**:\n'
          '• A monthly SIP of **₹25,000** at 12% CAGR reaches standard FIRE in **~20 years**.\n'
          '• A monthly SIP of **₹50,000** at 12% CAGR reaches standard FIRE in **~14 years**.\n'
          '• Ensure you have term insurance and health cover before starting aggressive equity accumulation.';
    }

    // 9. Emergency Fund Status
    if (lower.contains('emergency fund') || (lower.contains('emergency') && lower.contains('savings'))) {
      final monthlyExp = _extractAmount(query) ?? 40000.0;
      final months3 = monthlyExp * 3;
      final months6 = monthlyExp * 6;
      final months12 = monthlyExp * 12;

      return '### 🛡️ Emergency Fund Blueprint\n\n'
          'Based on monthly expenses of **₹${_formatCurrency(monthlyExp)}**:\n\n'
          '| Safety Level | Months Covered | Target Fund | Recommended Placement |\n'
          '| :--- | :--- | :--- | :--- |\n'
          '| **Tier 1: Basic Safety** | 3 Months | **₹${_formatCurrency(months3)}** | High-yield Savings Account |\n'
          '| **Tier 2: Solid Cushion** | 6 Months | **₹${_formatCurrency(months6)}** | 50% Savings + 50% Sweep-in FD |\n'
          '| **Tier 3: Sovereign Armor** | 12 Months | **₹${_formatCurrency(months12)}** | Savings + Arbitrage / Liquid Funds |\n\n'
          '💡 **Rule**: Never invest your emergency fund in equities, crypto, or locked products. Liquidity and capital safety are paramount.';
    }

    // 10. FD / RD Maturity
    if (lower.contains('fd') || lower.contains('fixed deposit')) {
      final principal = _extractAmount(query) ?? 100000.0;
      final rate = _extractPercentage(query) ?? 7.1;
      final months = _extractDurationMonths(query) ?? 36;

      final res = FinancialCalculator.calculateFD(
        principal: principal,
        rate: rate,
        tenureMonths: months,
      );

      final maturity = (res['maturity_amount'] as num).toDouble();
      final interest = (res['interest_earned'] as num).toDouble();
      final years = (months / 12).toStringAsFixed(months % 12 == 0 ? 0 : 1);

      return '### 🏦 Fixed Deposit (FD) Maturity Calculation\n\n'
          '| Parameter | Value |\n'
          '| :--- | :--- |\n'
          '| **Deposit Principal** | ₹${_formatCurrency(principal)} |\n'
          '| **Interest Rate** | ${rate.toStringAsFixed(2)}% p.a. (Quarterly Compounded) |\n'
          '| **Tenure** | $years years ($months months) |\n'
          '| **Total Interest Earned** | <font color="#10B981">+₹${_formatCurrency(interest)}</font> |\n'
          '| **Maturity Value** | **₹${_formatCurrency(maturity)}** |\n\n'
          '💡 **Note**: Senior citizens in India receive an additional ~0.50% interest benefit on bank FDs.';
    }

    return null;
  }

  String _calculateStepUpSIP(double monthly, double stepUpPct, double rate, int years) {
    double totalInvested = 0;
    double corpus = 0;
    double currentMonthly = monthly;
    final monthlyRate = rate / 1200;

    for (int y = 0; y < years; y++) {
      for (int m = 0; m < 12; m++) {
        totalInvested += currentMonthly;
        corpus = (corpus + currentMonthly) * (1 + monthlyRate);
      }
      currentMonthly += currentMonthly * (stepUpPct / 100);
    }

    final wealthGained = corpus - totalInvested;

    return '### 🚀 Step-Up SIP Investment Calculation\n\n'
        '| Parameter | Value |\n'
        '| :--- | :--- |\n'
        '| **Initial Monthly Contribution** | ₹${_formatCurrency(monthly)} |\n'
        '| **Annual Step-Up Increment** | ${stepUpPct.toStringAsFixed(1)}% per year |\n'
        '| **Investment Duration** | $years years (${years * 12} months) |\n'
        '| **Expected Annual Return** | ${rate.toStringAsFixed(1)}% CAGR |\n'
        '| **Total Capital Invested** | **₹${_formatCurrency(totalInvested)}** |\n'
        '| **Wealth Gained (Returns)** | <font color="#10B981">+₹${_formatCurrency(wealthGained)}</font> |\n'
        '| **Total Future Corpus** | **₹${_formatCurrency(corpus)}** |\n\n'
        '🏆 **Power of Step-Up**: By increasing your SIP alongside annual salary raises, your wealth compounds at more than **2.2x** compared to a flat SIP!';
  }

  String _calculateTaxRegimesComparison(double income, double sec80C, double sec80D, double nps) {
    // 1. New Tax Regime (FY 2025-26 / AY 2026-27 Slabs)
    // Slabs: 0-4L: Nil, 4L-8L: 5%, 8L-12L: 10%, 12L-16L: 15%, 16L-20L: 20%, 20L-24L: 25%, >24L: 30%
    // Standard Deduction: ₹75,000. Rebate u/s 87A up to ₹12 Lakh (no tax up to 12.75L with std deduction)
    final newStdDeduction = 75000.0;
    final newTaxableIncome = math.max(0.0, income - newStdDeduction);
    double newTax = 0.0;

    if (newTaxableIncome <= 1200000) {
      newTax = 0.0; // 87A Rebate applies fully
    } else {
      if (newTaxableIncome > 2400000) {
        newTax += (newTaxableIncome - 2400000) * 0.30;
        newTax += 400000 * 0.25;
        newTax += 400000 * 0.20;
        newTax += 400000 * 0.15;
        newTax += 400000 * 0.10;
        newTax += 400000 * 0.05;
      } else if (newTaxableIncome > 2000000) {
        newTax += (newTaxableIncome - 2000000) * 0.25;
        newTax += 400000 * 0.20;
        newTax += 400000 * 0.15;
        newTax += 400000 * 0.10;
        newTax += 400000 * 0.05;
      } else if (newTaxableIncome > 1600000) {
        newTax += (newTaxableIncome - 1600000) * 0.20;
        newTax += 400000 * 0.15;
        newTax += 400000 * 0.10;
        newTax += 400000 * 0.05;
      } else if (newTaxableIncome > 1200000) {
        newTax += (newTaxableIncome - 1200000) * 0.15;
        newTax += 400000 * 0.10;
        newTax += 400000 * 0.05;
      }
    }
    final newCess = newTax * 0.04;
    final totalNewTax = (newTax + newCess).roundToDouble();

    // 2. Old Tax Regime
    // Std Deduction: ₹50,000. 80C up to 1.5L, 80D up to 25k, NPS 80CCD(1B) up to 50k
    final oldStdDeduction = 50000.0;
    final totalDeductions = oldStdDeduction + math.min(150000.0, sec80C) + math.min(25000.0, sec80D) + math.min(50000.0, nps);
    final oldTaxableIncome = math.max(0.0, income - totalDeductions);
    double oldTax = 0.0;

    if (oldTaxableIncome <= 500000) {
      oldTax = 0.0; // 87A rebate under old regime
    } else {
      if (oldTaxableIncome > 1000000) {
        oldTax += (oldTaxableIncome - 1000000) * 0.30;
        oldTax += 500000 * 0.20;
        oldTax += 250000 * 0.05;
      } else if (oldTaxableIncome > 500000) {
        oldTax += (oldTaxableIncome - 500000) * 0.20;
        oldTax += 250000 * 0.05;
      } else if (oldTaxableIncome > 250000) {
        oldTax += (oldTaxableIncome - 250000) * 0.05;
      }
    }
    final oldCess = oldTax * 0.04;
    final totalOldTax = (oldTax + oldCess).roundToDouble();

    final diff = (totalOldTax - totalNewTax).abs();
    final betterRegime = totalNewTax <= totalOldTax ? 'New Tax Regime' : 'Old Tax Regime';
    final savings = _formatCurrency(diff);

    return '### 📑 Old vs New Tax Regime Comparison (FY 2025-26)\n\n'
        '| Metric | New Tax Regime (Default) | Old Tax Regime |\n'
        '| :--- | :--- | :--- |\n'
        '| **Gross Annual Income** | ₹${_formatCurrency(income)} | ₹${_formatCurrency(income)} |\n'
        '| **Standard Deduction** | ₹75,000 | ₹50,000 |\n'
        '| **Chapter VI-A (80C/80D/NPS)** | Nil (Simpler) | ₹${_formatCurrency(totalDeductions - oldStdDeduction)} |\n'
        '| **Net Taxable Income** | ₹${_formatCurrency(newTaxableIncome)} | ₹${_formatCurrency(oldTaxableIncome)} |\n'
        '| **Net Tax Payable (incl. Cess)** | **₹${_formatCurrency(totalNewTax)}** | **₹${_formatCurrency(totalOldTax)}** |\n\n'
        '🏆 **Verdict**: **$betterRegime** is better for you, saving you **₹$savings** in taxes!\n\n'
        '💡 In the New Regime, income up to **₹12,75,000** has effectively **ZERO tax** due to Section 87A rebate & standard deduction.';
  }

  // ==================== 4. DATABASE & SPENDING QUERIES ====================

  bool _isDataQuery(String lower) {
    return lower.contains('spend') ||
        lower.contains('expense') ||
        lower.contains('income') ||
        lower.contains('balance') ||
        lower.contains('budget') ||
        lower.contains('goal') ||
        lower.contains('transaction') ||
        lower.contains('khata') ||
        lower.contains('split') ||
        lower.contains('owe') ||
        lower.contains('net worth') ||
        lower.contains('summary') ||
        lower.contains('food') ||
        lower.contains('shopping') ||
        lower.contains('travel') ||
        lower.contains('bills') ||
        lower.contains('history') ||
        lower.contains('kharcha') ||
        lower.contains('kamai') ||
        lower.contains('paisa') ||
        lower.contains('afford') ||
        lower.contains('can i buy') ||
        lower.contains('should i buy') ||
        lower.contains('swiggy') ||
        lower.contains('zomato') ||
        lower.contains('uber') ||
        lower.contains('blinkit') ||
        lower.contains('amazon');
  }

  Future<String?> _processDatabaseQuery(String query, String lower, String userId) async {
    // 0. Affordability Evaluation (e.g. "Can I buy iPhone for 80000", "Can I afford a trip of 40k")
    if (lower.contains('afford') || lower.contains('can i buy') || lower.contains('should i buy') || lower.contains('khareed')) {
      final targetAmount = _extractAmount(query) ?? 50000.0;
      final txList = await _safeGetTransactions(limit: 200);

      double monthlyInc = 0;
      double monthlyExp = 0;
      for (final tx in txList) {
        final amt = (tx['amount'] as num?)?.toDouble() ?? 0.0;
        if (tx['type'] == 'income') {
          monthlyInc += amt;
        } else {
          monthlyExp += amt;
        }
      }

      final surplus = math.max(0.0, monthlyInc - monthlyExp);
      final buffer = StringBuffer();
      buffer.writeln('### ⚖️ Affordability & Cashflow Evaluation\n');
      buffer.writeln('Evaluating target purchase of **₹${_formatCurrency(targetAmount)}**:\n');

      if (monthlyInc > 0) {
        buffer.writeln('• **Tracked Monthly Inflow**: ₹${_formatCurrency(monthlyInc)}');
        buffer.writeln('• **Tracked Monthly Outflow**: ₹${_formatCurrency(monthlyExp)}');
        buffer.writeln('• **Net Monthly Surplus**: **₹${_formatCurrency(surplus)}**\n');

        if (surplus >= targetAmount) {
          buffer.writeln('✅ **Verdict**: **Comfortably Affordable in 1 Month** without debt.');
          buffer.writeln('Your current monthly surplus (₹${_formatCurrency(surplus)}) exceeds the cost.');
        } else if (surplus > 0) {
          final monthsNeeded = (targetAmount / surplus).ceil();
          buffer.writeln('⏳ **Verdict**: **Achievable via Goal Allocation in ~$monthsNeeded Month(s)**.');
          buffer.writeln('Setting aside ₹${_formatCurrency(surplus)}/month allows you to purchase this completely cash-flow funded without dipping into emergency reserves.');
        } else {
          buffer.writeln('⚠️ **Caution**: Outflows currently match or exceed recorded inflows. Prioritize building an emergency safety cushion before making large discretionary purchases.');
        }
      } else {
        buffer.writeln('• **Cost**: ₹${_formatCurrency(targetAmount)}');
        buffer.writeln('• **Suggested Strategy**: Allocate **₹${_formatCurrency(targetAmount / 6)}/month** across 6 months in a recurring deposit/liquid fund to fund this purchase with zero debt.');
      }
      return buffer.toString().trim();
    }

    // A. Transactions / Spending / Categories / Merchants
    if (lower.contains('spend') || lower.contains('expense') || lower.contains('transaction') || lower.contains('summary') || lower.contains('kharcha') || lower.contains('food') || lower.contains('shopping') || lower.contains('travel') || lower.contains('swiggy') || lower.contains('zomato') || lower.contains('uber') || lower.contains('blinkit') || lower.contains('amazon')) {
      final txList = await _safeGetTransactions(limit: 300);

      if (txList.isEmpty) {
        return '### 📊 Financial Vault Status\n\n'
            'You have no recorded transactions yet. Once you add expenses, import bank statements, or track SMS transactions, I will provide live category breakdowns, daily trends, and spending velocity analysis.';
      }

      // Check for specific category/merchant filter
      String? filterTag;
      final merchantKeywords = ['swiggy', 'zomato', 'uber', 'ola', 'blinkit', 'zepto', 'amazon', 'flipkart', 'starbucks', 'dmart', 'airtel', 'netflix'];
      for (final m in merchantKeywords) {
        if (lower.contains(m)) {
          filterTag = m;
          break;
        }
      }

      if (filterTag == null) {
        if (lower.contains('food') || lower.contains('dining')) {
          filterTag = 'Food';
        } else if (lower.contains('shopping')) {
          filterTag = 'Shopping';
        } else if (lower.contains('travel') || lower.contains('transport')) {
          filterTag = 'Transport';
        } else if (lower.contains('grocery') || lower.contains('groceries')) {
          filterTag = 'Groceries';
        } else if (lower.contains('bills') || lower.contains('utility') || lower.contains('electricity')) {
          filterTag = 'Utilities';
        }
      }

      if (filterTag != null) {
        double categoryTotal = 0;
        int count = 0;
        final matchingList = <Map<String, dynamic>>[];

        for (final tx in txList) {
          final cat = tx['category']?.toString() ?? '';
          final desc = tx['description']?.toString() ?? '';
          if (cat.toLowerCase().contains(filterTag.toLowerCase()) || desc.toLowerCase().contains(filterTag.toLowerCase())) {
            final amt = (tx['amount'] as num?)?.toDouble() ?? 0.0;
            categoryTotal += amt;
            count++;
            matchingList.add(tx);
          }
        }

        final buffer = StringBuffer();
        buffer.writeln('### 🔍 Spending Breakdown: ${filterTag.toUpperCase()}\n');
        buffer.writeln('• **Total Spent**: **₹${_formatCurrency(categoryTotal)}**');
        buffer.writeln('• **Transaction Count**: $count entry/entries');
        if (count > 0) {
          buffer.writeln('• **Average Ticket Size**: ₹${_formatCurrency(categoryTotal / count)}\n');
          buffer.writeln('**Recent Matches**:');
          for (final tx in matchingList.take(4)) {
            final desc = tx['description'] ?? filterTag;
            final amt = (tx['amount'] as num?)?.toDouble() ?? 0.0;
            final date = tx['date'] != null ? tx['date'].toString().substring(0, 10) : 'Recent';
            buffer.writeln('• `₹${_formatCurrency(amt)}` — $desc ($date)');
          }
        } else {
          buffer.writeln('\nNo matching transactions found in your records for "$filterTag".');
        }
        return buffer.toString().trim();
      }

      double totalExpense = 0;
      double totalIncome = 0;
      final Map<String, double> categoryTotals = {};

      for (final tx in txList) {
        final amt = (tx['amount'] as num?)?.toDouble() ?? 0.0;
        final type = tx['type']?.toString().toLowerCase() ?? 'expense';
        final cat = tx['category']?.toString() ?? 'Other';

        if (type == 'income') {
          totalIncome += amt;
        } else {
          totalExpense += amt;
          categoryTotals[cat] = (categoryTotals[cat] ?? 0.0) + amt;
        }
      }

      final sortedCategories = categoryTotals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

      final buffer = StringBuffer();
      buffer.writeln('### 📊 Your Spending & Vault Analysis\n');
      buffer.writeln('• **Total Tracked Income**: ₹${_formatCurrency(totalIncome)}');
      buffer.writeln('• **Total Tracked Expenses**: ₹${_formatCurrency(totalExpense)}');
      final netSavings = totalIncome - totalExpense;
      buffer.writeln('• **Net Balance/Surplus**: **₹${_formatCurrency(netSavings)}**\n');

      if (sortedCategories.isNotEmpty) {
        buffer.writeln('**Top Spending Categories**:');
        for (final entry in sortedCategories.take(5)) {
          final pct = totalExpense > 0 ? ((entry.value / totalExpense) * 100).toStringAsFixed(1) : '0';
          buffer.writeln('• **${entry.key}**: ₹${_formatCurrency(entry.value)} ($pct%)');
        }
      }

      buffer.writeln('\n**Recent Transactions**:');
      for (final tx in txList.take(4)) {
        final desc = tx['description'] ?? 'Item';
        final amt = (tx['amount'] as num?)?.toDouble() ?? 0.0;
        final type = tx['type'] ?? 'expense';
        final sign = type == 'income' ? '+' : '-';
        buffer.writeln('• `$sign₹${_formatCurrency(amt)}` — $desc (${tx['category'] ?? 'General'})');
      }

      return buffer.toString().trim();
    }

    // B. Budgets
    if (lower.contains('budget')) {
      final budgets = await _safeGetBudgets();
      if (budgets.isEmpty) {
        return '### 🎯 Budget Status\n\nYou haven\'t set any category budgets yet. Try asking:\n• *"Set monthly budget of ₹6000 for Food"*\n• *"Create budget ₹3000 for Entertainment"*';
      }

      final buffer = StringBuffer();
      buffer.writeln('### 🎯 Your Category Budgets\n');
      for (final b in budgets) {
        final cat = b['category'] ?? 'General';
        final limit = (b['amount'] as num?)?.toDouble() ?? 0.0;
        final spent = (b['spent'] as num?)?.toDouble() ?? 0.0;
        final pct = limit > 0 ? ((spent / limit) * 100).clamp(0, 100).toInt() : 0;
        final remaining = math.max(0.0, limit - spent);

        final bar = _renderProgressBar(pct);
        buffer.writeln('**$cat** ($bar $pct%)');
        buffer.writeln('• Spent: ₹${_formatCurrency(spent)} / Limit: ₹${_formatCurrency(limit)} (Remaining: **₹${_formatCurrency(remaining)}**)\n');
      }
      return buffer.toString().trim();
    }

    // C. Goals
    if (lower.contains('goal')) {
      final goals = await _safeGetGoals();
      if (goals.isEmpty) {
        return '### 🏆 Savings Goals\n\nNo active savings goals found. Set one now by typing:\n• *"Create savings goal Emergency Fund ₹1,00,000 by Dec"*\n• *"Set goal iPhone ₹80,000"*';
      }

      final buffer = StringBuffer();
      buffer.writeln('### 🏆 Your Savings Goals\n');
      for (final g in goals) {
        final name = g['name'] ?? 'Goal';
        final target = (g['target_amount'] as num?)?.toDouble() ?? 0.0;
        final current = (g['current_amount'] as num?)?.toDouble() ?? 0.0;
        final pct = target > 0 ? ((current / target) * 100).clamp(0, 100).toInt() : 0;
        final remaining = math.max(0.0, target - current);

        final bar = _renderProgressBar(pct);
        buffer.writeln('**$name** ($bar $pct%)');
        buffer.writeln('• Saved: ₹${_formatCurrency(current)} of ₹${_formatCurrency(target)} (Remaining: **₹${_formatCurrency(remaining)}**)\n');
      }
      return buffer.toString().trim();
    }

    // D. Khata & Split
    if (lower.contains('khata') || lower.contains('split') || lower.contains('owe') || lower.contains('lent') || lower.contains('borrowed') || lower.contains('udhar')) {
      final khataEntries = await _safeGetKhataEntries();
      if (khataEntries.isEmpty) {
        return '### 🤝 Khata & Split Book\n\nYour Khata is currently settled! No pending receivables or payables recorded. You can add entries anytime in the **Split & Khata** tab.';
      }

      double totalLent = 0;
      double totalBorrowed = 0;
      final buffer = StringBuffer();
      buffer.writeln('### 🤝 Khata Summary\n');

      for (final k in khataEntries) {
        final name = k['person_name'] ?? 'Person';
        final amt = (k['amount'] as num?)?.toDouble() ?? 0.0;
        final type = k['type'] ?? 'lent';
        final isSettled = (k['is_settled'] == 1);

        if (!isSettled) {
          if (type == 'lent') {
            totalLent += amt;
            buffer.writeln('• 🟢 **$name** owes you: **₹${_formatCurrency(amt)}** (${k['note'] ?? 'Lent'})');
          } else {
            totalBorrowed += amt;
            buffer.writeln('• 🔴 You owe **$name**: **₹${_formatCurrency(amt)}** (${k['note'] ?? 'Borrowed'})');
          }
        }
      }

      buffer.writeln('\n**Net Khata Balance**:');
      buffer.writeln('• Total to receive: **₹${_formatCurrency(totalLent)}**');
      buffer.writeln('• Total to pay: **₹${_formatCurrency(totalBorrowed)}**');
      final net = totalLent - totalBorrowed;
      buffer.writeln('• Net Position: **${net >= 0 ? '+' : '-'}₹${_formatCurrency(net.abs())}**');

      return buffer.toString().trim();
    }

    return null;
  }

  // ==================== 5. FINANCIAL ADVISORY & SOVEREIGN DIRECTORY ====================

  Future<String?> _processFinancialAdvisory(String query, String lower, String userId) async {
    final txList = await _safeGetTransactions(limit: 100);
    double totalExp = 0;
    double totalInc = 0;
    for (final tx in txList) {
      final amt = (tx['amount'] as num?)?.toDouble() ?? 0.0;
      if (tx['type'] == 'income') {
        totalInc += amt;
      } else {
        totalExp += amt;
      }
    }

    // 1. 50/30/20 Budgeting Rule
    if (lower.contains('50/30/20') || lower.contains('50 30 20') || (lower.contains('budget') && (lower.contains('rule') || lower.contains('principle') || lower.contains('formula')))) {
      final baseIncome = totalInc > 0 ? totalInc : (totalExp > 0 ? totalExp * 1.3 : 50000.0);
      final needs = baseIncome * 0.50;
      final wants = baseIncome * 0.30;
      final savings = baseIncome * 0.20;

      return '### 📐 50/30/20 Budgeting Principle for Your Profile\n\n'
          'Based on an estimated monthly income base of **₹${_formatCurrency(baseIncome)}**:\n\n'
          '1. **50% Needs (₹${_formatCurrency(needs)})**:\n'
          '   - Rent / EMI, groceries, electricity, essential bills, medication.\n'
          '2. **30% Wants (₹${_formatCurrency(wants)})**:\n'
          '   - Dining out, weekend shopping, travel, entertainment, subscriptions.\n'
          '3. **20% Savings & Debt Elimination (₹${_formatCurrency(savings)})**:\n'
          '   - Mutual fund SIPs, emergency fund buffer, PPF, extra debt principal paydown.\n\n'
          '📊 *Your currently tracked monthly expenses stand at **₹${_formatCurrency(totalExp)}**.*';
    }

    // 2. Sovereign Gold Bonds (SGB)
    if (lower.contains('sgb') || lower.contains('sovereign gold bond')) {
      return '### 🪙 Sovereign Gold Bonds (SGB) — Complete Breakdown\n\n'
          '| Feature | Details |\n'
          '| :--- | :--- |\n'
          '| **Issuer** | Reserve Bank of India (RBI) on behalf of Government of India |\n'
          '| **Fixed Coupon Interest** | **2.50% per annum** (paid semi-annually directly to bank account) |\n'
          '| **Tenure** | **8 Years** (with exit option from 5th year onwards) |\n'
          '| **Tax Advantage** | **100% Capital Gains Tax EXEMPT** if held until 8-year maturity |\n'
          '| **Storage & Purity** | Held in Demat/RBI Certificate form — Zero making charges, zero storage fees, 999 purity guarantee |\n\n'
          '💡 **Why SGB beats Physical Gold**: You earn regular 2.5% cashflow plus complete appreciation of 24K gold with **zero capital gains tax** at redemption.';
    }

    // 3. Public Provident Fund (PPF)
    if (lower.contains('ppf') || lower.contains('public provident fund')) {
      return '### 🏦 Public Provident Fund (PPF) — Key Rules & Benefits\n\n'
          '| Parameter | Value / Condition |\n'
          '| :--- | :--- |\n'
          '| **Current Interest Rate** | **7.10% p.a.** (Compounded annually, sovereign guaranteed) |\n'
          '| **Tenure** | **15 Years** (Extendable in blocks of 5 years with or without contributions) |\n'
          '| **Deposit Limits** | Min: **₹500/year** | Max: **₹1,50,000/year** |\n'
          '| **Tax Status** | **EEE (Exempt-Exempt-Exempt)**: Deposit exempt u/s 80C, interest earned is 100% tax-free, maturity amount is 100% tax-free |\n'
          '| **Loan & Partial Withdrawal** | Loan available from 3rd to 6th FY; partial withdrawals allowed from 7th FY |\n\n'
          '💡 **Pro-Tip**: Deposit before the **5th of every month** to earn interest for that entire calendar month!';
    }

    // 4. National Pension System (NPS)
    if (lower.contains('nps') || lower.contains('national pension') || lower.contains('80ccd')) {
      return '### 🛡️ National Pension System (NPS) & Section 80CCD\n\n'
          '| Feature | Tier 1 (Pension Account) | Tier 2 (Investment Account) |\n'
          '| :--- | :--- | :--- |\n'
          '| **Lock-in** | Locked until Age 60 | No lock-in (Liquid withdrawals) |\n'
          '| **Tax Deduction 80CCD(1B)** | **Additional ₹50,000 deduction** over & above the ₹1.5L 80C limit | Nil tax deduction |\n'
          '| **Employer 80CCD(2)** | Up to 10% (14% govt) of Basic+DA deduction without ₹1.5L limit | Nil |\n'
          '| **Asset Allocation** | Up to **75% in Equity (E)**, Corporate Bonds (C), Govt Securities (G) | Flexible choices |\n'
          '| **Maturity at 60** | **60% Tax-Free Lumpsum** + 40% mandatory Annuity for monthly pension | Fully taxable at slab rates |\n\n'
          '💡 **Tax Alpha**: Investing ₹50,000 annually in NPS Tier 1 saves up to **₹15,600/year in tax** in the 30% tax bracket.';
    }

    // 5. Sukanya Samriddhi Yojana (SSY)
    if (lower.contains('sukanya') || lower.contains('ssy')) {
      return '### 🌸 Sukanya Samriddhi Yojana (SSY) — Sovereign Girl Child Scheme\n\n'
          '| Feature | Guidelines |\n'
          '| :--- | :--- |\n'
          '| **Eligibility** | Girl child below **10 years of age** (Max 2 accounts per family) |\n'
          '| **Current Interest Rate** | **8.20% p.a.** (One of the highest sovereign fixed-income yields in India) |\n'
          '| **Deposit Limits** | Min: ₹250/year | Max: **₹1,50,000/year** (eligible for 80C tax deduction) |\n'
          '| **Deposit Period** | 15 years from the date of account opening |\n'
          '| **Maturity Period** | **21 years** from opening (or upon marriage after age 18) |\n'
          '| **Tax Status** | **EEE**: 100% Tax-free contributions, interest, and maturity corpus |\n\n'
          '💡 Maxing out ₹1.5L/year in SSY over 15 years yields **~₹70 Lakhs+ completely tax-free** upon 21-year maturity.';
    }

    // 6. PM MUDRA Loan Scheme
    if (lower.contains('mudra') || lower.contains('pm mudra')) {
      return '### 💼 Pradhan Mantri MUDRA Yojana (PMMY) — Micro-Enterprise Loans\n\n'
          'Collateral-free business loans for manufacturing, trading, and service enterprises across 4 categories:\n\n'
          '1. **Shishu Category**: Loans up to **₹50,000** (for startups, micro vendors, initial equipment).\n'
          '2. **Kishore Category**: Loans from **₹50,000 to ₹5,00,000** (for expanding operations, inventory).\n'
          '3. **Tarun Category**: Loans from **₹5,00,000 to ₹10,00,000** (for established small businesses).\n'
          '4. **Tarun Plus (Budget 2024-25)**: Loans up to **₹20,00,000** for entrepreneurs who previously cleared Tarun loans.\n\n'
          '• **Collateral**: Nil (Covered under Credit Guarantee Scheme CGFMU).\n'
          '• **Where to apply**: Any public sector bank, private commercial bank, RRB, or the official *Udyamimitra* portal.';
    }

    // 7. PMEGP / Stand-Up India / PM SVANidhi
    if (lower.contains('pmegp') || lower.contains('stand up india') || lower.contains('svanidhi')) {
      return '### 🏭 Government Entrepreneurship & Subsidy Schemes\n\n'
          '• **PMEGP (Prime Minister Employment Generation Programme)**:\n'
          '  - Project limits: Up to **₹50 Lakhs** (Manufacturing) and **₹20 Lakhs** (Services).\n'
          '  - **Government Subsidy**: 15% to 35% margin money subsidy on project cost.\n\n'
          '• **Stand-Up India**:\n'
          '  - Bank loans from **₹10 Lakh to ₹1 Crore** for SC/ST and Women entrepreneurs.\n\n'
          '• **PM SVANidhi**:\n'
          '  - Micro-credit for street vendors up to **₹10,000 (1st tranche)**, **₹20,000 (2nd)**, and **₹50,000 (3rd)** with 7% interest subsidy on timely UPI repayment.';
    }

    // 8. Term Insurance vs ULIP / Endowment
    if (lower.contains('term insurance') || lower.contains('ulip') || (lower.contains('insurance') && lower.contains('investment')) || lower.contains('lic policy')) {
      return '### 🛡️ Pure Term Insurance vs ULIP / Endowment Policies\n\n'
          '| Feature | Pure Term Life Insurance | ULIP / Endowment Policy |\n'
          '| :--- | :--- | :--- |\n'
          '| **Primary Objective** | **100% Risk Protection & Family Security** | Confused mix of low cover + low return |\n'
          '| **Life Cover for ₹10k/yr** | **₹1.0 to ₹1.5 Crore** cover | Only ~₹10 to ₹15 Lakhs cover |\n'
          '| **Historical Returns** | Nil (Pure Risk Cover) | 4.5% - 6.5% CAGR (Lagging inflation) |\n'
          '| **Agent Commissions** | Minimal (Direct online purchase) | Heavy upfront charges (up to 20-30% in year 1) |\n\n'
          '🏆 **Golden Sovereign Rule: Buy Term, Invest the Rest (BTIR)**:\n'
          '1. Buy a **Pure Term Plan** with cover equal to **15x - 20x your annual income** until age 60-65.\n'
          '2. Invest the remaining money into **Direct Nifty 50 Index Mutual Funds** — compounding at 12-14% CAGR.';
    }

    // 9. CIBIL & Credit Score Improvement
    if (lower.contains('cibil') || lower.contains('credit score') || lower.contains('credit rating')) {
      return '### 📈 Step-by-Step Roadmap to Reach a 750+ CIBIL Score\n\n'
          '1. **Credit Utilization Ratio (CUR) < 30%**:\n'
          '   - If your credit card limit is ₹1,00,000, keep total monthly billing under **₹30,000**.\n'
          '2. **100% On-Time Repayments**:\n'
          '   - A single 30-day delayed payment can drop your score by 40-70 points. Set up auto-debit for *Total Due* (never *Minimum Due*).\n'
          '3. **Maintain Healthy Credit Mix**:\n'
          '   - Balanced ratio of secured (home/auto loan) and unsecured (credit card/personal loan) debt.\n'
          '4. **Avoid Frequent Hard Inquiries**:\n'
          '   - Do not apply for multiple credit cards/loans within a 60-day window.\n'
          '5. **Retain Oldest Credit Cards**:\n'
          '   - The length of credit history accounts for ~15% of your CIBIL calculation.';
    }

    // 10. Direct vs Regular Mutual Funds
    if ((lower.contains('direct') && lower.contains('regular')) || (lower.contains('mutual fund') && (lower.contains('difference') || lower.contains('distributor')))) {
      return '### 🚀 Direct Plans vs Regular Mutual Fund Plans\n\n'
          '| Aspect | Direct Mutual Fund | Regular Mutual Fund |\n'
          '| :--- | :--- | :--- |\n'
          '| **Intermediary** | Invest directly with AMC / Zero commission platform | Invested via Broker / Bank / Agent |\n'
          '| **Expense Ratio (TER)** | Lower (e.g. 0.15% - 0.40%) | Higher (e.g. 1.00% - 1.75%) |\n'
          '| **Commission Drag** | **Zero Commission (0%)** | 0.75% to 1.50% deducted **every year** from your corpus |\n'
          '| **20-Year Impact** | **100% of wealth stays with you** | You lose **20% to 30% of total future corpus** to agent fees |\n\n'
          '💡 **Real Example**: A ₹15,000/month SIP over 20 years at 13% gross CAGR yields **~₹1.45 Crore** in Direct Plans vs **~₹1.15 Crore** in Regular Plans — a **₹30 Lakh loss** in commissions!';
    }

    // 11. Debt Avalanche vs Snowball
    if (lower.contains('debt') || lower.contains('avalanche') || lower.contains('snowball') || lower.contains('credit card debt')) {
      return '### 🎯 Debt Elimination Frameworks\n\n'
          '• **Avalanche Method (Highest Interest First — Mathematically Superior)**:\n'
          '  - Pay minimum on all loans, throw all surplus cash at the loan with the highest APR (e.g. Credit Card at 42%, Personal Loan at 16%).\n'
          '  - **Result**: Saves the absolute maximum amount in interest charges.\n\n'
          '• **Snowball Method (Smallest Balance First — Psychological Momentum)**:\n'
          '  - Pay minimum on all loans, clear the smallest absolute balance first (e.g. ₹15,000 phone EMI) regardless of interest rate.\n'
          '  - **Result**: Delivers rapid emotional wins and frees up monthly cashflow.';
    }

    // 12. Investment Asset Allocation with Parsed Rupee Figures
    if (lower.contains('invest') || lower.contains('mutual fund') || lower.contains('gold') || lower.contains('equity') || lower.contains('share market') || lower.contains('portfolio')) {
      final parsedAmount = _extractAmount(query);
      final surplus = parsedAmount ?? (totalInc > totalExp ? (totalInc - totalExp) : 20000.0);
      final equitySip = (surplus * 0.70).roundToDouble();
      final debtFund = (surplus * 0.20).roundToDouble();
      final goldSip = (surplus * 0.10).roundToDouble();

      return '### 💎 Sovereign 70 / 20 / 10 Asset Allocation Model\n\n'
          'Optimized distribution for monthly investable surplus of **₹${_formatCurrency(surplus)}**:\n\n'
          '1. **Equities & Index Funds (70% — ₹${_formatCurrency(equitySip)})**:\n'
          '   - 40% Nifty 50 Index Fund (Large-cap stability)\n'
          '   - 30% Flexi-cap / Mid-cap Active Fund (Alpha growth)\n'
          '2. **Fixed Income & Liquidity Buffer (20% — ₹${_formatCurrency(debtFund)})**:\n'
          '   - Arbitrage Funds / Liquid Funds / Multi-Asset debt bucket for capital safety.\n'
          '3. **Digital & Sovereign Gold (10% — ₹${_formatCurrency(goldSip)})**:\n'
          '   - Sovereign Gold Bonds (SGB) or Gold ETFs for geopolitical and currency inflation hedge.';
    }

    // 13. Health Insurance Super Top-up Strategy
    if (lower.contains('health insurance') || lower.contains('mediclaim') || lower.contains('super top up')) {
      return '### 🏥 Optimal Health Insurance Architecture\n\n'
          '• **Base Policy (₹5 Lakh to ₹10 Lakh Deductible)**:\n'
          '  - Comprehensive base health insurance with zero room rent capping, zero co-pay, and restored sum insured.\n'
          '• **Super Top-Up Cover (₹25 Lakh to ₹50 Lakh Cover with ₹5L-₹10L Deductible)**:\n'
          '  - Costs only ~₹3,000 to ₹5,000/year while giving you hospital cover up to **₹50 Lakhs** for critical surgeries and oncology.\n\n'
          '💡 *Never rely solely on corporate employer health insurance — if you switch jobs, you lose cover instantly.*';
    }

    // 14. Beginner Investor Roadmap
    if (lower.contains('beginner') || lower.contains('start investing') || lower.contains('where do i begin') || lower.contains('first time invest')) {
      return '### 🚀 Beginner 3-Step Wealth Blueprint\n\n'
          '1. **Safety Net First (Month 1-3)**:\n'
          '   - Build a **6-month Emergency Fund** in a High-Interest Savings Account / Liquid Fund.\n'
          '   - Buy **Pure Term Life Insurance** (15-20x annual income) + **₹25L Super Top-Up Health Insurance**.\n'
          '2. **Core Wealth Engine (Month 4+)**:\n'
          '   - Start a monthly **Direct SIP in a Nifty 50 Index Fund** (Large Cap) + **Flexi-Cap Active Fund**.\n'
          '3. **Automate & Step-Up**:\n'
          '   - Set auto-debit on salary day (1st to 5th of every month) and enable a **10% annual Step-Up** as salary grows.';
    }

    // 15. How to Save Money & Cut Expenses
    if (lower.contains('save money') || lower.contains('cut expense') || lower.contains('reduce spend') || lower.contains('save more') || lower.contains('overspending')) {
      return '### ✂️ High-Impact Expense Optimization Tactics\n\n'
          '• **The 48-Hour Cart Rule**: Wait 48 hours before purchasing any non-essential item > ₹2,000 to eliminate dopamine-driven impulse buys.\n'
          '• **Sub-Budget Envelopes**: Set hard monthly caps on Dining & Weekend Delivery (Swiggy/Zomato) — this is where 60% of lifestyle creep occurs.\n'
          '• **Audit Recurring Subscriptions**: Cancel unused OTT, gym, or SaaS apps. Switch active services to annual billing (saves 20-30%).\n'
          '• **Automate Savings First**: Transfer savings to investments on Day 1 of salary, then spend whatever remains.';
    }

    // 16. Prepay Loan vs Invest in SIP
    if (lower.contains('prepay') || lower.contains('close loan') || lower.contains('loan vs sip') || lower.contains('pay off loan')) {
      return '### ⚖️ Loan Prepayment vs Mutual Fund SIP\n\n'
          '• **Home Loan Rate**: ~8.50% (Post 24(b) tax benefit effective cost: **~7.2% to 7.8%**)\n'
          '• **Equity Mutual Fund CAGR**: Historical 12% to 14% (Post 12.5% LTCG tax: **~10.5% to 12.0%**)\n\n'
          '💡 **Smart Strategy**: Do NOT dump all cash into prepaying low-cost home loans. Pay regular EMIs and invest surplus in Direct Equity SIPs. Over 15 years, the compounding arbitrage creates a surplus that far exceeds the interest saved!';
    }

    // 17. Credit Cards: Rules & Traps
    if (lower.contains('credit card') && (lower.contains('good') || lower.contains('bad') || lower.contains('rule') || lower.contains('worth') || lower.contains('trap'))) {
      return '### 💳 Credit Card Golden Rules\n\n'
          '• **Rule #1: Always Pay Total Due (100% Auto-Debit)**: Never pay "Minimum Due". Revolving credit charges **36% to 45% APR** plus 18% GST on interest.\n'
          '• **Rule #2: Credit Utilization < 30%**: Keeps your CIBIL score consistently above 780.\n'
          '• **Rule #3: Treat It Like Cash**: Only spend money you already have in your savings account.\n'
          '• **Benefit**: When used correctly, you earn 2% to 5% net cashback/airmiles and a free 50-day interest-free liquidity buffer.';
    }

    return null;
  }

  // ==================== 7. CONVERSATIONAL SUMMARY ====================

  Future<String> _buildComprehensiveSummary(String userId, String userQuery) async {
    final txList = await _safeGetTransactions(limit: 100);
    double totalExp = 0;
    double totalInc = 0;
    for (final tx in txList) {
      final amt = (tx['amount'] as num?)?.toDouble() ?? 0.0;
      if (tx['type'] == 'income') {
        totalInc += amt;
      } else {
        totalExp += amt;
      }
    }
    final netSurplus = totalInc - totalExp;
    final lower = userQuery.toLowerCase().trim();

    // 1. Conversational Acknowledgments
    if (lower.contains('thank') || lower.contains('thx') || lower == 'ok' || lower == 'okay' || lower == 'great' || lower == 'awesome' || lower == 'cool' || lower == 'got it' || lower == 'nice') {
      return 'You got it! I am here 24/7 keeping your private financial ledger sharp and optimized. What calculation or analysis would you like to run next?';
    }

    // 2. Affordability / Purchase Simulation
    if (lower.contains('buy') || lower.contains('afford') || lower.contains('purchase') || lower.contains('trip') || lower.contains('vacation') || lower.contains('car') || lower.contains('bike') || lower.contains('phone')) {
      final targetAmount = _extractAmount(userQuery) ?? 25000.0;
      final monthlySurplus = netSurplus > 0 ? netSurplus : 15000.0;
      final monthsNeeded = (targetAmount / (monthlySurplus * 0.5)).ceil().clamp(1, 24);

      return '### ⚖️ Smart Affordability Assessment\n\n'
          'For a target purchase of **₹${_formatCurrency(targetAmount)}**:\n\n'
          '• **Current Monthly Surplus**: ~₹${_formatCurrency(monthlySurplus)}\n'
          '• **Recommended Strategy**: Allocate **₹${_formatCurrency((targetAmount / monthsNeeded).roundToDouble())}/month** across **$monthsNeeded month(s)** in a liquid fund / recurring deposit.\n'
          '• **Verdict**: Avoid high-interest EMI or BNPL loans. Fund this from dedicated monthly cashflow surplus with zero interest penalty.';
    }

    // 3. Financial Health & Ledger Diagnostics
    if (lower.contains('financial health') || lower.contains('how am i doing') || lower.contains('status') || lower.contains('summary')) {
      final savingsRate = totalInc > 0 ? (((totalInc - totalExp) / totalInc) * 100).round() : 0;
      return '### 🩺 Private Financial Health Report\n\n'
          '• **Total Inflow Recorded**: ₹${_formatCurrency(totalInc)}\n'
          '• **Total Outflow Recorded**: ₹${_formatCurrency(totalExp)}\n'
          '• **Net Monthly Surplus**: **₹${_formatCurrency(netSurplus)}**\n'
          '• **Savings Rate**: **$savingsRate%** ${savingsRate >= 30 ? "🟢 (Healthy)" : savingsRate > 0 ? "🟡 (Adequate - Target 30%+)" : "⚪ (Tracking in progress)"}\n\n'
          '💡 **Proactive Tip**: Maintain 6 months of expenses in an instant-access emergency fund before scaling equity exposure.';
    }

    // 4. Targeted Subject-Driven Answer
    return '### 💡 Financial Insight on "${userQuery.trim()}"\n\n'
        '• **Ledger Context**: Your current tracked net cashflow stands at **₹${_formatCurrency(netSurplus)}** (Income: ₹${_formatCurrency(totalInc)}, Expenses: ₹${_formatCurrency(totalExp)}).\n'
        '• **Actionable Principle**: For maximum compounding efficiency, keep fixed overheads under 50% of income, automate 20%–30% into low-cost Direct mutual funds, and review discretionary outflows weekly.\n\n'
        'Ask me any specific calculation (e.g. *"SIP of ₹10,000 for 15 yrs at 12%"* or *"Tax on 18 LPA income"*).';
  }


  // ==================== HELPERS ====================

  String _renderProgressBar(int pct) {
    final filled = (pct / 10).round().clamp(0, 10);
    return '█' * filled + '░' * (10 - filled);
  }

  double? _extractAmount(String query) {
    // 1. Explicit currency symbol
    final currencyMatch = RegExp(r'(?:₹|rs\.?|inr)\s*([0-9,]+(?:\.[0-9]+)?\s*(?:cr|crore|lakh|lac|l|k)?)\b', caseSensitive: false).firstMatch(query);
    if (currencyMatch != null) {
      return _parseAmountUnits(currencyMatch.group(0)!);
    }

    // 2. Explicit amount keywords
    final explicitAmountMatch = RegExp(r'(?:invest|investing|investment|sip\s+of|loan|principal|income|salary|amount|spent|paid|received|saved|expense\s+of|for\s+₹?)\s+([0-9,]+(?:\.[0-9]+)?\s*(?:cr|crore|lakh|lac|l|k)?)\b', caseSensitive: false).firstMatch(query);
    if (explicitAmountMatch != null) {
      return _parseAmountUnits(explicitAmountMatch.group(1)!);
    }

    // 3. Remove percentage tokens, duration tokens, and deduction tokens entirely
    final sanitized = query
        .replaceAll(RegExp(r'\b[0-9.]+\s*%(?:\s*(?:p\.?a\.?|per\s+annum|annual|return|interest|cagr))?\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'(?:rate|interest|return|cagr)\s*(?:is|of|at|=)?\s*[0-9.]+\s*%?', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b[0-9.]+\s*(?:year|years|yr|yrs|y|month|months|m)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'(?:tenure|duration|period)\s*(?:is|of|for|=)?\s*[0-9.]+\s*(?:year|years|yr|yrs|y|month|months|m)?\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b(?:80c|80d|80ccd|nps|section)\s*(?:deduction)?\s*(?:is|of|=)?\s*[0-9.]+\s*(?:k|lakh|lac|l|cr)?\b', caseSensitive: false), '');

    // Check for lakh / crore / k in sanitized remaining text
    final lakhMatch = RegExp(r'([0-9.]+)\s*(?:lakh|lac|l)\b', caseSensitive: false).firstMatch(sanitized);
    if (lakhMatch != null) {
      final num = double.tryParse(lakhMatch.group(1)!);
      if (num != null) return num * 100000;
    }

    final crMatch = RegExp(r'([0-9.]+)\s*(?:crore|cr)\b', caseSensitive: false).firstMatch(sanitized);
    if (crMatch != null) {
      final num = double.tryParse(crMatch.group(1)!);
      if (num != null) return num * 10000000;
    }

    final kMatch = RegExp(r'([0-9.]+)\s*k\b', caseSensitive: false).firstMatch(sanitized);
    if (kMatch != null) {
      final num = double.tryParse(kMatch.group(1)!);
      if (num != null) return num * 1000;
    }

    // Check for standalone numbers in sanitized text
    final rawMatch = RegExp(r'\b([0-9,]{3,}(?:\.[0-9]+)?)\b', caseSensitive: false).firstMatch(sanitized);
    if (rawMatch != null) {
      final str = rawMatch.group(1)!.replaceAll(',', '');
      final parsed = double.tryParse(str);
      if (parsed != null && parsed >= 100) return parsed;
    }

    return null;
  }

  double? _parseAmountUnits(String text) {
    final lakhMatch = RegExp(r'([0-9.]+)\s*(?:lakh|lac|l)\b', caseSensitive: false).firstMatch(text);
    if (lakhMatch != null) {
      final num = double.tryParse(lakhMatch.group(1)!);
      if (num != null) return num * 100000;
    }

    final crMatch = RegExp(r'([0-9.]+)\s*(?:crore|cr)\b', caseSensitive: false).firstMatch(text);
    if (crMatch != null) {
      final num = double.tryParse(crMatch.group(1)!);
      if (num != null) return num * 10000000;
    }

    final kMatch = RegExp(r'([0-9.]+)\s*k\b', caseSensitive: false).firstMatch(text);
    if (kMatch != null) {
      final num = double.tryParse(kMatch.group(1)!);
      if (num != null) return num * 1000;
    }

    final rawMatch = RegExp(r'\b([0-9,]+(?:\.[0-9]+)?)\b', caseSensitive: false).firstMatch(text);
    if (rawMatch != null) {
      final str = rawMatch.group(1)!.replaceAll(',', '');
      return double.tryParse(str);
    }
    return null;
  }

  double? _extractAmountAfterKeyword(String query, String keyword) {
    final match = RegExp('$keyword\\s*(?:deduction)?\\s*(?:is|of|=)?\\s*([0-9,]+(?:\\.[0-9]+)?\\s*(?:k|lakh|lac|l)?)', caseSensitive: false).firstMatch(query);
    if (match != null) {
      return _parseAmountUnits(match.group(1)!);
    }
    return null;
  }

  double? _extractPercentage(String query) {
    final match = RegExp(r'([0-9.]+)\s*%', caseSensitive: false).firstMatch(query);
    if (match != null) {
      return double.tryParse(match.group(1)!);
    }
    final rateMatch = RegExp(r'(?:at|rate|interest|return|cagr)\s*(?:is|of|=)?\s*([0-9.]+)', caseSensitive: false).firstMatch(query);
    if (rateMatch != null) {
      return double.tryParse(rateMatch.group(1)!);
    }
    return null;
  }

  double? _extractPercentageAfterKeyword(String query, String keyword) {
    final match = RegExp('$keyword(?:-up|\\s+up)?\\s*(?:is|of|at|=)?\\s*([0-9.]+)\\s*%', caseSensitive: false).firstMatch(query);
    if (match != null) {
      return double.tryParse(match.group(1)!);
    }
    return null;
  }

  int? _extractDurationMonths(String query) {
    final yearMatch = RegExp(r'([0-9.]+)\s*(?:year|years|yr|yrs|y)\b', caseSensitive: false).firstMatch(query);
    if (yearMatch != null) {
      final yrs = double.tryParse(yearMatch.group(1)!);
      if (yrs != null) return (yrs * 12).round();
    }

    final monthMatch = RegExp(r'([0-9]+)\s*(?:month|months|m)\b', caseSensitive: false).firstMatch(query);
    if (monthMatch != null) {
      return int.tryParse(monthMatch.group(1)!);
    }
    return null;
  }

  String _formatCurrency(double amount) {
    final formatter = NumberFormat('#,##,###.##', 'en_IN');
    final formatted = formatter.format(amount);
    return formatted.isEmpty ? '0' : formatted;
  }
}

/// Global singleton
final smallmCompanionEngine = SmallmCompanionEngine();
