import 'dart:convert';
import '../models/models.dart';

/// Matching recorded details are candidates for review, never proof of a
/// duplicate. Repeated manual purchases can legitimately have identical details.
class TransactionDuplicateReview {
  static List<List<TransactionModel>> candidates(List<TransactionModel> rows) {
    final groups = <String, List<TransactionModel>>{};
    for (final row in rows) {
      if (row.id == null) continue;
      final key = jsonEncode([
        row.date.toIso8601String(),
        row.time,
        (row.amount * 100).round(),
        row.type,
        row.description.trim(),
        row.merchant?.trim(),
        row.category,
        row.paymentMethod,
        row.notes,
        row.receiptUrl,
        row.userProfileId,
      ]);
      groups.putIfAbsent(key, () => []).add(row);
    }
    return groups.values.where((group) => group.length > 1).toList();
  }
}
