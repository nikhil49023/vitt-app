import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/sovereign_theme.dart';
import '../../core/widgets/import_dialog.dart';
import '../../core/widgets/material_widgets.dart';
import '../../core/widgets/interactive_haptic_widgets.dart';
import '../../core/services/database_helper.dart';
import '../../core/services/transaction_categorizer.dart';
import '../../core/services/notification_transaction_service.dart';
import '../budgets/budgets_screen.dart';
import '../goals/goals_screen.dart';
import '../../main.dart' show authService;

class ST {
  static const Color parchment = Color(0xFFF6F3EC);
  static const Color cardWhite = Color(0xFFFFFFFF);
  static const Color deepForest = Color(0xFF1A3A2A);
  static const Color forestMist = Color(0xFFE4EDE7);
  static const Color terracotta = Color(0xFF9C5035);
  static const Color terracottaWash = Color(0xFFF5E6E0);
  static const Color ochreAmber = Color(0xFFBE8C3C);
  static const Color sageGreen = Color(0xFF5A7C5E);
  static const Color charcoal = Color(0xFF1C2420);
  static const Color driftwood = Color(0xFF5C6460);
  static const Color ashGrey = Color(0xFF8E948F);
  static const Color borderWarm = Color(0xFFE2DDD3);
  static const Color borderFaint = Color(0xFFEDE9E0);
}

class SovereignTransactions extends StatefulWidget {
  final bool autoOpenAdd;
  const SovereignTransactions({super.key, this.autoOpenAdd = false});

  @override
  State<SovereignTransactions> createState() => _SovereignTransactionsState();
}

