import 'financial_tool_validation.dart';
import 'financial_action_validator.dart';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';

import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'financial_calculator.dart';
import 'transaction_categorizer.dart';
import 'native_pdf_parser.dart';
import 'local_ai_service.dart';
import 'database_helper.dart';

/// Service to execute all Vitt financial, analytical, and gov tools locally in Dart.
/// Replaces the Python bridge (Chaquopy) tool execution.
class LocalToolsService {
  LocalToolsService._internal();
  static final LocalToolsService _instance = LocalToolsService._internal();
  factory LocalToolsService() => _instance;

  final Map<String, Map<String, dynamic>> _pendingActions = {};

  // ==================== AGENTIC ACTION ACTIONS ====================

  Map<String, dynamic> prepareCreateBudget(
    String category,
    double amount, [
    String period = "monthly",
  ]) {
    final actionId =
        "budget_${DateFormat('yyyyMMddHHmmss').format(DateTime.now())}";
    _pendingActions[actionId] = {
      "type": "create_budget",
      "data": {"category": category, "amount": amount, "period": period},
      "created_at": DateTime.now().toIso8601String(),
    };
    return {
      "success": true,
      "requires_confirmation": true,
      "action_id": actionId,
      "action_type": "create_budget",
      "action_data": {"category": category, "amount": amount, "period": period},
      "confirmation_message":
          "📊 Create a **$period** budget of **₹${_formatAmount(amount)}** for **$category**?",
      "buttons": ["✅ Yes, create it", "❌ Cancel"],
    };
  }

  Map<String, dynamic> prepareCreateGoal(
    String name,
    double targetAmount, [
    String? deadline,
  ]) {
    final actionId =
        "goal_${DateFormat('yyyyMMddHHmmss').format(DateTime.now())}";
    _pendingActions[actionId] = {
      "type": "create_savings_goal",
      "data": {
        "name": name,
        "target_amount": targetAmount,
        "deadline": deadline,
      },
      "created_at": DateTime.now().toIso8601String(),
    };
    final deadlineText = deadline != null ? " by **$deadline**" : "";
    return {
      "success": true,
      "requires_confirmation": true,
      "action_id": actionId,
      "action_type": "create_savings_goal",
      "action_data": {
        "name": name,
        "target_amount": targetAmount,
        "deadline": deadline,
      },
      "confirmation_message":
          "🎯 Create savings goal **'$name'** for **₹${_formatAmount(targetAmount)}**$deadlineText?",
      "buttons": ["✅ Yes, create it", "❌ Cancel"],
    };
  }

  Map<String, dynamic> prepareAddTransaction(
    double amount,
    String description,
    String category, [
    String type = "expense",
  ]) {
    final actionId =
        "tx_${DateFormat('yyyyMMddHHmmss').format(DateTime.now())}";
    _pendingActions[actionId] = {
      "type": "add_transaction",
      "data": {
        "amount": amount,
        "description": description,
        "category": category,
        "type": type,
      },
      "created_at": DateTime.now().toIso8601String(),
    };
    return {
      "success": true,
      "requires_confirmation": true,
      "action_id": actionId,
      "action_type": "add_transaction",
      "action_data": {
        "amount": amount,
        "description": description,
        "category": category,
        "type": type,
      },
      "confirmation_message":
          "💸 Add **$type**: **₹${_formatAmount(amount)}** for **$description** ($category)?",
      "buttons": ["✅ Yes, add it", "❌ Cancel"],
    };
  }

  Map<String, dynamic> prepareCreateScheduledPayment(
    String name,
    double amount,
    String category,
    String dueDate, [
    String frequency = "monthly",
  ]) {
    final actionId = "sch_${DateTime.now().microsecondsSinceEpoch}";
    _pendingActions[actionId] = {
      "type": "create_scheduled_payment",
      "data": {
        "name": name,
        "amount": amount,
        "category": category,
        "due_date": dueDate,
        "frequency": frequency,
        "is_autopay": false,
      },
      "created_at": DateTime.now().toIso8601String(),
    };
    return {
      "success": true,
      "requires_confirmation": true,
      "action_id": actionId,
      "action_type": "create_scheduled_payment",
      "action_data": {
        "name": name,
        "amount": amount,
        "category": category,
        "due_date": dueDate,
        "frequency": frequency,
        "is_autopay": false,
      },
      "confirmation_message":
          "📅 Schedule **$frequency** payment: **₹${_formatAmount(amount)}** for **$name**?",
      "buttons": ["✅ Yes, schedule it", "❌ Cancel"],
    };
  }

  Map<String, dynamic> confirmAction(String actionId) {
    if (!_pendingActions.containsKey(actionId)) {
      return {"success": false, "error": "Action not found or expired"};
    }
    final action = _pendingActions.remove(actionId)!;
    return {
      "success": true,
      "action_confirmed": true,
      "action_type": action["type"],
      "action_data": action["data"],
      "message":
          "✅ ${_capitalize(action['type'].toString().replaceAll('_', ' '))} confirmed! Saving...",
    };
  }

  Map<String, dynamic> cancelAction(String actionId) {
    _pendingActions.remove(actionId);
    return {
      "success": true,
      "action_cancelled": true,
      "message": "❌ Action cancelled.",
    };
  }

  // ==================== SPENDING PATTERNS & SUBSCRIPTIONS ====================

