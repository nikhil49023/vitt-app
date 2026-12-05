import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../main.dart' show authService;
import '../../core/theme/app_theme.dart';
import '../../core/services/data_service.dart';
import '../../core/services/database_helper.dart';
import '../../core/services/notification_transaction_service.dart';
import '../../core/widgets/import_dialog.dart';
import '../../core/widgets/lotus_petal_painter.dart';
import '../../core/widgets/push_notification_banner.dart';

class TransactionsScreen extends StatefulWidget {
  final bool showAppBar;
  const TransactionsScreen({super.key, this.showAppBar = true});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final DataService dataService = DataService();
  String get _userId => authService.currentUserId;

  bool _isLoading = true;
  List<TransactionData> _transactions = [];
  String _filterType = 'all';

  String? _filterCategory;
  DateTimeRange? _filterDateRange;
  double? _filterMinAmount;
  double? _filterMaxAmount;

  final List<String> _categories = [
    'Groceries', 'Food & Dining', 'Transportation', 'Utilities', 'Rent & Housing',
    'Entertainment', 'Healthcare', 'Education', 'Shopping', 'Salary & Income',
    'Freelance', 'Investment', 'Insurance', 'EMI & Loans', 'Personal Care',
    'Travel', 'Subscriptions', 'Transfer', 'Other',
  ];

