import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/services/database_helper.dart';
import '../../core/services/notification_capture_store.dart';
import '../../core/services/notification_transaction_service.dart';

class NotificationReviewScreen extends StatefulWidget {
  const NotificationReviewScreen({super.key});
  @override
  State<NotificationReviewScreen> createState() =>
      _NotificationReviewScreenState();
}

class _NotificationReviewScreenState extends State<NotificationReviewScreen> {
  List<Map<String, dynamic>> _reviews = [], _recent = [];
  String? _error;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = await DatabaseHelper().database;
      await NotificationCaptureStore.ensureSchema(db);
      final reviews = await db.query(
        'notification_reviews',
        orderBy: 'created_at DESC',
      );
      final recent = await db.rawQuery(
        'SELECT r.event_id, r.package, r.reason, t.* FROM notification_receipts r JOIN transactions t ON t.id = r.transaction_id ORDER BY r.captured_at DESC LIMIT 30',
      );
      if (mounted) {
        setState(() {
          _reviews = reviews;
          _recent = recent;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not load reviews. Your records are unchanged.',
        );
      }
    }
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
      await _load();
      NotificationTransactionService.onTransactionDetected.add({
        'refresh': true,
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save this change. Please retry.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject(Map<String, dynamic> review) => _run(() async {
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      await txn.delete(
        'notification_reviews',
        where: 'event_id = ?',
        whereArgs: [review['event_id']],
      );
      await txn.update(
        'notification_receipts',
        {'disposition': 'rejected', 'reason': 'Rejected by you'},
        where: 'event_id = ?',
        whereArgs: [review['event_id']],
      );
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Review rejected'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => _run(() async {
            await db.transaction((txn) async {
              await txn.insert('notification_reviews', review);
              await txn.update(
                'notification_receipts',
                {'disposition': 'review', 'reason': review['reason']},
                where: 'event_id = ?',
                whereArgs: [review['event_id']],
              );
            });
          }),
        ),
      ),
    );
  });
  Future<void> _correct(Map<String, dynamic> review) async {
    final candidate = review['candidate'] == null
        ? <String, dynamic>{}
        : jsonDecode(review['candidate'] as String) as Map<String, dynamic>;
    final amount = TextEditingController(
      text: candidate['amount']?.toString() ?? '',
    );
    final description = TextEditingController(
      text: candidate['description']?.toString() ?? '',
    );
    final category = TextEditingController(
      text: candidate['category']?.toString() ?? 'Uncategorized',
    );
    final date = TextEditingController(
      text:
          candidate['date']?.toString() ??
          DateTime.fromMillisecondsSinceEpoch(
            review['created_at'] as int,
          ).toIso8601String().split('T').first,
    );
    var type = candidate['type']?.toString() ?? 'expense';
    var remember = false;
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Confirm transaction'),
          content: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: amount,
                    decoration: const InputDecoration(labelText: 'Amount (₹)'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) {
                      final n = double.tryParse(value ?? '');
                      return n != null && n.isFinite && n > 0
                          ? null
                          : 'Enter a positive amount';
                    },
                  ),
                  TextFormField(
                    controller: description,
                    decoration: const InputDecoration(
                      labelText: 'Merchant or description',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a description'
                        : null,
                  ),
                  TextFormField(
                    controller: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a category'
                        : null,
                  ),
                  TextFormField(
                    controller: date,
                    decoration: const InputDecoration(
                      labelText: 'Date (YYYY-MM-DD)',
                    ),
                    validator: (value) => DateTime.tryParse(value ?? '') == null
                        ? 'Enter a valid date'
                        : null,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    decoration: const InputDecoration(labelText: 'Direction'),
                    items: const [
                      DropdownMenuItem(
                        value: 'expense',
                        child: Text('Expense'),
                      ),
                      DropdownMenuItem(value: 'income', child: Text('Income')),
                    ],
                    onChanged: (value) => type = value!,
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Use this category for this merchant in future',
                    ),
                    value: remember,
                    onChanged: (value) =>
                        update(() => remember = value ?? false),
                  ),
                  const Text('Saving adds this amount to your local totals.'),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(ctx, true);
              },
              child: const Text('Confirm and save'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      final corrected = {
        ...candidate,
        'amount': double.parse(amount.text),
        'description': description.text.trim(),
        'merchant': description.text.trim(),
        'category': category.text.trim(),
        'date': date.text.trim(),
        'type': type,
      };
      await _run(() async {
        final helper = DatabaseHelper();
        final id = await NotificationCaptureStore.acceptReview(
          await helper.database,
          review['event_id'] as String,
          corrected,
          rememberCategory: remember,
        );
        await helper.refreshAfterCapturedTransaction({'id': id, ...corrected});
      });
    }
    amount.dispose();
    description.dispose();
    category.dispose();
    date.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Payment reviews')),
    body: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(),
            ),
          const Text(
            'Items awaiting review stay outside your totals. Check the source and confirm the amount before saving.',
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_reviews.isEmpty)
            const ListTile(
              leading: Icon(Icons.check_circle_outline),
              title: Text('No payments need review'),
            ),
          for (final review in _reviews)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review['reason'] as String,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${(jsonDecode(review['payload'] as String) as Map)['package']}',
                    ),
                    Text(
                      '${(jsonDecode(review['payload'] as String) as Map)['text'] ?? ''}',
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: () => _reject(review),
                          child: const Text('Reject'),
                        ),
                        FilledButton(
                          onPressed: () => _correct(review),
                          child: const Text('Review & correct'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          Text(
            'Recent captured payments',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          for (final row in _recent)
            ListTile(
              title: Text('${row['description']} · ₹${row['amount']}'),
              subtitle: Text(
                '${row['type']} · ${row['date']}\n${row['package']} · ${row['reason']}',
              ),
              isThreeLine: true,
              trailing: TextButton(
                onPressed: () => _run(() async {
                  final helper = DatabaseHelper();
                  await NotificationCaptureStore.undoPosting(
                    await helper.database,
                    row['event_id'] as String,
                  );
                  await helper.recalculateBudgetSpending();
                }),
                child: const Text('Undo'),
              ),
            ),
        ],
      ),
    ),
  );
}
