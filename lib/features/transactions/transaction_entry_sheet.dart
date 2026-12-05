import 'package:flutter/material.dart';
import '../../core/constants/categories.dart';
import '../../core/widgets/interactive_haptic_widgets.dart';

/// A single-flight manual entry form. Failed saves retain the user's input.
class TransactionEntrySheet extends StatefulWidget {
  final Future<int> Function(Map<String, dynamic>) onSave;
  const TransactionEntrySheet({super.key, required this.onSave});

  @override
  State<TransactionEntrySheet> createState() => _TransactionEntrySheetState();
}

class _TransactionEntrySheetState extends State<TransactionEntrySheet> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  String _type = 'expense';
  String _category = Categories.expense.first;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  double? get _value =>
      double.tryParse(_amount.text.trim().replaceAll(',', ''));

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = await widget.onSave({
        'amount': _value!,
        'description': _title.text.trim(),
        'category': _category,
        'type': _type,
        'date': DateTime.now().toIso8601String(),
        'paymentMethod': 'Manual',
      });
      if (!mounted) return;
      if (id > 0) {
        HapticHelper.light();
        Navigator.of(context).pop(true);
        return;
      }
      setState(
        () => _error = id == -2
            ? 'This entry is already in your ledger.'
            : 'Could not save this entry. Your details are still here. Please try again.',
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not save this entry. Your details are still here. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            12,
            24,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Add transaction',
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(
                  'A clear record, one entry at a time.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    for (final type in ['expense', 'income'])
                      ChoiceChip(
                        label: Text(type == 'expense' ? 'Expense' : 'Income'),
                        avatar: Icon(
                          type == 'expense'
                              ? Icons.arrow_outward
                              : Icons.south_west,
                          size: 18,
                        ),
                        selected: _type == type,
                        onSelected: _saving
                            ? null
                            : (selected) {
                                if (!selected || _type == type) return;
                                HapticHelper.selection();
                                setState(() {
                                  _type = type;
                                  _category = Categories.getForType(type).first;
                                });
                              },
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _amount,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  style: theme.textTheme.headlineMedium,
                  decoration: const InputDecoration(
                    labelText: 'Amount',
                    prefixText: '₹ ',
                    hintText: '0.00',
                  ),
                  validator: (_) =>
                      _value == null || !_value!.isFinite || _value! <= 0
                      ? 'Enter an amount greater than zero.'
                      : null,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _title,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    hintText: 'For example, groceries',
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Add a short description.'
                      : null,
                  onFieldSubmitted: (_) => _save(),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<String>(
                  key: ValueKey(_type),
                  initialValue: _category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: Categories.getForType(_type)
                      .map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(c, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: _saving
                      ? null
                      : (value) {
                          if (value != null) setState(() => _category = value);
                        },
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: Text(_saving ? 'Saving…' : 'Save transaction'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
