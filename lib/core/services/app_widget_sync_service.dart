import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'database_helper.dart';

/// App Widget Sync Service
/// Syncs today's total spending and safe monthly budget to the Android Home Screen Widget.
class AppWidgetSyncService {
  static const MethodChannel _channel = MethodChannel('com.vitt/app_widget');
  static final DatabaseHelper _dbHelper = DatabaseHelper();

  /// Update Android home screen widget with latest financial numbers
  static Future<void> syncWidgetData({required String userId}) async {
    try {
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day).toIso8601String();
      final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59).toIso8601String();

      final allTxns = await _dbHelper.getTransactions(limit: 200);

      double spentToday = 0.0;
      for (final t in allTxns) {
        final date = t['date'] as String? ?? '';
        final type = (t['type'] as String? ?? 'expense').toLowerCase();
        final amt = (t['amount'] as num?)?.toDouble() ?? 0.0;

        if (type == 'expense' && date.compareTo(todayStart) >= 0 && date.compareTo(todayEnd) <= 0) {
          spentToday += amt;
        }
      }

      final spentTodayFormatted = '₹${NumberFormat('#,##,##0').format(spentToday)}';

      // Safe daily/monthly budget calculation
      final budgets = await _dbHelper.getBudgets();

      double totalMonthlyBudget = 0.0;
      for (final b in budgets) {
        totalMonthlyBudget += (b['amount'] as num?)?.toDouble() ?? 0.0;
      }

      final safeBudgetFormatted = totalMonthlyBudget > 0
          ? '₹${NumberFormat('#,##,##0').format(totalMonthlyBudget)}'
          : '₹ --';

      await _channel.invokeMethod('updateWidget', {
        'spentToday': spentTodayFormatted,
        'safeBudget': safeBudgetFormatted,
      });

      debugPrint('[AppWidgetSyncService] Synced widget data: today=$spentTodayFormatted, budget=$safeBudgetFormatted');
    } catch (e) {
      debugPrint('[AppWidgetSyncService] Error syncing widget: $e');
    }
  }
}