class _SovereignTransactionsState extends State<SovereignTransactions>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'All';

  final List<String> _categories = [
    'All',
    'Food',
    'Groceries',
    'Utilities',
    'Shopping',
    'Transport',
    'Health',
    'Rent',
    'Investment',
    'Insurance',
    'Entertainment',
    'Loans',
    'Salary'
  ];

  List<Map<String, dynamic>> _allTransactions = [];
  bool _isLoading = true;
  bool _hasError = false;
  String _errorMessage = '';
  StreamSubscription? _notifTxnSub;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        HapticHelper.selection();
      }
    });
    _loadData();
    _notifTxnSub = NotificationTransactionService.onTransactionDetected.stream.listen((_) {
      if (mounted) _loadData();
    });
    if (widget.autoOpenAdd) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showAddTransactionDialog();
      });
    }
  }

  @override
  void dispose() {
    _notifTxnSub?.cancel();
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
      _errorMessage = '';
    });
    try {
      final db = DatabaseHelper();
      final txRows = await db.getTransactions(limit: 500);

      if (mounted) {
        setState(() {
          _allTransactions = txRows.map((r) => {
            'id': r['id'],
            'title': r['description'] ?? 'Transaction',
            'category': r['category'] ?? 'Other',
            'amount': r['amount'] ?? 0.0,
            'date': r['date'] != null ? r['date'].toString().substring(0, 10) : 'Today',
            'type': r['type'] ?? 'expense',
          }).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[SovereignTransactions] Error loading database data: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
          _errorMessage = e.toString();
        });
      }
    }
  }

  void _showImportDialog() {
    showDialog(
      context: context,
      builder: (_) => ImportTransactionsDialog(userId: authService.currentUserId),
    ).then((_) {
      _loadData();
    });
  }

  Future<void> _showEditCategoryModal(Map<String, dynamic> txn) async {
    final id = txn['id'];
    final rawTitle = txn['title'] as String;
    final merchant = TransactionCategorizer.normalizeMerchant(rawTitle);
    String selectedCat = txn['category'] as String? ?? 'Other';
    bool applyToAll = true;

    // Find how many past transactions match this merchant
    final db = DatabaseHelper();
    final all = await db.getTransactions(limit: 500);
    final matchingCount = all.where((t) {
      final tMerchant = TransactionCategorizer.normalizeMerchant(t['description']?.toString() ?? '');
      return tMerchant.toLowerCase() == merchant.toLowerCase() ||
          t['description'].toString().toLowerCase().contains(merchant.toLowerCase());
    }).length;

    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final accentCol = isDark ? SovereignTheme.lotusPink : SovereignTheme.deepForest;

    showModalBottomSheet(
      context: context,
      backgroundColor: cardBg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Categorize Transaction',
                          style: SovereignTheme.displaySerif(fontSize: 18, context: ctx),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          rawTitle,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: SovereignTheme.getTextSecondary(ctx),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Text(
                'Select Category',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: SovereignTheme.getTextSecondary(ctx),
                ),
              ),
              const SizedBox(height: 8),

              // Category Grid Chips
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: TransactionCategorizer.categories.map((cat) {
                  final isSelected = selectedCat.toLowerCase() == cat.toLowerCase();
                  return ChoiceChip(
                    label: Text(cat),
                    avatar: Icon(
                      TransactionCategorizer.getIcon(cat),
                      size: 16,
                      color: isSelected ? Colors.white : accentCol,
                    ),
                    selected: isSelected,
                    selectedColor: accentCol,
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.white : SovereignTheme.getTextPrimary(ctx),
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                    onSelected: (sel) {
                      if (sel) setModalState(() => selectedCat = cat);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),

              // Apply to All past & future transactions toggle
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? SovereignTheme.darkSurfaceRaised : const Color(0xFFF6F4EE),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? SovereignTheme.lotusPinkBorder : SovereignTheme.borderWarm,
                    width: 0.8,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Apply to all matching transactions',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: headingCol,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            matchingCount > 1
                                ? 'Update $matchingCount existing "$merchant" records & auto-classify future transactions'
                                : 'Save rule to auto-classify future "$merchant" transactions as $selectedCat',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              color: SovereignTheme.getTextSecondary(ctx),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: applyToAll,
                      activeTrackColor: accentCol,
                      onChanged: (v) => setModalState(() => applyToAll = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                    tooltip: 'Delete Transaction',
                    onPressed: () async {
                      if (id != null) {
                        HapticHelper.heavy();
                        final rawDb = await DatabaseHelper().database;
                        await rawDb.delete('transactions', where: 'id = ?', whereArgs: [id]);
                        if (ctx.mounted) Navigator.pop(ctx);
                        _loadData();
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accentCol,
                        foregroundColor: isDark ? SovereignTheme.darkObsidian : Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () async {
                        HapticHelper.success();
                        final rawDb = await DatabaseHelper().database;
                        if (applyToAll) {
                          // Batch update all matching transactions
                          await rawDb.rawUpdate(
                            'UPDATE transactions SET category = ? WHERE description LIKE ? OR description LIKE ?',
                            [selectedCat, '%$merchant%', '%${rawTitle.split(' ').first}%'],
                          );
                          await TransactionCategorizer.rememberMerchantCategory(merchant, selectedCat);
                        } else {
                          // Update single transaction
                          await rawDb.update(
                            'transactions',
                            {'category': selectedCat},
                            where: 'id = ?',
                            whereArgs: [id],
                          );
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        _loadData();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                applyToAll
                                    ? 'Updated all "$merchant" entries to $selectedCat & saved auto-categorize rule!'
                                    : 'Updated transaction category to $selectedCat',
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
                      child: Text(
                        applyToAll ? 'Save & Apply to All ($matchingCount)' : 'Save Category',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddTransactionDialog() {
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    String category = 'Food';
    String type = 'expense';

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: ST.parchment,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: ST.borderWarm, width: 0.8),
              ),
              title: Text(
                'Add Entry',
                style: GoogleFonts.lora(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: ST.deepForest,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      decoration: InputDecoration(
                        labelText: 'Title / Payee',
                        labelStyle: GoogleFonts.plusJakartaSans(color: ST.ashGrey),
                        focusedBorder: const UnderlineInputBorder(
                          borderSide: BorderSide(color: ST.deepForest),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Amount (₹)',
                        labelStyle: GoogleFonts.plusJakartaSans(color: ST.ashGrey),
                        focusedBorder: const UnderlineInputBorder(
                          borderSide: BorderSide(color: ST.deepForest),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: category,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Category'),
                            items: _categories
                                .where((c) => c != 'All')
                                .map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setDialogState(() => category = val);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: type,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Type'),
                            items: const [
                              DropdownMenuItem(value: 'expense', child: Text('Expense')),
                              DropdownMenuItem(value: 'income', child: Text('Income')),
                            ],
                            onChanged: (val) {
                              if (val != null) setDialogState(() => type = val);
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'Cancel',
                    style: GoogleFonts.plusJakartaSans(
                      color: ST.driftwood,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ST.deepForest,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () async {
                    final title = titleCtrl.text.trim();
                    final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                    if (title.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please enter a title or payee name')),
                      );
                      return;
                    }
                    if (amt <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please enter a valid amount greater than 0')),
                      );
                      return;
                    }
                    try {
                      await DatabaseHelper().insertTransaction({
                        'user_id': authService.currentUserId,
                        'amount': amt,
                        'description': title,
                        'category': category,
                        'type': type,
                        'date': DateTime.now().toIso8601String(),
                      });
                      await _loadData();
                    } catch (e) {
                      debugPrint('[SovereignTransactions] Error saving transaction: $e');
                    }
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(
                    'Save',
                    style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = SovereignTheme.getPageBg(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final accentCol = isDark ? SovereignTheme.darkEmerald : SovereignTheme.deepForest;
    final btnBg = isDark ? SovereignTheme.darkForestMist : SovereignTheme.forestMist;

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Transactions',
          style: GoogleFonts.lora(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: headingCol,
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: _showImportDialog,
            icon: Icon(Icons.file_upload_outlined, color: accentCol, size: 20),
            label: Text(
              'Import Doc',
              style: GoogleFonts.plusJakartaSans(
                color: accentCol,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            style: TextButton.styleFrom(
              backgroundColor: btnBg,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: accentCol, width: 0.8),
              ),
            ),
          ),
          const SizedBox(width: 16),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: accentCol,
          unselectedLabelColor: SovereignTheme.ashGrey,
          indicatorColor: accentCol,
          labelStyle: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
          unselectedLabelStyle: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.normal,
          ),
          tabs: const [
            Tab(text: 'Ledger'),
            Tab(text: 'Budgets'),
            Tab(text: 'Savings'),
          ],
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: accentCol))
          : _hasError
              ? _buildErrorState(context, accentCol)
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildLedgerTab(),
                    const BudgetsScreenBody(),
                    const GoalsScreenBody(),
                  ],
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddTransactionDialog,
        backgroundColor: ST.deepForest,
        icon: const Icon(Icons.add, color: ST.cardWhite),
        label: Text(
          'Add Entry',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: ST.cardWhite,
          ),
        ),
      ),
    );
  }

  Widget _buildLedgerTab() {
    final filteredTransactions = _allTransactions.where((txn) {
      final matchesSearch = txn['title']
          .toString()
          .toLowerCase()
          .contains(_searchQuery.toLowerCase());
      final matchesCategory =
          _selectedCategory == 'All' || txn['category'] == _selectedCategory;
      return matchesSearch && matchesCategory;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: SovereignMaterialSearchBar(
            controller: _searchController,
            hintText: 'Search transactions by title or category...',
            onChanged: (val) => setState(() => _searchQuery = val),
            onFilterTap: _showImportDialog,
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _categories.length,
            itemBuilder: (context, index) {
              final category = _categories[index];
              final isSelected = _selectedCategory == category;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SovereignMaterialChip(
                  label: category,
                  isSelected: isSelected,
                  onTap: () {
                    setState(() {
                      _selectedCategory = category;
                    });
                  },
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: filteredTransactions.isEmpty
              ? _buildCleanEmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No Transactions Recorded',
                  subtitle: 'Import a bank statement PDF, upload a bill receipt, or add your first entry manually.',
                  actionLabel: 'Import Bank Statement / Doc',
                  onAction: _showImportDialog,
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(left: 20, right: 20, bottom: 100),
                  itemCount: filteredTransactions.length,
                  itemBuilder: (context, index) {
                    final txn = filteredTransactions[index];
                    final isExpense = txn['type'] == 'expense';
                    final double amount = (txn['amount'] as num).toDouble();
                    final isDark = Theme.of(context).brightness == Brightness.dark;
                    final cardBg = SovereignTheme.getCardBg(context);
                    final borderCol = SovereignTheme.getBorder(context);
                    final textPrimary = SovereignTheme.getTextPrimary(context);
                    final textSecondary = SovereignTheme.getTextSecondary(context);

                    return SlideFadeItem(
                      index: index,
                      child: InteractiveBounce(
                        scaleFactor: 0.97,
                        onTap: () {
                          HapticHelper.light();
                          _showEditCategoryModal(txn);
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: borderCol, width: 0.8),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isExpense
                                      ? (isDark ? SovereignTheme.darkTerracottaWash : ST.terracottaWash)
                                      : (isDark ? SovereignTheme.darkForestMist : ST.forestMist),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  isExpense
                                      ? Icons.arrow_downward
                                      : Icons.arrow_upward,
                                  color: isExpense ? ST.terracotta : ST.sageGreen,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      txn['title'] as String,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontWeight: FontWeight.bold,
                                        color: textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${txn['category']} · ${txn['date']}',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        color: textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${isExpense ? '-' : '+'}₹${amount.toStringAsFixed(0)}',
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: isExpense ? ST.terracotta : ST.sageGreen,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCleanEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: SovereignTheme.getCardBg(context),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: SovereignTheme.getHeadingColor(context)),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: GoogleFonts.lora(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: SovereignTheme.getHeadingColor(context),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: SovereignTheme.getTextSecondary(context),
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.file_upload_outlined, size: 18),
              label: Text(actionLabel, style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: ST.deepForest,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, Color accentCol) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: ST.terracotta),
            const SizedBox(height: 16),
            Text(
              'Unable to Load Database Entries',
              style: GoogleFonts.lora(fontSize: 18, fontWeight: FontWeight.bold, color: SovereignTheme.getHeadingColor(context)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage.isNotEmpty ? _errorMessage : 'An unexpected database error occurred.',
              style: GoogleFonts.plusJakartaSans(fontSize: 12, color: SovereignTheme.getTextSecondary(context)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Retry Loading Data'),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentCol,
                foregroundColor: isDark ? SovereignTheme.darkObsidian : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