  bool _isSelectionMode = false;
  final Set<int> _selectedIds = {};
  @override
  void initState() {
    super.initState();
    _loadTransactions();
    _startNotificationListener();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _startNotificationListener() async {
    try {
      final notifService = NotificationTransactionService();
      if (!await _isNotificationParsingEnabled()) return;
      if (!await notifService.isListenerEnabled()) return;
      await notifService.startListening();
    } catch (e) {
      debugPrint('[TransactionsScreen] Error starting notification listener: $e');
    }
  }

  Future<bool> _isNotificationParsingEnabled() async {
    try {
      final db = await DatabaseHelper().database;
      final settings = await db.query(
        'app_settings',
        where: 'key IN (?, ?)',
        whereArgs: ['notification_parsing_enabled', 'sms_parsing_enabled'],
      );
      String? notificationValue;
      String? legacySmsValue;
      for (final row in settings) {
        final key = row['key']?.toString();
        final value = row['value']?.toString();
        if (key == 'notification_parsing_enabled') {
          notificationValue = value;
        } else if (key == 'sms_parsing_enabled') {
          legacySmsValue = value;
        }
      }
      final resolvedValue = notificationValue ?? legacySmsValue;
      if (resolvedValue == null) return false;
      return resolvedValue == '1';
    } catch (e) {
      return false;
    }
  }

  Future<void> _loadTransactions() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final transactions = await dataService.getTransactions(_userId);
      if (mounted) {
        setState(() {
          _transactions = transactions;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading transactions: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteSelectedTransactions() async {
    final count = _selectedIds.length;
    final theme = Theme.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LotusPetalContainer(
                  width: 52, height: 56,
                  color: AppColors.expense.withValues(alpha: 0.10),
                  child: const Icon(Icons.delete_outline_rounded, color: AppColors.expense, size: 22),
                ),
                const SizedBox(height: 16),
                Text('Delete $count Transaction${count > 1 ? 's' : ''}?',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text('This cannot be undone.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                  textAlign: TextAlign.center),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context, false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context, true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.expense,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        child: const Text('Delete'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (confirmed == true) {
      setState(() => _isLoading = true);
      int successCount = 0;
      for (final id in _selectedIds) {
        final success = await dataService.deleteTransaction(_userId, id);
        if (success) successCount++;
      }
      _selectedIds.clear();
      _isSelectionMode = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Deleted $successCount transaction${successCount != 1 ? 's' : ''}'),
            backgroundColor: AppColors.income,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
        _loadTransactions();
      }
    }
  }

  void _toggleSelection(int id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (_selectedIds.isEmpty) _isSelectionMode = false;
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _selectAll() {
    setState(() {
      if (_selectedIds.length == _filteredTransactions.length) {
        _selectedIds.clear();
      } else {
        _selectedIds.clear();
        for (var t in _filteredTransactions) {
          if (t.id != null) _selectedIds.add(t.id!);
        }
      }
    });
  }

  void _findDuplicates() {
    final Map<String, List<TransactionData>> grouped = {};
    for (var tx in _transactions) {
      final key = '${tx.date.toIso8601String().substring(0, 10)}_${tx.amount.toStringAsFixed(2)}';
      grouped.putIfAbsent(key, () => []).add(tx);
    }
    final duplicateIds = <int>{};
    for (var group in grouped.values) {
      if (group.length > 1) {
        for (int i = 1; i < group.length; i++) {
          if (group[i].id != null) duplicateIds.add(group[i].id!);
        }
      }
    }
    if (duplicateIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('No duplicate transactions found'),
          backgroundColor: AppColors.income,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }
    setState(() {
      _isSelectionMode = true;
      _selectedIds.clear();
      _selectedIds.addAll(duplicateIds);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Found ${duplicateIds.length} potential duplicate${duplicateIds.length > 1 ? 's' : ''}'),
        backgroundColor: AppColors.warning,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        action: SnackBarAction(label: 'Delete All', textColor: Colors.white, onPressed: _deleteSelectedTransactions),
      ),
    );
  }

  List<TransactionData> get _filteredTransactions {
    var filtered = _transactions;
    if (_filterType != 'all') filtered = filtered.where((t) => t.type == _filterType).toList();
    if (_filterCategory != null) {
      filtered = filtered.where((t) => t.category.toLowerCase() == _filterCategory!.toLowerCase()).toList();
    }
    if (_filterDateRange != null) {
      filtered = filtered.where((t) =>
          t.date.isAfter(_filterDateRange!.start.subtract(const Duration(days: 1))) &&
          t.date.isBefore(_filterDateRange!.end.add(const Duration(days: 1)))).toList();
    }
    if (_filterMinAmount != null) filtered = filtered.where((t) => t.amount >= _filterMinAmount!).toList();
    if (_filterMaxAmount != null) filtered = filtered.where((t) => t.amount <= _filterMaxAmount!).toList();
    return filtered;
  }

  bool get _hasActiveFilters =>
      _filterCategory != null || _filterDateRange != null || _filterMinAmount != null || _filterMaxAmount != null;

  double get _totalIncome => _filteredTransactions.where((t) => t.type == 'income').fold(0.0, (s, t) => s + t.amount);
  double get _totalExpense => _filteredTransactions.where((t) => t.type == 'expense').fold(0.0, (s, t) => s + t.amount);

  void _showNotificationSyncSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final notifService = NotificationTransactionService();
        return FutureBuilder<bool>(
          future: notifService.isListenerEnabled(),
          builder: (context, snapshot) {
            final isEnabled = snapshot.data ?? false;
            return Padding(
              padding: EdgeInsets.only(
                left: 20, right: 20, top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'UPI Apps Transaction Auto-Sync',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (isEnabled ? AppColors.income : AppColors.expense).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          isEnabled ? 'ACTIVE' : 'INACTIVE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isEnabled ? AppColors.income : AppColors.expense,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Operates 100% on-device. Listens for payment notifications from GPay, PhonePe, Paytm, CRED, and BHIM with strict OTP code filtering.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () async {
                      await notifService.openListenerSettings();
                      if (context.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.settings_suggest_rounded, size: 18),
                    label: Text(isEnabled ? 'Manage Notification Listener Access' : 'Enable Notification Listener Access'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandBlue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showMaterialBanner(
                        MaterialBanner(
                          backgroundColor: Colors.transparent,
                          elevation: 0,
                          content: PushNotificationBanner(
                            title: 'UPI Transaction Detected',
                            message: 'Paid ₹350 at Swiggy via PhonePe UPI',
                            amount: '₹350',
                            appName: 'PhonePe',
                            onDismiss: () {
                              ScaffoldMessenger.of(context).hideCurrentMaterialBanner();
                            },
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => ScaffoldMessenger.of(context).hideCurrentMaterialBanner(),
                              child: const Text('DISMISS'),
                            ),
                          ],
                        ),
                      );
                    },
                    icon: const Icon(Icons.notifications_active_outlined, size: 18),
                    label: const Text('Test Notification Banner Preview'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showFilterDialog() {
    String? tempCategory = _filterCategory;
    DateTimeRange? tempDateRange = _filterDateRange;
    double? tempMinAmount = _filterMinAmount;
    double? tempMaxAmount = _filterMaxAmount;
    final minController = TextEditingController(text: tempMinAmount?.toStringAsFixed(0) ?? '');
    final maxController = TextEditingController(text: tempMaxAmount?.toStringAsFixed(0) ?? '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1A0F0A) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    left: 20, right: 20, top: 12,
                    bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 36, height: 4,
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withValues(alpha: 0.2) : Colors.black.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Text('Filter', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                          const Spacer(),
                          if (_hasActiveFilters)
                            TextButton(
                              onPressed: () {
                                setModalState(() {
                                  tempCategory = null; tempDateRange = null;
                                  tempMinAmount = null; tempMaxAmount = null;
                                  minController.clear(); maxController.clear();
                                });
                              },
                              style: TextButton.styleFrom(foregroundColor: AppColors.warning),
                              child: const Text('Clear All'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _buildFilterSectionTitle(theme, 'Date Range'),
                      const SizedBox(height: 8),
                      _buildDateRangePicker(theme, isDark, tempDateRange, setModalState),
                      const SizedBox(height: 20),
                      _buildFilterSectionTitle(theme, 'Category'),
                      const SizedBox(height: 8),
                      _buildCategoryDropdown(theme, tempCategory, setModalState),
                      const SizedBox(height: 20),
                      _buildFilterSectionTitle(theme, 'Amount Range'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _buildAmountField(theme, minController, 'Min'),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildAmountField(theme, maxController, 'Max'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            setState(() {
                              _filterCategory = tempCategory;
                              _filterDateRange = tempDateRange;
                              _filterMinAmount = double.tryParse(minController.text);
                              _filterMaxAmount = double.tryParse(maxController.text);
                            });
                            Navigator.pop(context);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryDark,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            elevation: 0,
                          ),
                          child: const Text('Apply Filters', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                      SizedBox(height: MediaQuery.of(context).padding.bottom),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFilterSectionTitle(ThemeData theme, String title) {
    return Text(title, style: theme.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
      letterSpacing: 0.3,
    ));
  }

  Widget _buildDateRangePicker(ThemeData theme, bool isDark, DateTimeRange? tempDateRange, StateSetter setModalState) {
    return InkWell(
      onTap: () async {
        final picked = await showDateRangePicker(
          context: context, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDateRange: tempDateRange,
        );
        if (picked != null) setModalState(() => tempDateRange = picked);
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: tempDateRange != null
                ? AppColors.primaryDark.withValues(alpha: 0.4)
                : isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.date_range_rounded, size: 20, color: tempDateRange != null ? AppColors.primaryDark : theme.colorScheme.onSurface.withValues(alpha: 0.4)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                tempDateRange != null
                    ? '${tempDateRange.start.day}/${tempDateRange.start.month} — ${tempDateRange.end.day}/${tempDateRange.end.month}'
                    : 'Select date range',
                style: TextStyle(
                  color: tempDateRange != null ? theme.colorScheme.onSurface : theme.colorScheme.onSurface.withValues(alpha: 0.4),
                  fontWeight: tempDateRange != null ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
            ),
            if (tempDateRange != null)
              GestureDetector(
                onTap: () => setModalState(() => tempDateRange = null),
                child: Container(
                  width: 20, height: 20,
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, size: 12, color: AppColors.warning),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryDropdown(ThemeData theme, String? tempCategory, StateSetter setModalState) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: tempCategory != null
              ? AppColors.primaryDark.withValues(alpha: 0.4)
              : theme.brightness == Brightness.dark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.1),
        ),
      ),
      child: DropdownButton<String>(
        value: tempCategory,
        hint: Text('All Categories', style: TextStyle(color: theme.colorScheme.onSurface.withValues(alpha: 0.4))),
        isExpanded: true,
        underline: const SizedBox(),
        dropdownColor: theme.brightness == Brightness.dark ? const Color(0xFF2A1A12) : Colors.white,
        icon: Icon(Icons.keyboard_arrow_down_rounded, color: theme.colorScheme.onSurface.withValues(alpha: 0.4)),
        items: _categories.map((cat) => DropdownMenuItem(
          value: cat,
          child: Text(cat, style: theme.textTheme.bodyMedium),
        )).toList(),
        onChanged: (value) => setModalState(() => tempCategory = value),
      ),
    );
  }

  Widget _buildAmountField(ThemeData theme, TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 12, right: 4),
          child: Text('₹', style: GoogleFonts.jetBrainsMono(
            fontSize: 15, fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
          )),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 36),
        filled: true,
        fillColor: theme.brightness == Brightness.dark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.withValues(alpha: 0.05),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: theme.brightness == Brightness.dark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: theme.brightness == Brightness.dark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primaryDark, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      keyboardType: TextInputType.number,
      onChanged: (value) {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    PreferredSizeWidget? appBar;
    if (widget.showAppBar || _isSelectionMode) {
      appBar = _isSelectionMode
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() { _isSelectionMode = false; _selectedIds.clear(); }),
              ),
              title: Text('${_selectedIds.length} selected', style: const TextStyle(fontWeight: FontWeight.w600)),
              backgroundColor: isDark ? const Color(0xFF2A1A12) : Colors.white,
              surfaceTintColor: Colors.transparent,
              actions: [
                IconButton(
                  icon: Icon(_selectedIds.length == _filteredTransactions.length && _filteredTransactions.isNotEmpty
                      ? Icons.deselect : Icons.select_all_rounded),
                  tooltip: 'Select All', onPressed: _selectAll,
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded),
                    tooltip: 'Delete Selected',
                    onPressed: _selectedIds.isNotEmpty ? _deleteSelectedTransactions : null,
                    style: IconButton.styleFrom(
                      foregroundColor: _selectedIds.isNotEmpty ? AppColors.expense : theme.colorScheme.onSurface.withValues(alpha: 0.3),
                    ),
                  ),
                ),
              ],
            )
          : AppBar(
              title: Text('Transactions', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 20)),
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              actions: [
                IconButton(
                  icon: const Icon(Icons.sync_rounded),
                  tooltip: 'UPI Auto-Sync & Notifications',
                  onPressed: () => _showNotificationSyncSheet(context),
                ),
                Stack(
                  children: [
                    IconButton(
                      icon: Icon(Icons.tune_rounded, color: _hasActiveFilters ? AppColors.primaryDark : null),
                      tooltip: 'Filter', onPressed: _showFilterDialog,
                    ),
                    if (_hasActiveFilters)
                      Positioned(
                        right: 10, top: 8,
                        child: LotusPetalDot(size: 6, color: AppColors.primaryDark),
                      ),
                  ],
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_horiz_rounded),
                  tooltip: 'Options',
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  onSelected: (value) {
                    if (value == 'import') {
                      showDialog(context: context, builder: (context) => ImportTransactionsDialog(userId: _userId))
                          .then((result) { if (result == true) _loadTransactions(); });
                    } else if (value == 'find_duplicates') {
                      _findDuplicates();
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'import',
                      child: Row(children: [
                        Icon(Icons.file_upload_outlined, size: 18, color: AppColors.primaryDark),
                        const SizedBox(width: 12),
                        const Text('Import Transactions'),
                      ]),
                    ),
                    PopupMenuItem(
                      value: 'find_duplicates',
                      child: Row(children: [
                        Icon(Icons.content_copy_rounded, size: 18, color: AppColors.warning),
                        const SizedBox(width: 12),
                        const Text('Find Duplicates'),
                      ]),
                    ),
                  ],
                ),
              ],
            );
    }

    return Scaffold(
      appBar: appBar,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: Column(
            children: [
              if (!_isSelectionMode && !_isLoading && _transactions.isNotEmpty)
                _SummaryHeader(
                  totalIncome: _totalIncome,
                  totalExpense: _totalExpense,
                  transactionCount: _filteredTransactions.length,
                  isFiltered: _filterType != 'all' || _hasActiveFilters,
                ).animate().fadeIn(duration: 300.ms).slideY(begin: -0.03, end: 0, curve: Curves.easeOutCubic),

              if (!_isSelectionMode) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      _FilterChip(label: 'All', isSelected: _filterType == 'all',
                        onTap: () => setState(() => _filterType = 'all')),
                      const SizedBox(width: 8),
                      _FilterChip(label: 'Income', isSelected: _filterType == 'income',
                        onTap: () => setState(() => _filterType = 'income'), color: AppColors.income),
                      const SizedBox(width: 8),
                      _FilterChip(label: 'Expense', isSelected: _filterType == 'expense',
                        onTap: () => setState(() => _filterType = 'expense'), color: AppColors.expense),
                    ],
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      _CategoryChip(
                        label: 'All Categories',
                        icon: Icons.apps_rounded,
                        isSelected: _filterCategory == null,
                        onTap: () => setState(() => _filterCategory = null),
                      ),
                      const SizedBox(width: 8),
                      _CategoryChip(
                        label: 'Food & Dining',
                        icon: Icons.fastfood_outlined,
                        isSelected: _filterCategory == 'Food & Dining',
                        onTap: () => setState(() => _filterCategory = _filterCategory == 'Food & Dining' ? null : 'Food & Dining'),
                      ),
                      const SizedBox(width: 8),
                      _CategoryChip(
                        label: 'Groceries',
                        icon: Icons.shopping_cart_outlined,
                        isSelected: _filterCategory == 'Groceries',
                        onTap: () => setState(() => _filterCategory = _filterCategory == 'Groceries' ? null : 'Groceries'),
                      ),
                      const SizedBox(width: 8),
                      _CategoryChip(
                        label: 'Transportation',
                        icon: Icons.directions_car_outlined,
                        isSelected: _filterCategory == 'Transportation',
                        onTap: () => setState(() => _filterCategory = _filterCategory == 'Transportation' ? null : 'Transportation'),
                      ),
                      const SizedBox(width: 8),
                      _CategoryChip(
                        label: 'Shopping',
                        icon: Icons.shopping_bag_outlined,
                        isSelected: _filterCategory == 'Shopping',
                        onTap: () => setState(() => _filterCategory = _filterCategory == 'Shopping' ? null : 'Shopping'),
                      ),
                      const SizedBox(width: 8),
                      _CategoryChip(
                        label: 'Utilities',
                        icon: Icons.lightbulb_outlined,
                        isSelected: _filterCategory == 'Utilities',
                        onTap: () => setState(() => _filterCategory = _filterCategory == 'Utilities' ? null : 'Utilities'),
                      ),
                    ],
                  ),
                ),
              ],

              Expanded(
                child: _isLoading
                    ? Center(child: CircularProgressIndicator(color: AppColors.primaryDark, strokeWidth: 2.5))
                    : _filteredTransactions.isEmpty
                        ? _buildEmptyState(theme, isDark)
                        : RefreshIndicator(
                            onRefresh: _loadTransactions,
                            color: AppColors.primaryDark,
                            child: ListView.builder(
                              padding: EdgeInsets.only(
                                left: 16, right: 16,
                                top: _isSelectionMode ? 16 : 4,
                                bottom: 100,
                              ),
                              itemCount: _filteredTransactions.length,
                              itemBuilder: (context, index) {
                                final transaction = _filteredTransactions[index];
                                final isSelected = transaction.id != null && _selectedIds.contains(transaction.id);
                                final tile = _TransactionTile(
                                  transaction: transaction,
                                  isSelectionMode: _isSelectionMode,
                                  isSelected: isSelected,
                                  onLongPress: () {
                                    if (transaction.id == null) return;
                                    setState(() { _isSelectionMode = true; _toggleSelection(transaction.id!); });
                                  },
                                  onTap: () {
                                    if (_isSelectionMode && transaction.id != null) {
                                      _toggleSelection(transaction.id!);
                                    } else if (transaction.id != null) {
                                      _showRecategorizeDialog(transaction);
                                    }
                                  },
                                );
                                if (index < 8) {
                                  return tile.animate().fadeIn(delay: (30 * index).ms, duration: 300.ms).slideX(begin: 0.05, end: 0, curve: Curves.easeOutCubic);
                                }
                                return tile;
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: !_isSelectionMode
          ? FloatingActionButton.extended(
              heroTag: 'fab_add_txn',
              onPressed: () => _showAddTransactionDialog(context),
              backgroundColor: AppColors.primaryDark,
              foregroundColor: Colors.white,
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              icon: const Icon(Icons.add_rounded, size: 22),
              label: Text('Add', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600, fontSize: 14)),
            )
          : null,
    );
  }

  Widget _buildEmptyState(ThemeData theme, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            LotusPetalContainer(
              width: 88, height: 96,
              color: AppColors.primaryDark.withValues(alpha: 0.07),
              child: Icon(Icons.receipt_long_rounded, size: 34, color: AppColors.primaryDark.withValues(alpha: 0.45)),
            ),
            const SizedBox(height: 20),
            Text('No transactions yet', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(
              'Add or import transactions\nto start tracking',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: () => showDialog(context: context, builder: (context) => ImportTransactionsDialog(userId: _userId))
                      .then((result) { if (result == true) _loadTransactions(); }),
                  icon: const Icon(Icons.file_upload_outlined, size: 18),
                  label: const Text('Import'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    side: BorderSide(color: AppColors.primaryDark.withValues(alpha: 0.3)),
                    foregroundColor: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: () => _showAddTransactionDialog(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryDark,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showRecategorizeDialog(TransactionData transaction) {
    String selectedCategory = transaction.category;
    final isOther = transaction.category.toLowerCase() == 'other';
    bool applyToAll = false;
    String merchantKeyword = _extractMerchantKeyword(transaction.description);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1A0F0A) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    left: 20, right: 20, top: 12,
                    bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 36, height: 4,
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withValues(alpha: 0.2) : Colors.black.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(isOther ? 'Categorize' : 'Change Category',
                                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 4),
                                Text(transaction.description,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                                  ),
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                          Text('₹${transaction.amount.toStringAsFixed(0)}',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 20, fontWeight: FontWeight.w700,
                              color: transaction.type == 'income' ? AppColors.income : AppColors.expense,
                            )),
                        ],
                      ),
                      if (isOther) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.warning.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.warning.withValues(alpha: 0.2)),
                          ),
                          child: Row(children: [
                            const Icon(Icons.info_outline_rounded, color: AppColors.warning, size: 18),
                            const SizedBox(width: 10),
                            Expanded(child: Text('Uncategorized transaction',
                              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.warning))),
                          ]),
                        ),
                      ],
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 8, runSpacing: 8,
                        children: _categories.map((cat) {
                          final isSelected = selectedCategory == cat;
                          return GestureDetector(
                            onTap: () => setModalState(() => selectedCategory = cat),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppColors.primaryDark.withValues(alpha: 0.15)
                                    : isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isSelected ? AppColors.primaryDark.withValues(alpha: 0.5) : Colors.transparent,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                cat,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                  color: isSelected ? AppColors.primaryDark : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      if (merchantKeyword.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        GestureDetector(
                          onTap: () => setModalState(() => applyToAll = !applyToAll),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: applyToAll
                                  ? AppColors.primaryDark.withValues(alpha: 0.08)
                                  : isDark ? Colors.white.withValues(alpha: 0.03) : Colors.grey.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: applyToAll ? AppColors.primaryDark.withValues(alpha: 0.3) : Colors.transparent,
                              ),
                            ),
                            child: Row(children: [
                              Icon(
                                applyToAll ? Icons.auto_awesome_rounded : Icons.auto_awesome_outlined,
                                color: applyToAll ? AppColors.primaryDark : theme.colorScheme.onSurface.withValues(alpha: 0.4),
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Apply to all "$merchantKeyword"?',
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w500,
                                        color: applyToAll ? AppColors.primaryDark : null,
                                      )),
                                    const SizedBox(height: 2),
                                    Text('Future transactions auto-categorized',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                                      )),
                                  ],
                                ),
                              ),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 44, height: 24,
                                decoration: BoxDecoration(
                                  color: applyToAll ? AppColors.primaryDark : theme.colorScheme.onSurface.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: AnimatedAlign(
                                  duration: const Duration(milliseconds: 200),
                                  alignment: applyToAll ? Alignment.centerRight : Alignment.centerLeft,
                                  child: Container(
                                    width: 20, height: 20,
                                    margin: const EdgeInsets.symmetric(horizontal: 2),
                                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                                    child: Icon(
                                      applyToAll ? Icons.check : Icons.close,
                                      size: 12, color: applyToAll ? AppColors.primaryDark : Colors.grey,
                                    ),
                                  ),
                                ),
                              ),
                            ]),
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton(
                              onPressed: selectedCategory != transaction.category
                                  ? () async {
                                      Navigator.pop(context);
                                      final success = await dataService.updateTransactionCategory(transaction.id!, selectedCategory);
                                      if (applyToAll && merchantKeyword.isNotEmpty) {
                                        await dataService.addMerchantRule(keyword: merchantKeyword, category: selectedCategory, isAuto: true);
                                      }
                                      if (success && context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(applyToAll ? 'Changed to $selectedCategory (Rule created)' : 'Changed to $selectedCategory'),
                                            backgroundColor: AppColors.income,
                                            behavior: SnackBarBehavior.floating,
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                          ),
                                        );
                                        _loadTransactions();
                                      }
                                    }
                                  : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryDark,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                elevation: 0,
                                disabledBackgroundColor: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.withValues(alpha: 0.2),
                                disabledForegroundColor: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                              ),
                              child: Text(applyToAll ? 'Save & Create Rule' : 'Save',
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: MediaQuery.of(context).padding.bottom),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _extractMerchantKeyword(String description) {
    if (description.isEmpty) return '';
    String cleaned = description.toUpperCase().trim();
    final prefixes = ['UPI/', 'UPI-', 'POS ', 'NEFT/', 'IMPS/', 'ATM/'];
    for (var prefix in prefixes) {
      if (cleaned.startsWith(prefix)) cleaned = cleaned.substring(prefix.length);
    }
    cleaned = cleaned.replaceAll(RegExp(r'[\*\-/#]\s*[A-Z0-9]{5,}$'), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+\d+$'), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+PRIVATE\s+LIMITED.*$', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+PVT\s+LTD.*$', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+LTD.*$', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+INDIA$', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'[_\-/\*]+'), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    final words = cleaned.split(' ').where((w) => w.length > 2).toList();
    if (words.isEmpty) return cleaned.split(' ').first;
    if (words.length >= 2) return '${words[0]} ${words[1]}';
    return words.first;
  }

  void _showAddTransactionDialog(BuildContext context) {
    final descController = TextEditingController();
    final amountController = TextEditingController();
    String selectedType = 'expense';
    String selectedCategory = 'Groceries';
    String selectedPaymentMethod = 'UPI';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1A0F0A) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    left: 20, right: 20, top: 12,
                    bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 36, height: 4,
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withValues(alpha: 0.2) : Colors.black.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text('Add Transaction',
                        style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: _TypeButton(
                              label: 'Expense', icon: Icons.arrow_downward_rounded,
                              isSelected: selectedType == 'expense', color: AppColors.expense,
                              onTap: () => setModalState(() => selectedType = 'expense'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _TypeButton(
                              label: 'Income', icon: Icons.arrow_upward_rounded,
                              isSelected: selectedType == 'income', color: AppColors.income,
                              onTap: () => setModalState(() => selectedType = 'income'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _buildFormTextField(theme, controller: descController,
                        label: 'Description', icon: Icons.description_outlined, isDark: isDark),
                      const SizedBox(height: 14),
                      _buildFormTextField(theme, controller: amountController,
                        label: 'Amount', icon: Icons.currency_rupee_rounded, isDark: isDark,
                        keyboardType: TextInputType.number),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.1),
                                ),
                              ),
                              child: DropdownButton<String>(
                                value: selectedCategory,
                                isExpanded: true,
                                underline: const SizedBox(),
                                dropdownColor: isDark ? const Color(0xFF2A1A12) : Colors.white,
                                icon: Icon(Icons.keyboard_arrow_down_rounded,
                                  color: theme.colorScheme.onSurface.withValues(alpha: 0.4)),
                                items: _categories.map((c) => DropdownMenuItem(
                                  value: c, child: Text(c, style: theme.textTheme.bodyMedium),
                                // ignore: unnecessary_null_comparison
                                )).toList(),
                                onChanged: (value) => setModalState(() => selectedCategory = value!),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.1),
                                ),
                              ),
                              child: DropdownButton<String>(
                                value: selectedPaymentMethod,
                                isExpanded: true,
                                underline: const SizedBox(),
                                dropdownColor: isDark ? const Color(0xFF2A1A12) : Colors.white,
                                icon: Icon(Icons.keyboard_arrow_down_rounded,
                                  color: theme.colorScheme.onSurface.withValues(alpha: 0.4)),
                                items: ['UPI', 'Cash', 'Card', 'Bank Transfer'].map((m) => DropdownMenuItem(
                                  value: m, child: Text(m, style: theme.textTheme.bodyMedium),
                                )).toList(),
                                onChanged: (value) => setModalState(() => selectedPaymentMethod = value!),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () async {
                            final amount = double.tryParse(amountController.text) ?? 0;
                            if (amount > 0 && descController.text.isNotEmpty) {
                              final result = await dataService.createTransaction(
                                userId: _userId, amount: amount, description: descController.text,
                                category: selectedCategory, type: selectedType,
                                paymentMethod: selectedPaymentMethod,
                              );
                              if (context.mounted) {
                                Navigator.pop(context);
                                if (result != null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: const Text('Transaction added'),
                                      backgroundColor: AppColors.income,
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                  );
                                  _loadTransactions();
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: const Text('Failed to add transaction'),
                                      backgroundColor: AppColors.expense,
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                  );
                                }
                              }
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryDark,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            elevation: 0,
                          ),
                          child: const Text('Add Transaction', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFormTextField(ThemeData theme, {
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool isDark,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: theme.colorScheme.onSurface.withValues(alpha: 0.5)),
        prefixIcon: Icon(icon, size: 20, color: theme.colorScheme.onSurface.withValues(alpha: 0.4)),
        filled: true,
        fillColor: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.withValues(alpha: 0.05),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primaryDark, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      ),
    );
  }
}

