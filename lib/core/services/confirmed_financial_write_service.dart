import 'package:sqflite_sqlcipher/sqflite.dart';
import '../constants/categories.dart';
import 'database_helper.dart';
import 'financial_action_validator.dart';

/// Called only by the explicit confirmation button. A checklist is all-or-nothing.
class ConfirmedFinancialWriteService {
  ConfirmedFinancialWriteService({Database? database})
    : _providedDatabase = database;
  final Database? _providedDatabase;
  Future<void> commit(
    String requestId,
    String action,
    Map<String, dynamic> args,
  ) async {
    final error = FinancialActionValidator.validate(action, args);
    if (error != null) throw ArgumentError(error);
    final db = _providedDatabase ?? await DatabaseHelper().database;
    await db.execute(
      'CREATE TABLE IF NOT EXISTS confirmed_actions (request_id TEXT PRIMARY KEY, committed_at TEXT NOT NULL)',
    );
    await db.transaction((txn) async {
      if ((await txn.query(
        'confirmed_actions',
        where: 'request_id = ?',
        whereArgs: [requestId],
      )).isNotEmpty) {
        return;
      }
      if (action == 'checklist') {
        for (final item in args['approved_items'] as List) {
          await _insert(
            txn,
            item['type'] as String,
            Map<String, dynamic>.from(item['data'] as Map),
          );
        }
      } else {
        await _insert(txn, action, args);
      }
      await txn.insert('confirmed_actions', {
        'request_id': requestId,
        'committed_at': DateTime.now().toUtc().toIso8601String(),
      });
    });
    // Derived totals are also recalculated on page load. A failure here must
    // not turn a successful financial commit into a repeatable action.
    if (_providedDatabase == null) {
      try {
        await DatabaseHelper().recalculateBudgetSpending();
      } catch (_) {}
    }
  }

  double _amount(dynamic value) =>
      value is num ? value.toDouble() : double.parse(value as String);
  Future<void> _insert(
    Transaction txn,
    String action,
    Map<String, dynamic> a,
  ) async {
    final category = Categories.normalize(a['category']?.toString() ?? 'Other');
    switch (action) {
      case 'add_transaction':
        await txn.insert('transactions', {
          'amount': _amount(a['amount']),
          'description': a['description'],
          'category': category,
          'date': a['date'] ?? DateTime.now().toIso8601String(),
          'type': a['type'],
          'paymentMethod': 'manual',
          'is_synced': 0,
        });
      case 'create_budget':
        await txn.insert('budgets', {
          'category': category,
          'limit_amount': _amount(a['amount']),
          'spent_amount': 0,
          'period': a['period'] ?? 'monthly',
        });
      case 'create_savings_goal':
        await txn.insert('goals', {
          'name': a['name'],
          'target_amount': _amount(a['target_amount']),
          'saved_amount': 0,
          'deadline': a['deadline'],
        });
      case 'create_scheduled_payment':
        await txn.insert('scheduled_payments', {
          'name': a['name'],
          'amount': _amount(a['amount']),
          'category': category,
          'due_date': a['due_date'],
          'frequency': a['frequency'] ?? 'monthly',
          'is_autopay': 0,
          'is_active': 1,
        });
      default:
        throw ArgumentError('Unsupported action');
    }
  }
}