  Map<String, dynamic> detectSpendingPatterns(List<dynamic> transactions) {
    try {
      if (transactions.isEmpty) {
        return {"success": true, "patterns": []};
      }

      final Map<String, int> weekdayCounts = {};
      final Map<String, double> weekdayAmounts = {};
      final Map<int, int> hourCounts = {};
      final Map<String, int> categoryCounts = {};
      final Map<String, double> categoryAmounts = {};

      int totalValid = 0;
      for (final tx in transactions) {
        final dateStr = tx['date']?.toString() ?? '';
        final amt = double.tryParse(tx['amount']?.toString() ?? '0') ?? 0.0;
        final category = tx['category']?.toString() ?? 'Other';
        if (dateStr.isEmpty) continue;

        final date = DateTime.tryParse(dateStr);
        if (date == null) continue;

        totalValid++;
        final hour = date.hour;
        final weekday = _getWeekdayName(date.weekday);

        weekdayCounts[weekday] = (weekdayCounts[weekday] ?? 0) + 1;
        weekdayAmounts[weekday] = (weekdayAmounts[weekday] ?? 0.0) + amt;
        hourCounts[hour] = (hourCounts[hour] ?? 0) + 1;
        categoryCounts[category] = (categoryCounts[category] ?? 0) + 1;
        categoryAmounts[category] = (categoryAmounts[category] ?? 0.0) + amt;
      }

      final List<Map<String, dynamic>> patterns = [];

      // 1. Weekly pattern detection
      weekdayCounts.forEach((day, count) {
        if (count >= 3 && totalValid > 0) {
          final pct = (count / totalValid) * 100;
          if (pct >= 25) {
            patterns.add({
              "type": "weekly_frequency",
              "metric": day,
              "count": count,
              "percentage": pct.roundToDouble(),
              "amount": weekdayAmounts[day]?.roundToDouble() ?? 0.0,
              "message":
                  "You shop frequently on **$day** ($count times, ${pct.toStringAsFixed(0)}% of transactions).",
            });
          }
        }
      });

      // 2. Hour pattern detection (e.g. late night spending)
      hourCounts.forEach((hour, count) {
        if (count >= 3 && totalValid > 0) {
          final pct = (count / totalValid) * 100;
          if (pct >= 20) {
            final timeLabel = hour >= 22 || hour <= 4
                ? "late night"
                : hour >= 12 && hour <= 14
                ? "lunchtime"
                : "regular hours";
            if (timeLabel != "regular hours") {
              patterns.add({
                "type": "time_of_day",
                "metric": "$hour:00",
                "count": count,
                "percentage": pct.roundToDouble(),
                "message":
                    "Noticeable **$timeLabel** activity around **$hour:00** ($count transactions, ${pct.toStringAsFixed(0)}%).",
              });
            }
          }
        }
      });

      // 3. Category pattern detection
      categoryAmounts.forEach((cat, amt) {
        if (categoryCounts[cat]! >= 3) {
          patterns.add({
            "type": "category_heavy",
            "metric": cat,
            "count": categoryCounts[cat],
            "amount": amt.roundToDouble(),
            "message":
                "Heavy spending in **$cat**: ₹${_formatAmount(amt)} across ${categoryCounts[cat]} payments.",
          });
        }
      });

      return {"success": true, "patterns": patterns};
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  Map<String, dynamic> detectSubscriptions(List<dynamic> transactions) {
    try {
      if (transactions.length < 2) {
        return {
          "success": true,
          "subscriptions": [],
          "recurring_habits": [],
          "total_monthly_cost": 0.0,
          "annual_projection": 0.0,
          "message": "Not enough transactions to detect patterns.",
        };
      }

      // Group by merchant key
      final Map<String, List<Map<String, dynamic>>> grouped = {};
      for (final tx in transactions) {
        final desc =
            tx['merchant']?.toString() ??
            tx['description']?.toString() ??
            'Unknown';
        final key = _normalizeMerchantForSubscription(desc);
        final amt = double.tryParse(tx['amount']?.toString() ?? '0') ?? 0.0;
        final date = tx['date']?.toString() ?? '';
        final category = tx['category']?.toString() ?? 'Other';

        grouped.putIfAbsent(key, () => []).add({
          'description': desc,
          'amount': amt.abs(),
          'date': date,
          'category': category,
        });
      }

      final List<Map<String, dynamic>> subscriptions = [];
      final List<Map<String, dynamic>> recurringHabits = [];

      grouped.forEach((merchantKey, txs) {
        if (txs.length < 2) return;

        final pattern = _analyzeSubscriptionPattern(txs);
        if (pattern['is_subscription'] == true) {
          subscriptions.add({
            'merchant': merchantKey,
            'category': txs[0]['category'],
            'frequency': pattern['frequency'],
            'average_amount': pattern['avg_amount'],
            'last_charge': txs.last['date'],
            'next_expected': pattern['next_expected'],
            'occurrences': txs.length,
            'confidence': pattern['confidence'],
          });
        } else if (pattern['is_recurring_habit'] == true) {
          recurringHabits.add({
            'merchant': merchantKey,
            'category': txs[0]['category'],
            'frequency': pattern['frequency'],
            'average_amount': pattern['avg_amount'],
            'occurrences': txs.length,
          });
        }
      });

      // Sort
      subscriptions.sort(
        (a, b) => (b['average_amount'] as double).compareTo(
          a['average_amount'] as double,
        ),
      );
      recurringHabits.sort(
        (a, b) => ((b['average_amount'] as double) * (b['occurrences'] as int))
            .compareTo(
              (a['average_amount'] as double) * (a['occurrences'] as int),
            ),
      );

      double totalMonthly = 0.0;
      for (final sub in subscriptions) {
        totalMonthly += _normalizeAmountToMonthly(
          sub['average_amount'] as double,
          sub['frequency'] as String,
        );
      }

      return {
        "success": true,
        "subscriptions": subscriptions.take(20).toList(),
        "recurring_habits": recurringHabits.take(10).toList(),
        "total_monthly_cost": totalMonthly.roundToDouble(),
        "annual_projection": (totalMonthly * 12).roundToDouble(),
        "message":
            "Found ${subscriptions.length} subscriptions totaling ₹${_formatAmount(totalMonthly)}/month",
      };
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  // ==================== FINANCIAL CALCULATORS ====================

  Map<String, dynamic> calculateFireNumber(
    double annualExpenses, [
    double withdrawalRate = 4.0,
  ]) {
    try {
      final rate = withdrawalRate <= 0 ? 4.0 : withdrawalRate;
      final fireNumber = (annualExpenses / rate) * 100;
      final monthlyExpenses = annualExpenses / 12;

      final List<Map<String, dynamic>> portfolioScenarios = [];
      for (final multiplier in [15, 20, 25, 30, 35]) {
        final portfolio = monthlyExpenses * multiplier * 12;
        portfolioScenarios.add({
          "portfolio": portfolio.roundToDouble(),
          "multiplier": multiplier,
          "years_coverage": multiplier.toDouble(),
        });
      }

      return {
        "success": true,
        "fire_number": fireNumber.roundToDouble(),
        "annual_expenses": annualExpenses.roundToDouble(),
        "monthly_expenses": monthlyExpenses.roundToDouble(),
        "withdrawal_rate": rate,
        "monthly_passive_income_needed": monthlyExpenses.roundToDouble(),
        "portfolio_scenarios": portfolioScenarios,
        "advice":
            "You need ₹${(fireNumber / 100000).toStringAsFixed(2)} lakhs to achieve FIRE with a $rate% withdrawal rate.",
      };
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  Map<String, dynamic> calculateSavingsRate(double income, double expenses) {
    try {
      final savings = income - expenses;
      final rate = income > 0 ? (savings / income) * 100 : 0.0;

      String status = "Needs Attention";
      String emoji = "🚨";
      String advice =
          "Your savings rate is low. Review your expenses urgently.";

      if (rate >= 30) {
        status = "Excellent";
        emoji = "🌟";
        advice = "Outstanding! You're on track for early retirement.";
      } else if (rate >= 20) {
        status = "Good";
        emoji = "✅";
        advice = "Great savings rate! Consider increasing investments.";
      } else if (rate >= 10) {
        status = "Fair";
        emoji = "⚠️";
        advice = "Room for improvement. Try to cut discretionary spending.";
      }

      return {
        "success": true,
        "income": income,
        "expenses": expenses,
        "savings": savings,
        "savings_rate": double.parse(rate.toStringAsFixed(1)),
        "status": status,
        "emoji": emoji,
        "advice": advice,
      };
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  Map<String, dynamic> calculateDebtPayoff(
    List<dynamic> debts, [
    double extraPayment = 0.0,
  ]) {
    try {
      final List<Map<String, dynamic>> parsedDebts = debts.map((d) {
        return {
          'name': d['name']?.toString() ?? 'Debt',
          'balance': double.tryParse(d['balance']?.toString() ?? '0') ?? 0.0,
          'rate': double.tryParse(d['rate']?.toString() ?? '0') ?? 0.0,
          'min_payment':
              double.tryParse(d['min_payment']?.toString() ?? '0') ?? 0.0,
        };
      }).toList();

      final avalancheOrder = List<Map<String, dynamic>>.from(parsedDebts)
        ..sort((a, b) => (b['rate'] as double).compareTo(a['rate'] as double));
      final snowballOrder = List<Map<String, dynamic>>.from(parsedDebts)
        ..sort(
          (a, b) => (a['balance'] as double).compareTo(b['balance'] as double),
        );

      final totalDebt = parsedDebts.fold<double>(
        0.0,
        (sum, d) => sum + (d['balance'] as double),
      );
      final totalMinPayment = parsedDebts.fold<double>(
        0.0,
        (sum, d) => sum + (d['min_payment'] as double),
      );
      final totalMonthly = totalMinPayment + extraPayment;

      double avgRate = parsedDebts.isEmpty
          ? 0.0
          : parsedDebts.fold<double>(
                  0.0,
                  (sum, d) => sum + (d['rate'] as double),
                ) /
                parsedDebts.length;
      int monthsToPayoff = 0;

      if (totalMonthly > 0 && totalDebt > 0) {
        if (avgRate == 0) {
          monthsToPayoff = (totalDebt / totalMonthly).ceil();
        } else {
          final r = avgRate / 12 / 100;
          if (totalMonthly > totalDebt * r) {
            monthsToPayoff =
                (math.log(totalMonthly / (totalMonthly - totalDebt * r)) /
                        math.log(1 + r))
                    .ceil();
          } else {
            monthsToPayoff = 999; // Never payoff with this payment
          }
        }
      }

      return {
        "success": true,
        "total_debt": totalDebt.roundToDouble(),
        "total_minimum_payment": totalMinPayment.roundToDouble(),
        "total_monthly_payment": totalMonthly.roundToDouble(),
        "months_to_payoff": monthsToPayoff == 999
            ? "Never (increase monthly payment)"
            : monthsToPayoff,
        "avalanche_strategy": avalancheOrder,
        "snowball_strategy": snowballOrder,
        "interest_saved_avalanche_est": (totalDebt * (avgRate / 100) * 0.15)
            .roundToDouble(), // Simplified estimation
      };
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  Map<String, dynamic> projectNetWorth(
    double currentNetWorth,
    double monthlySavings,
    double expectedReturnRate,
    int years,
  ) {
    try {
      final r = expectedReturnRate / 12 / 100;
      double netWorth = currentNetWorth;
      final List<Map<String, dynamic>> yearlyProjections = [];

      for (int year = 1; year <= years; year++) {
        for (int month = 0; month < 12; month++) {
          netWorth = (netWorth + monthlySavings) * (1 + r);
        }
        yearlyProjections.add({
          "year": year,
          "projected_value": netWorth.roundToDouble(),
          "interest_earned":
              (netWorth - (currentNetWorth + monthlySavings * 12 * year))
                  .roundToDouble(),
        });
      }

      return {
        "success": true,
        "current_net_worth": currentNetWorth,
        "years": years,
        "expected_return_rate": expectedReturnRate,
        "projected_final_value": netWorth.roundToDouble(),
        "total_contributions": currentNetWorth + (monthlySavings * 12 * years),
        "total_interest_earned":
            (netWorth - (currentNetWorth + monthlySavings * 12 * years))
                .roundToDouble(),
        "yearly_projections": yearlyProjections,
      };
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  Map<String, dynamic> calculateTaxSavings(
    double income,
    double section80C,
    double section80D,
    double nps,
    double homeLoanInterest,
  ) {
    try {
      // Limit deductions based on law
      final cDed = math.min(section80C, 150000.0);
      final dDed = math.min(section80D, 25000.0); // assuming non-senior citizen
      final npsDed = math.min(nps, 50000.0);
      final hlDed = math.min(homeLoanInterest, 200000.0);

      final totalDeductions = cDed + dDed + npsDed + hlDed;

      final oldTaxable = math.max(0.0, income - totalDeductions);
      final oldTax = _calculateOldRegimeTax(oldTaxable);

      // New regime (minimal deductions allowed, standard deduction of 75000 in 2024-25)
      final newTaxable = math.max(0.0, income - 75000.0);
      final newTax = _calculateNewRegimeTax(newTaxable);

      final savings = (oldTax - newTax).abs();
      final recommendedRegime = newTax < oldTax ? "New Regime" : "Old Regime";

      return {
        "success": true,
        "gross_income": income,
        "total_deductions_applied": totalDeductions,
        "old_regime": {
          "taxable_income": oldTaxable,
          "tax_amount": oldTax.roundToDouble(),
        },
        "new_regime": {
          "taxable_income": newTaxable,
          "tax_amount": newTax.roundToDouble(),
        },
        "tax_savings": savings.roundToDouble(),
        "recommended_regime": recommendedRegime,
        "advice":
            "Under the $recommendedRegime, your estimated tax is ₹${_formatAmount(math.min(oldTax, newTax))}. You save ₹${_formatAmount(savings)} compared to the other regime.",
      };
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  // ==================== MSME ELIGIBILITY & DEBT COVERAGE ====================

  Map<String, dynamic> calculateDscr(
    double netOperatingIncome,
    double annualInterest,
    double annualPrincipal,
  ) {
    try {
      final totalDebtService = annualInterest + annualPrincipal;
      if (totalDebtService == 0) {
        return {
          "success": true,
          "dscr": "N/A",
          "status": "No debt obligations",
          "bankable": true,
          "message": "No debt service required",
        };
      }

      final dscr = netOperatingIncome / totalDebtService;
      String status = "Critical";
      String recommendation =
          "Insufficient cash flow. Loan unlikely to be approved.";
      bool bankable = false;

      if (dscr >= 2.0) {
        status = "Excellent";
        recommendation =
            "Strong debt repayment capacity. Likely loan approval.";
        bankable = true;
      } else if (dscr >= 1.5) {
        status = "Good";
        recommendation =
            "Meets typical bank requirements. Standard processing expected.";
        bankable = true;
      } else if (dscr >= 1.25) {
        status = "Marginal";
        recommendation = "May require additional collateral or guarantor.";
        bankable = true;
      } else if (dscr >= 1.0) {
        status = "Weak";
        recommendation =
            "High risk of rejection. Consider reducing loan amount.";
        bankable = false;
      }

      return {
        "success": true,
        "dscr": double.parse(dscr.toStringAsFixed(2)),
        "status": status,
        "bankable": bankable,
        "recommendation": recommendation,
        "calculation": {
          "net_operating_income": netOperatingIncome,
          "annual_interest": annualInterest,
          "annual_principal": annualPrincipal,
          "total_debt_service": totalDebtService,
        },
        "bank_requirements": {
          "minimum_dscr": 1.5,
          "preferred_dscr": 2.0,
          "formula": "DSCR = Net Operating Income / (Interest + Principal)",
        },
      };
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  Map<String, dynamic> calculateTamSamSom(
    int totalPotentialCustomers,
    double averageRevenuePerUser,
    double geographicAccessibilityPct,
    double featureAccessibilityPct,
    double operationalCapacityPct,
    double competitiveEdgePct,
  ) {
    try {
      final tam = totalPotentialCustomers * averageRevenuePerUser;
      final sam =
          tam *
          (geographicAccessibilityPct / 100) *
          (featureAccessibilityPct / 100);
      final som =
          sam * (operationalCapacityPct / 100) * (competitiveEdgePct / 100);

      String formatInr(double val) {
        if (val >= 10000000.0) {
          return "₹${(val / 10000000.0).toStringAsFixed(2)} Cr";
        } else if (val >= 100000.0) {
          return "₹${(val / 100000.0).toStringAsFixed(2)} L";
        } else {
          return "₹${_formatAmount(val)}";
        }
      }

      return {
        "success": true,
        "market_sizing": {
          "TAM": {
            "value": tam.roundToDouble(),
            "formatted": formatInr(tam),
            "description": "Total revenue if 100% market captured",
          },
          "SAM": {
            "value": sam.roundToDouble(),
            "formatted": formatInr(sam),
            "description": "Segment reachable with current products/geography",
          },
          "SOM": {
            "value": som.roundToDouble(),
            "formatted": formatInr(som),
            "description": "Realistic market share in short term (1-3 years)",
          },
        },
        "inputs": {
          "total_potential_customers": totalPotentialCustomers,
          "average_revenue_per_user": averageRevenuePerUser,
          "geographic_accessibility_pct": geographicAccessibilityPct,
          "feature_accessibility_pct": featureAccessibilityPct,
          "operational_capacity_pct": operationalCapacityPct,
          "competitive_edge_pct": competitiveEdgePct,
        },
        "methodology": "Bottom-up calculation",
        "notes": [
          "TAM/SAM/SOM is required in Section 3 of bank DPR documents",
          "Use conservative SOM estimates (5-15% is typical)",
          "Back up with industry data and citations",
        ],
      };
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  // ==================== SCENARIOS & RUNWAYS ====================

  Map<String, dynamic> runSensitivityAnalysis(
    double baseRevenue,
    double baseCosts,
    double loanAmount, [
    double interestRate = 12.0,
    int loanTenureYears = 5,
    double variationPct = 20.0,
  ]) {
    try {
      final annualInterest = loanAmount * (interestRate / 100);
      final annualPrincipal = loanAmount / loanTenureYears;
      final totalDebtService = annualInterest + annualPrincipal;

      double calcDscrInternal(double rev, double cst, double intr) {
        final ebitda = rev - cst;
        if (ebitda <= 0) return 0.0;
        final debtSvc = intr + annualPrincipal;
        return debtSvc > 0 ? ebitda / debtSvc : 0.0;
      }

      String getRiskLevel(double val) {
        if (val >= 2.0) return "Low Risk";
        if (val >= 1.5) return "Moderate Risk";
        if (val >= 1.25) return "High Risk";
        return "Critical Risk";
      }

      final baseDscr = calcDscrInternal(baseRevenue, baseCosts, annualInterest);

      final Map<String, List<Map<String, dynamic>>> sensitivity = {};

      for (final varName in ["revenue", "costs", "interest"]) {
        final List<Map<String, dynamic>> sensitivityData = [];
        for (final pct in [
          -variationPct,
          -variationPct / 2,
          0.0,
          variationPct / 2,
          variationPct,
        ]) {
          final factor = 1 + (pct / 100);
          double testRev = baseRevenue;
          double testCosts = baseCosts;
          double testInt = annualInterest;

          if (varName == "revenue") {
            testRev = baseRevenue * factor;
          } else if (varName == "costs") {
            testCosts = baseCosts * factor;
          } else {
            testInt = annualInterest * factor;
          }

          final dscr = calcDscrInternal(testRev, testCosts, testInt);
          sensitivityData.add({
            "variation_pct": pct,
            "dscr": double.parse(dscr.toStringAsFixed(2)),
            "risk_level": getRiskLevel(dscr),
            "bankable": dscr >= 1.5,
          });
        }
        sensitivity[varName] = sensitivityData;
      }

      final targetDscr = 1.5;
      final targetEbitda = targetDscr * totalDebtService;
      final breakEvenRevenue = targetEbitda + baseCosts;

      return {
        "success": true,
        "base_case": {
          "dscr": double.parse(baseDscr.toStringAsFixed(2)),
          "risk_level": getRiskLevel(baseDscr),
          "revenue": baseRevenue,
          "costs": baseCosts,
          "annual_debt_service": totalDebtService,
        },
        "sensitivity": sensitivity,
        "break_even": {
          "minimum_revenue_for_dscr_1_5": breakEvenRevenue.roundToDouble(),
          "margin_from_base": breakEvenRevenue > 0
              ? (((baseRevenue / breakEvenRevenue) - 1) * 100).roundToDouble()
              : 0.0,
        },
      };
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  Map<String, dynamic> runScenarioComparison(
    double baseRevenue,
    double baseCosts,
    double loanAmount, [
    double interestRate = 12.0,
    int loanTenureYears = 5,
  ]) {
    try {
      final annualInterest = loanAmount * (interestRate / 100);
      final annualPrincipal = loanAmount / loanTenureYears;
      final totalDebtService = annualInterest + annualPrincipal;

      double calcDscrInternal(double rev, double cst, double intr) {
        final ebitda = rev - cst;
        if (ebitda <= 0) return 0.0;
        final debtSvc = intr > 0 ? (intr + annualPrincipal) : totalDebtService;
        return debtSvc > 0 ? ebitda / debtSvc : 0.0;
      }

      String getRiskLevel(double val) {
        if (val >= 2.0) return "Low Risk";
        if (val >= 1.5) return "Moderate Risk";
        if (val >= 1.25) return "High Risk";
        return "Critical Risk";
      }

      final scenarios = {
        "optimistic": {
          "rev": 1.25,
          "cost": 0.90,
          "desc": "25% higher revenue, 10% lower costs",
        },
        "base": {"rev": 1.0, "cost": 1.0, "desc": "As per DPR projections"},
        "conservative": {
          "rev": 0.85,
          "cost": 1.10,
          "desc": "15% lower revenue, 10% higher costs",
        },
        "worst_case": {
          "rev": 0.70,
          "cost": 1.20,
          "desc": "30% lower revenue, 20% higher costs",
        },
      };

      final Map<String, Map<String, dynamic>> results = {};
      scenarios.forEach((name, params) {
        final rev = baseRevenue * (params["rev"] as double);
        final cst = baseCosts * (params["cost"] as double);
        final dscr = calcDscrInternal(rev, cst, annualInterest);
        final ebitda = rev - cst;

        results[name] = {
          "description": params["desc"],
          "revenue": rev.roundToDouble(),
          "costs": cst.roundToDouble(),
          "ebitda": ebitda.roundToDouble(),
          "net_margin_pct": rev > 0
              ? ((ebitda / rev) * 100).roundToDouble()
              : 0.0,
          "dscr": double.parse(dscr.toStringAsFixed(2)),
          "risk_level": getRiskLevel(dscr),
          "bankable": dscr >= 1.5,
        };
      });

      return {"success": true, "scenarios": results};
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  Map<String, dynamic> runCashRunwayAnalysis(
    double initialCash,
    double monthlyRevenue,
    double monthlyCosts,
    double monthlyDebtService, [
    double growthRatePct = 5.0,
  ]) {
    try {
      // Normal scenario
      double cash = initialCash;
      int normalRunway = 0;
      final List<double> cashHistory = [cash.roundToDouble()];

      for (int month = 1; month <= 36; month++) {
        final revenue =
            monthlyRevenue * math.pow(1 + growthRatePct / 100, month);
        final cashFlow = revenue - monthlyCosts - monthlyDebtService;
        cash += cashFlow;
        cashHistory.add(cash.roundToDouble());
        if (cash > 0) {
          normalRunway = month;
        } else {
          break;
        }
      }

      // Stress scenario (50% revenue drop for first 3 months)
      cash = initialCash;
      int stressRunway = 0;

      for (int month = 1; month <= 36; month++) {
        final revenue = month <= 3
            ? monthlyRevenue * 0.5
            : monthlyRevenue * math.pow(1 + growthRatePct / 100, month - 3);
        final cashFlow = revenue - monthlyCosts - monthlyDebtService;
        cash += cashFlow;
        if (cash > 0) {
          stressRunway = month;
        } else {
          break;
        }
      }

      String recommendation =
          "High risk. Working capital is insufficient for debt servicing.";
      if (stressRunway >= 12) {
        recommendation =
            "Strong cash position. Business can weather significant stress.";
      } else if (stressRunway >= 6) {
        recommendation =
            "Adequate buffer. Consider building 3 months additional reserves.";
      } else if (stressRunway >= 3) {
        recommendation =
            "Tight margins. Recommend increasing initial working capital.";
      }

      return {
        "success": true,
        "normal_scenario": {
          "runway_months": normalRunway,
          "cash_history_first_12": cashHistory.take(13).toList(),
        },
        "stress_scenario": {
          "runway_months": stressRunway,
          "scenario": "50% revenue drop for first 3 months",
        },
        "recommendation": recommendation,
      };
    } catch (e) {
      return {"success": false, "error": e.toString()};
    }
  }

  // ==================== MAIN TOOL DISPATCHER ENTRY POINT ====================

  Map<String, dynamic> executeMathToolSync(
    String toolName,
    Map<String, dynamic> args,
  ) {
    final validationError = FinancialToolValidation.validate(toolName, args);
    if (validationError != null) {
      return {'success': false, 'error': validationError};
    }
    switch (toolName) {
      case "calculate_sip":
        final P =
            double.tryParse(args['monthly_investment']?.toString() ?? '') ??
            double.tryParse(args['principal']?.toString() ?? '0') ??
            0.0;
        final r =
            double.tryParse(args['expected_rate']?.toString() ?? '') ??
            double.tryParse(args['rate']?.toString() ?? '0') ??
            0.0;
        final n =
            num.tryParse(args['duration_months']?.toString() ?? '')?.toInt() ??
            num.tryParse(args['tenure_months']?.toString() ?? '12')?.toInt() ??
            12;
        return FinancialCalculator.calculateSIP(
          monthlyInvestment: P,
          expectedRate: r,
          durationMonths: n,
        );

      case "calculate_emi":
        final P = double.tryParse(args['principal']?.toString() ?? '0') ?? 0.0;
        final r =
            double.tryParse(args['annual_rate']?.toString() ?? '') ??
            double.tryParse(args['rate']?.toString() ?? '0') ??
            0.0;
        final n =
            num.tryParse(args['tenure_months']?.toString() ?? '0')?.toInt() ??
            12;
        return FinancialCalculator.calculateEMI(
          principal: P,
          rate: r,
          tenureMonths: n,
        );

      case "calculate_compound_interest":
        final P = double.tryParse(args['principal']?.toString() ?? '0') ?? 0.0;
        final r = double.tryParse(args['rate']?.toString() ?? '0') ?? 0.0;
        final t = double.tryParse(args['years']?.toString() ?? '1') ?? 1.0;
        final n =
            num.tryParse(
              args['times_compounded']?.toString() ?? '4',
            )?.toInt() ??
            4;
        return FinancialCalculator.calculateFD(
          principal: P,
          rate: r,
          tenureMonths: (t * 12).round(),
          compounding: n == 4 ? "quarterly" : "monthly",
        );

      case "calculate_fire_number":
        final exp =
            double.tryParse(args['annual_expenses']?.toString() ?? '0') ?? 0.0;
        final rate =
            double.tryParse(args['withdrawal_rate']?.toString() ?? '4.0') ??
            4.0;
        return calculateFireNumber(exp, rate);

      case "calculate_emergency_fund":
        final exp =
            double.tryParse(args['monthly_expenses']?.toString() ?? '0') ?? 0.0;
        final sav =
            double.tryParse(args['current_savings']?.toString() ?? '0') ?? 0.0;
        final months =
            num.tryParse(args['target_months']?.toString() ?? '6')?.toInt() ??
            6;
        return FinancialCalculator.calculateEmergencyFundStatus(
          currentSavings: sav,
          monthlyExpenses: exp,
          targetMonths: months,
        );

      case "calculate_savings_rate":
        final inc = double.tryParse(args['income']?.toString() ?? '0') ?? 0.0;
        final exp = double.tryParse(args['expenses']?.toString() ?? '0') ?? 0.0;
        return calculateSavingsRate(inc, exp);

      case "calculate_debt_payoff":
        final debts = args['debts'] as List? ?? [];
        final extra =
            double.tryParse(args['extra_payment']?.toString() ?? '0') ?? 0.0;
        return calculateDebtPayoff(debts, extra);

      case "project_net_worth":
        final nw =
            double.tryParse(args['current_net_worth']?.toString() ?? '0') ??
            0.0;
        final sav =
            double.tryParse(args['monthly_savings']?.toString() ?? '0') ?? 0.0;
        final ret =
            double.tryParse(args['expected_return_rate']?.toString() ?? '0') ??
            0.0;
        final yrs =
            num.tryParse(args['years']?.toString() ?? '5')?.toInt() ?? 5;
        return projectNetWorth(nw, sav, ret, yrs);

      case "calculate_tax_savings":
        final inc = double.tryParse(args['income']?.toString() ?? '0') ?? 0.0;
        final cDed =
            double.tryParse(args['section80C']?.toString() ?? '0') ?? 0.0;
        final dDed =
            double.tryParse(args['section80D']?.toString() ?? '0') ?? 0.0;
        final nps = double.tryParse(args['nps']?.toString() ?? '0') ?? 0.0;
        final hl =
            double.tryParse(args['homeLoanInterest']?.toString() ?? '0') ?? 0.0;
        return calculateTaxSavings(inc, cDed, dDed, nps, hl);

      default:
        return {"error": "Unknown math tool: $toolName"};
    }
  }

  Future<Map<String, dynamic>> executeTool(
    String toolName,
    Map<String, dynamic> args,
  ) async {
    if (FinancialActionValidator.writes.contains(toolName)) {
      final error = FinancialActionValidator.validate(toolName, args);
      if (error != null) return {'success': false, 'error': error};
    }
    final syncRes = executeMathToolSync(toolName, args);
    if (!syncRes.containsKey("error") ||
        syncRes["error"] != "Unknown math tool: $toolName") {
      return syncRes;
    }
    switch (toolName) {
      case "calculate_sip":
        final P =
            double.tryParse(args['monthly_investment']?.toString() ?? '') ??
            double.tryParse(args['principal']?.toString() ?? '0') ??
            0.0;
        final r =
            double.tryParse(args['expected_rate']?.toString() ?? '') ??
            double.tryParse(args['rate']?.toString() ?? '0') ??
            0.0;
        final n =
            num.tryParse(args['duration_months']?.toString() ?? '')?.toInt() ??
            num.tryParse(args['tenure_months']?.toString() ?? '12')?.toInt() ??
            12;
        return FinancialCalculator.calculateSIP(
          monthlyInvestment: P,
          expectedRate: r,
          durationMonths: n,
        );

      case "calculate_emi":
        final P = double.tryParse(args['principal']?.toString() ?? '0') ?? 0.0;
        final r =
            double.tryParse(args['annual_rate']?.toString() ?? '') ??
            double.tryParse(args['rate']?.toString() ?? '0') ??
            0.0;
        final n =
            num.tryParse(args['tenure_months']?.toString() ?? '0')?.toInt() ??
            12;
        return FinancialCalculator.calculateEMI(
          principal: P,
          rate: r,
          tenureMonths: n,
        );

      case "calculate_compound_interest":
        final P = double.tryParse(args['principal']?.toString() ?? '0') ?? 0.0;
        final r = double.tryParse(args['rate']?.toString() ?? '0') ?? 0.0;
        final t = double.tryParse(args['years']?.toString() ?? '1') ?? 1.0;
        final n =
            num.tryParse(
              args['times_compounded']?.toString() ?? '4',
            )?.toInt() ??
            4;
        return FinancialCalculator.calculateFD(
          principal: P,
          rate: r,
          tenureMonths: (t * 12).round(),
          compounding: n == 4 ? "quarterly" : "monthly",
        );

      case "calculate_fire_number":
        final exp =
            double.tryParse(args['annual_expenses']?.toString() ?? '0') ?? 0.0;
        final rate =
            double.tryParse(args['withdrawal_rate']?.toString() ?? '4.0') ??
            4.0;
        return calculateFireNumber(exp, rate);

      case "calculate_emergency_fund":
        final exp =
            double.tryParse(args['monthly_expenses']?.toString() ?? '0') ?? 0.0;
        final sav =
            double.tryParse(args['current_savings']?.toString() ?? '0') ?? 0.0;
        final months =
            num.tryParse(args['target_months']?.toString() ?? '6')?.toInt() ??
            6;
        return FinancialCalculator.calculateEmergencyFundStatus(
          currentSavings: sav,
          monthlyExpenses: exp,
          targetMonths: months,
        );

      case "calculate_savings_rate":
        final inc = double.tryParse(args['income']?.toString() ?? '0') ?? 0.0;
        final exp = double.tryParse(args['expenses']?.toString() ?? '0') ?? 0.0;
        return calculateSavingsRate(inc, exp);

      case "calculate_debt_payoff":
        final debts = args['debts'] as List? ?? [];
        final extra =
            double.tryParse(args['extra_payment']?.toString() ?? '0') ?? 0.0;
        return calculateDebtPayoff(debts, extra);

      case "project_net_worth":
        final nw =
            double.tryParse(args['current_net_worth']?.toString() ?? '0') ??
            0.0;
        final sav =
            double.tryParse(args['monthly_savings']?.toString() ?? '0') ?? 0.0;
        final ret =
            double.tryParse(args['expected_return_rate']?.toString() ?? '0') ??
            0.0;
        final yrs =
            num.tryParse(args['years']?.toString() ?? '5')?.toInt() ?? 5;
        return projectNetWorth(nw, sav, ret, yrs);

      case "calculate_tax_savings":
        final inc = double.tryParse(args['income']?.toString() ?? '0') ?? 0.0;
        final cDed =
            double.tryParse(args['section80C']?.toString() ?? '0') ?? 0.0;
        final dDed =
            double.tryParse(args['section80D']?.toString() ?? '0') ?? 0.0;
        final nps = double.tryParse(args['nps']?.toString() ?? '0') ?? 0.0;
        final hl =
            double.tryParse(args['homeLoanInterest']?.toString() ?? '0') ?? 0.0;
        return calculateTaxSavings(inc, cDed, dDed, nps, hl);

      case "calculate_dscr":
        final noi =
            double.tryParse(args['net_operating_income']?.toString() ?? '0') ??
            0.0;
        final interest =
            double.tryParse(args['annual_interest']?.toString() ?? '0') ?? 0.0;
        final principal =
            double.tryParse(args['annual_principal']?.toString() ?? '0') ?? 0.0;
        return calculateDscr(noi, interest, principal);

      case "calculate_tam_sam_som":
        final cust =
            int.tryParse(
              args['total_potential_customers']?.toString() ?? '0',
            ) ??
            0;
        final arpu =
            double.tryParse(
              args['average_revenue_per_user']?.toString() ?? '0',
            ) ??
            0.0;
        final geo =
            double.tryParse(
              args['geographic_accessibility_pct']?.toString() ?? '100',
            ) ??
            100.0;
        final feat =
            double.tryParse(
              args['feature_accessibility_pct']?.toString() ?? '100',
            ) ??
            100.0;
        final cap =
            double.tryParse(
              args['operational_capacity_pct']?.toString() ?? '100',
            ) ??
            100.0;
        final comp =
            double.tryParse(
              args['competitive_edge_pct']?.toString() ?? '100',
            ) ??
            100.0;
        return calculateTamSamSom(cust, arpu, geo, feat, cap, comp);

      case "run_sensitivity_analysis":
        final rev =
            double.tryParse(args['base_revenue']?.toString() ?? '0') ?? 0.0;
        final cst =
            double.tryParse(args['base_costs']?.toString() ?? '0') ?? 0.0;
        final loan =
            double.tryParse(args['loan_amount']?.toString() ?? '0') ?? 0.0;
        final rate =
            double.tryParse(args['interest_rate']?.toString() ?? '12.0') ??
            12.0;
        final tenure =
            int.tryParse(args['loan_tenure_years']?.toString() ?? '5') ?? 5;
        final variation =
            double.tryParse(args['variation_pct']?.toString() ?? '20.0') ??
            20.0;
        return runSensitivityAnalysis(rev, cst, loan, rate, tenure, variation);

      case "run_scenario_comparison":
        final rev =
            double.tryParse(args['base_revenue']?.toString() ?? '0') ?? 0.0;
        final cst =
            double.tryParse(args['base_costs']?.toString() ?? '0') ?? 0.0;
        final loan =
            double.tryParse(args['loan_amount']?.toString() ?? '0') ?? 0.0;
        final rate =
            double.tryParse(args['interest_rate']?.toString() ?? '12.0') ??
            12.0;
        final tenure =
            int.tryParse(args['loan_tenure_years']?.toString() ?? '5') ?? 5;
        return runScenarioComparison(rev, cst, loan, rate, tenure);

      case "run_cash_runway_analysis":
        final cash =
            double.tryParse(args['initial_cash']?.toString() ?? '0') ?? 0.0;
        final rev =
            double.tryParse(args['monthly_revenue']?.toString() ?? '0') ?? 0.0;
        final cst =
            double.tryParse(args['monthly_costs']?.toString() ?? '0') ?? 0.0;
        final debt =
            double.tryParse(args['monthly_debt_service']?.toString() ?? '0') ??
            0.0;
        final growth =
            double.tryParse(args['growth_rate_pct']?.toString() ?? '5.0') ??
            5.0;
        return runCashRunwayAnalysis(cash, rev, cst, debt, growth);

      case "detect_spending_patterns":
        final List<dynamic> txs = args['transactions'] is List
            ? args['transactions'] as List
            : [];
        return detectSpendingPatterns(txs);

      case "detect_subscriptions":
        final List<dynamic> txs = args['transactions'] is List
            ? args['transactions'] as List
            : [];
        return detectSubscriptions(txs);

      case "categorize_transaction":
        final desc = args['description']?.toString() ?? '';
        final amt = double.tryParse(args['amount']?.toString() ?? '0') ?? 0.0;
        final category = TransactionCategorizer.categorize(desc);
        return {
          "success": true,
          "category": category,
          "merchant": desc,
          "amount": amt,
        };

      case "query_local_transactions":
        final limit = int.tryParse(args['limit']?.toString() ?? '50') ?? 50;
        final offset = int.tryParse(args['offset']?.toString() ?? '0') ?? 0;
        final category = args['category']?.toString();
        final type = args['type']?.toString();
        final startDate =
            args['startDate']?.toString() ?? args['start_date']?.toString();
        final endDate =
            args['endDate']?.toString() ?? args['end_date']?.toString();
        try {
          final txs = await DatabaseHelper().getTransactions(
            limit: limit,
            offset: offset,
            category: category,
            type: type,
            startDate: startDate,
            endDate: endDate,
          );
          return {"success": true, "transactions": txs, "count": txs.length};
        } catch (e) {
          return {"success": false, "error": e.toString()};
        }

      case "get_local_spending_summary":
        final startDate =
            args['startDate']?.toString() ?? args['start_date']?.toString();
        final endDate =
            args['endDate']?.toString() ?? args['end_date']?.toString();
        try {
          final summary = await DatabaseHelper().getTransactionSummary(
            startDate: startDate,
            endDate: endDate,
          );
          return {
            "success": true,
            "summary": summary ?? {"total_income": 0.0, "total_expenses": 0.0},
          };
        } catch (e) {
          return {"success": false, "error": e.toString()};
        }

      case "get_local_category_breakdown":
        final startDate =
            args['startDate']?.toString() ?? args['start_date']?.toString();
        final endDate =
            args['endDate']?.toString() ?? args['end_date']?.toString();
        try {
          final breakdown = await DatabaseHelper().getCategoryBreakdown(
            startDate: startDate,
            endDate: endDate,
          );
          return {"success": true, "breakdown": breakdown};
        } catch (e) {
          return {"success": false, "error": e.toString()};
        }

      case "parse_pdf_statement":
      case "parse_bank_statement":
        final path =
            args['file_path']?.toString() ?? args['path']?.toString() ?? '';
        try {
          var txs = await NativePdfParser.parseStatement(path);
          if (txs.isEmpty) {
            debugPrint(
              '[LocalToolsService] Native parser returned 0 transactions. Falling back to AI Core extraction...',
            );
            final file = File(path);
            if (await file.exists()) {
              final bytes = await file.readAsBytes();
              final document = PdfDocument(inputBytes: bytes);
              final pageCount = document.pages.count;
              final StringBuffer fullText = StringBuffer();
              for (int i = 0; i < pageCount && i < 10; i++) {
                final text = PdfTextExtractor(
                  document,
                ).extractText(startPageIndex: i, endPageIndex: i);
                fullText.writeln(text);
              }
              document.dispose();
              final rawText = fullText.toString();
              if (rawText.trim().isNotEmpty) {
                txs = await localAIService.extractTransactionsWithAICore(
                  rawText,
                );
                debugPrint(
                  '[LocalToolsService] AI Core extraction retrieved ${txs.length} transactions.',
                );
              }
            }
          }
          return {
            "success": true,
            "transactions": txs,
            "imported_count": txs.length,
          };
        } catch (e) {
          return {"success": false, "error": e.toString()};
        }

      // Actions
      case "create_budget":
        final cat = args['category']?.toString() ?? 'Other';
        final amt = double.tryParse(args['amount']?.toString() ?? '0') ?? 0.0;
        final period = args['period']?.toString() ?? 'monthly';
        return prepareCreateBudget(cat, amt, period);

      case "create_savings_goal":
        final name = args['name']?.toString() ?? 'Goal';
        final amt =
            double.tryParse(args['target_amount']?.toString() ?? '0') ?? 0.0;
        final dl = args['deadline']?.toString();
        return prepareCreateGoal(name, amt, dl);

      case "add_transaction":
        final rawAmt =
            args['amount'] ??
            args['amt'] ??
            args['price'] ??
            args['value'] ??
            '0';
        final amt = DatabaseHelper.parseRobustAmount(rawAmt);
        final desc =
            args['description']?.toString() ??
            args['desc']?.toString() ??
            args['title']?.toString() ??
            'Transaction';
        final cat =
            args['category']?.toString() ?? args['cat']?.toString() ?? 'Other';
        final type = DatabaseHelper.parseRobustType(
          args['type'] ?? args['direction'],
          rawAmt,
          desc,
        );
        final proposed = prepareAddTransaction(amt, desc, cat, type);
        if (args['date'] != null) {
          (proposed['action_data'] as Map<String, dynamic>)['date'] =
              args['date'];
          proposed['confirmation_message'] =
              '${proposed['confirmation_message']} Date: ${args['date']}';
        }
        return proposed;

      case "create_scheduled_payment":
        final name = args['name']?.toString() ?? 'Payment';
        final amt = double.tryParse(args['amount']?.toString() ?? '0') ?? 0.0;
        final cat = args['category']?.toString() ?? 'Other';
        final due =
            args['due_date']?.toString() ?? args['dueDate']?.toString() ?? '';
        final freq = args['frequency']?.toString() ?? 'monthly';
        return prepareCreateScheduledPayment(name, amt, cat, due, freq);

      case "navigate_to_screen":
        final screen = args['screen']?.toString() ?? 'dashboard';
        return {
          "success": true,
          "action_type": "navigation",
          "action_data": {"screen": screen},
          "message": "Navigating to $screen...",
        };

      case "trigger_haptic":
        final type = args['type']?.toString() ?? 'medium';
        return {
          "success": true,
          "action_type": "haptic",
          "action_data": {"type": type},
          "message": "Haptic feedback triggered.",
        };

      case "set_theme":
        final themeStr = args['theme']?.toString() ?? 'system';
        return {
          "success": true,
          "action_type": "set_theme",
          "action_data": {"theme": themeStr},
          "message": "Theme changed to $themeStr.",
        };

      default:
        return {"success": false, "error": "Unknown tool: $toolName"};
    }
  }

  // ==================== HELPERS ====================

  String _formatAmount(double val) {
    final formatter = NumberFormat("#,##,###.##", "en_IN");
    return formatter.format(val);
  }

  String _capitalize(String s) {
    if (s.isEmpty) return "";
    return s
        .split(' ')
        .map(
          (word) => word.isNotEmpty
              ? '${word[0].toUpperCase()}${word.substring(1)}'
              : '',
        )
        .join(' ');
  }

  String _getWeekdayName(int day) {
    switch (day) {
      case DateTime.monday:
        return "Monday";
      case DateTime.tuesday:
        return "Tuesday";
      case DateTime.wednesday:
        return "Wednesday";
      case DateTime.thursday:
        return "Thursday";
      case DateTime.friday:
        return "Friday";
      case DateTime.saturday:
        return "Saturday";
      case DateTime.sunday:
        return "Sunday";
      default:
        return "Unknown";
    }
  }

  String _normalizeMerchantForSubscription(String name) {
    if (name.isEmpty) return "unknown";
    String cleaned = name.trim();

    // Strip common banking transaction prefixes (UPI, POS, NEFT, etc.)
    final prefixRegex = RegExp(
      r'^(upi/|upi-|pos\s+|neft/|imps/|atm/|inb/|ft/|rtgs/|imps-|netbanking/|transfer\s+to\s+|payment\s+to\s+)',
      caseSensitive: false,
    );
    cleaned = cleaned.replaceAll(prefixRegex, '');

    // Strip pure digit strings of length 6 or more (transaction IDs / reference numbers)
    cleaned = cleaned.replaceAll(RegExp(r'\b\d{6,20}\b'), '');

    cleaned = cleaned.toLowerCase();

    // Replace punctuation except alphanumeric characters and spaces
    cleaned = cleaned.replaceAll(RegExp(r'[^\w\s]'), ' ');

    // Clean up domain-like suffix and corporate suffix indicators
    for (final suffix in [
      ' .com',
      ' com',
      ' inc',
      ' ltd',
      ' private',
      ' limited',
      ' pvt',
    ]) {
      cleaned = cleaned.replaceAll(suffix, '');
    }

    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    return cleaned.isNotEmpty ? cleaned : "unknown";
  }

  Map<String, dynamic> _analyzeSubscriptionPattern(
    List<Map<String, dynamic>> txs,
  ) {
    final amounts = txs.map((t) => t['amount'] as double).toList();
    final List<DateTime> dates = [];
    for (final t in txs) {
      try {
        final d = DateTime.parse(t['date'].toString().substring(0, 10));
        dates.add(d);
      } catch (e) {
        debugPrint('[LocalTools] Error parsing subscription date: $e');
      }
    }

    if (dates.length < 2) {
      return {
        'is_subscription': false,
        'is_recurring_habit': false,
        'frequency': 'irregular',
      };
    }

    // Sort by date
    final zipped = List.generate(
      dates.length,
      (i) => _ZipPair(dates[i], amounts[i]),
    )..sort((a, b) => a.date.compareTo(b.date));

    final sortedDates = zipped.map((z) => z.date).toList();
    final sortedAmounts = zipped.map((z) => z.amount).toList();

    final deltas = <double>[];
    for (int i = 0; i < sortedDates.length - 1; i++) {
      deltas.add(
        sortedDates[i + 1].difference(sortedDates[i]).inDays.toDouble(),
      );
    }

    final avgDelta = deltas.reduce((a, b) => a + b) / deltas.length;
    final deltaSd = _stdev(deltas);
    final avgAmount =
        sortedAmounts.reduce((a, b) => a + b) / sortedAmounts.length;
    final amountSd = _stdev(sortedAmounts);
    final amountCv = avgAmount > 0 ? (amountSd / avgAmount) : 0.0;

    String frequency = 'irregular';
    if (avgDelta <= 8) {
      frequency = 'weekly';
    } else if (avgDelta <= 16) {
      frequency = 'bi-weekly';
    } else if (avgDelta <= 35) {
      frequency = 'monthly';
    } else if (avgDelta <= 100) {
      frequency = 'quarterly';
    } else if (avgDelta >= 330 && avgDelta <= 385) {
      frequency = 'yearly';
    }

    // Strengthen subscription rule: min 3 occurrences to be classified as subscription
    final isSub = deltaSd <= 5.0 && amountCv <= 0.12 && txs.length >= 3;
    final isHabit = !isSub && avgDelta <= 35 && txs.length >= 3;

    final occScore = (txs.length / 12.0).clamp(0.0, 1.0);
    final timeScore = (1.0 - (deltaSd / 10.0)).clamp(0.0, 1.0);
    final amountScore = (1.0 - (amountCv / 0.5)).clamp(0.0, 1.0);
    final confidence = occScore * 0.4 + timeScore * 0.3 + amountScore * 0.3;

    String? nextExpected;
    if (frequency != 'irregular' && sortedDates.isNotEmpty) {
      nextExpected = DateFormat(
        'yyyy-MM-dd',
      ).format(sortedDates.last.add(Duration(days: avgDelta.round())));
    }

    return {
      'is_subscription': isSub,
      'is_recurring_habit': isHabit,
      'frequency': frequency,
      'avg_amount': double.parse(avgAmount.toStringAsFixed(2)),
      'next_expected': nextExpected,
      'confidence': double.parse(confidence.toStringAsFixed(2)),
    };
  }

  double _stdev(List<double> values) {
    if (values.length < 2) return 0.0;
    final mean = values.reduce((a, b) => a + b) / values.length;
    final variance =
        values.map((v) => math.pow(v - mean, 2)).reduce((a, b) => a + b) /
        (values.length - 1);
    return math.sqrt(variance);
  }

  double _normalizeAmountToMonthly(double amount, String frequency) {
    final multipliers = {
      'weekly': 4.33,
      'bi-weekly': 2.17,
      'monthly': 1.0,
      'quarterly': 0.33,
      'yearly': 0.0833,
      'irregular': 1.0,
    };
    return amount * (multipliers[frequency] ?? 1.0);
  }

  double _calculateOldRegimeTax(double taxableIncome) {
    if (taxableIncome <= 250000) return 0.0;
    double tax = 0.0;
    if (taxableIncome <= 500000) {
      tax = (taxableIncome - 250000) * 0.05;
      // Tax rebate u/s 87A if taxable income <= 5L
      if (taxableIncome <= 500000) return 0.0;
    } else if (taxableIncome <= 1000000) {
      tax = 12500 + (taxableIncome - 500000) * 0.20;
    } else {
      tax = 112500 + (taxableIncome - 1000000) * 0.30;
    }
    return tax * 1.04; // Add 4% cess
  }

  double _calculateNewRegimeTax(double income) {
    // 2024-25 budget tax slabs
    if (income <= 300000) return 0.0;
    double tax = 0.0;
    if (income <= 700000) {
      // Rebate u/s 87A: No tax if income <= 7L
      return 0.0;
    }

    // Slab rates
    if (income <= 600000) {
      tax = (income - 300000) * 0.05;
    } else if (income <= 900000) {
      tax = 15000 + (income - 600000) * 0.10;
    } else if (income <= 1200000) {
      tax = 45000 + (income - 900000) * 0.15;
    } else if (income <= 1500000) {
      tax = 90000 + (income - 1200000) * 0.20;
    } else {
      tax = 150000 + (income - 1500000) * 0.30;
    }
    return tax * 1.04; // Add 4% cess
  }
}

class _ZipPair {
  final DateTime date;
  final double amount;
  _ZipPair(this.date, this.amount);
}
