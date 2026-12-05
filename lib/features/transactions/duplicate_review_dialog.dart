import 'package:flutter/material.dart';
import '../../core/models/models.dart';

Future<Set<int>?> showDuplicateTransactionReview(
  BuildContext context,
  List<List<TransactionModel>> groups,
) {
  final selected = <int>{};
  return showDialog<Set<int>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Review possible repeats'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Matching details can be separate purchases. Select only records you want to remove. Keep at least one record in each group.',
                ),
                for (var index = 0; index < groups.length; index++) ...[
                  const SizedBox(height: 16),
                  Text('Group ${index + 1}'),
                  for (final row in groups[index])
                    CheckboxListTile(
                      key: ValueKey('repeat-${row.id}'),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        '${row.description} · ₹${row.amount.toStringAsFixed(2)}',
                      ),
                      subtitle: Text(
                        '${row.date.toIso8601String()} · ${row.type}\nRecord ${row.id} · ${row.merchant ?? row.category}',
                      ),
                      value: selected.contains(row.id),
                      onChanged:
                          !selected.contains(row.id) &&
                              groups[index]
                                      .where((r) => selected.contains(r.id))
                                      .length >=
                                  groups[index].length - 1
                          ? null
                          : (checked) => setDialogState(() {
                              if (checked == true) {
                                selected.add(row.id!);
                              } else {
                                selected.remove(row.id);
                              }
                            }),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: selected.isEmpty
                ? null
                : () => Navigator.pop(context, Set<int>.from(selected)),
            child: Text('Review deletion (${selected.length})'),
          ),
        ],
      ),
    ),
  );
}