class _SummaryHeader extends StatelessWidget {
  final double totalIncome;
  final double totalExpense;
  final int transactionCount;
  final bool isFiltered;

  const _SummaryHeader({
    required this.totalIncome,
    required this.totalExpense,
    required this.transactionCount,
    required this.isFiltered,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final net = totalIncome - totalExpense;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primaryDark.withValues(alpha: 0.06),
            AppColors.premiumDark.withValues(alpha: 0.03),
            (isDark ? const Color(0xFF1A0F0A) : const Color(0xFFF8F4F0)).withValues(alpha: 0.8),
          ],
          stops: const [0.0, 0.4, 1.0],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDark.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _SummaryPill(label: 'Income', amount: totalIncome, color: AppColors.income, icon: Icons.arrow_downward_rounded),
              const SizedBox(width: 10),
              _SummaryPill(label: 'Expense', amount: totalExpense, color: AppColors.expense, icon: Icons.arrow_upward_rounded),
              const SizedBox(width: 10),
              _SummaryPill(
                label: 'Net', amount: net,
                color: net >= 0 ? AppColors.income : AppColors.expense,
                icon: net >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.receipt_long_rounded, size: 13,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.35)),
              const SizedBox(width: 4),
              Text(
                '$transactionCount transaction${transactionCount != 1 ? 's' : ''}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                  fontSize: 12,
                ),
              ),
              if (isFiltered) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primaryDark.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('Filtered', style: TextStyle(
                    fontSize: 10,
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.w600,
                  )),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  final String label;
  final double amount;
  final Color color;
  final IconData icon;

  const _SummaryPill({
    required this.label,
    required this.amount,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.10 : 0.06),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 15),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '₹${_fmt(amount)}',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                fontSize: 10,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(double v) {
    if (v >= 100000) return '${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}K';
    return v.toStringAsFixed(0);
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Color? color;

  const _FilterChip({required this.label, required this.isSelected, required this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final chipColor = color ?? AppColors.primaryDark;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? chipColor.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? chipColor.withValues(alpha: 0.5) : (isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.1)),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: isSelected ? chipColor : theme.colorScheme.onSurface.withValues(alpha: 0.6),
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final TransactionData transaction;
  final bool isSelectionMode;
  final bool isSelected;
  final VoidCallback onLongPress;
  final VoidCallback onTap;

  const _TransactionTile({
    required this.transaction,
    required this.isSelectionMode,
    required this.isSelected,
    required this.onLongPress,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isIncome = transaction.type == 'income';
    final color = isIncome ? AppColors.income : AppColors.expense;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: isSelected
            ? AppColors.primaryDark.withValues(alpha: 0.08)
            : isDark ? Colors.white.withValues(alpha: 0.025) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected
              ? AppColors.primaryDark.withValues(alpha: 0.4)
              : isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                if (isSelectionMode)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 22, height: 22,
                      decoration: BoxDecoration(
                        color: isSelected ? AppColors.primaryDark : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isSelected ? AppColors.primaryDark : theme.colorScheme.onSurface.withValues(alpha: 0.3),
                          width: 1.5,
                        ),
                      ),
                      child: isSelected
                          ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                          : null,
                    ),
                  )
                else
                  LotusPetalContainer(
                    width: 40, height: 44,
                    color: color.withValues(alpha: 0.07),
                    child: Icon(_getCategoryIcon(transaction.category), color: color, size: 18),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        transaction.merchant ?? transaction.description,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              transaction.category,
                              style: TextStyle(
                                fontSize: 10,
                                color: color,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _formatDate(transaction.date),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${isIncome ? '+' : '-'}₹${transaction.amount.toStringAsFixed(0)}',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _getCategoryIcon(String category) {
    final cat = category.toLowerCase();
    if (cat.contains('food') || cat.contains('dining')) return Icons.restaurant_rounded;
    if (cat.contains('grocery') || cat.contains('groceries')) return Icons.local_grocery_store_rounded;
    if (cat.contains('transport') || cat.contains('travel') || cat.contains('commute')) return Icons.directions_car_rounded;
    if (cat.contains('shopping')) return Icons.shopping_bag_rounded;
    if (cat.contains('bill') || cat.contains('utilities')) return Icons.receipt_long_rounded;
    if (cat.contains('entertainment') || cat.contains('movie')) return Icons.movie_rounded;
    if (cat.contains('health') || cat.contains('medical') || cat.contains('pharmacy')) return Icons.medical_services_rounded;
    if (cat.contains('education') || cat.contains('school')) return Icons.school_rounded;
    if (cat.contains('salary') || cat.contains('income')) return Icons.attach_money_rounded;
    if (cat.contains('invest') || cat.contains('stock') || cat.contains('trading')) return Icons.trending_up_rounded;
    if (cat.contains('rent') || cat.contains('house') || cat.contains('housing')) return Icons.home_rounded;
    if (cat.contains('insurance')) return Icons.security_rounded;
    if (cat.contains('loan') || cat.contains('emi')) return Icons.account_balance_rounded;
    if (cat.contains('care') || cat.contains('salon')) return Icons.spa_rounded;
    if (cat.contains('transfer')) return Icons.swap_horiz_rounded;
    return Icons.category_rounded;
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return '${diff}d ago';
    return '${date.day}/${date.month}/${date.year.toString().substring(2)}';
  }
}

class _TypeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;

  const _TypeButton({
    required this.label, required this.icon, required this.isSelected,
    required this.color, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.10) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? color.withValues(alpha: 0.5) : (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.1)),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isSelected ? color : theme.colorScheme.onSurface.withValues(alpha: 0.4), size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? color : theme.colorScheme.onSurface.withValues(alpha: 0.6),
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 16,
        color: isSelected
            ? (isDark ? AppColors.aiAccent : AppColors.brandBlue)
            : theme.colorScheme.onSurface.withValues(alpha: 0.6),
      ),
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onTap(),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        color: isSelected
            ? (isDark ? AppColors.aiAccent : AppColors.brandBlue)
            : theme.colorScheme.onSurface.withValues(alpha: 0.7),
      ),
      selectedColor: (isDark ? AppColors.aiAccent : AppColors.brandBlue).withValues(alpha: 0.15),
      backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
      side: BorderSide(
        color: isSelected
            ? (isDark ? AppColors.aiAccent : AppColors.brandBlue)
            : Colors.transparent,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }
}
