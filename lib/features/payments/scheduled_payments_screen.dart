import '../../core/services/scheduled_payment_dates.dart';
import '../../core/widgets/vitt_design.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:vitt_app/core/widgets/vitt_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../main.dart' show authService;
import '../../core/theme/app_theme.dart';
import '../../core/services/data_service.dart';
import '../../core/theme/vitt_theme.dart';

/// Scheduled Payments Screen - Manage recurring payments and bills
class ScheduledPaymentsScreen extends StatelessWidget {
  const ScheduledPaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scheduled Payments')),
      body: const ScheduledPaymentsScreenBody(),
    );
  }
}

/// Body content for embedding in tabs
class ScheduledPaymentsScreenBody extends StatefulWidget {
  const ScheduledPaymentsScreenBody({super.key});

  @override
  State<ScheduledPaymentsScreenBody> createState() =>
      _ScheduledPaymentsScreenBodyState();
}

class _ScheduledPaymentsScreenBodyState
    extends State<ScheduledPaymentsScreenBody>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  List<ScheduledPaymentData> _allPayments = [];
  List<ScheduledPaymentData> _upcomingPayments = [];
  List<ScheduledPaymentData> _overduePayments = [];
  List<Map<String, dynamic>> _debtItems = [];

  final DataService dataService = DataService();
  String get _userId => authService.currentUserId;

  Future<void> _loadDebtItems() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString('debt_lend_items') ?? '[]';
    try {
      final List<dynamic> decoded = jsonDecode(jsonStr);
      setState(() {
        _debtItems = decoded
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    } catch (e) {
      debugPrint('[Debt] Error loading debt items: $e');
    }
  }

  Future<void> _saveDebtItems() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('debt_lend_items', jsonEncode(_debtItems));
  }

  final Map<String, IconData> _categoryIcons = {
    'Bills': Icons.receipt_long,
    'Subscriptions': Icons.subscriptions,
    'Insurance': Icons.health_and_safety,
    'Rent': Icons.home,
    'Loan': Icons.account_balance,
    'Utilities': Icons.electrical_services,
    'Internet': Icons.wifi,
    'Phone': Icons.phone_android,
    'Other': Icons.payments,
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadPayments();
    _loadDebtItems();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadPayments() async {
    try {
      final payments = await dataService.getScheduledPayments(_userId);
      final now = DateTime.now();
      if (!mounted) return;
      setState(() {
        _allPayments = payments;
        _upcomingPayments = payments
            .where(
              (p) =>
                  p.isActive &&
                  ScheduledPaymentDates.isUpcoming(p.nextDueDate, now),
            )
            .toList();
        _overduePayments = payments
            .where(
              (p) =>
                  p.isActive &&
                  ScheduledPaymentDates.isOverdue(p.nextDueDate, now),
            )
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading payments: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  DateTime _parseDate(String dateStr) {
    try {
      return DateTime.parse(dateStr);
    } catch (e) {
      debugPrint('[ScheduledPayments] Failed to parse date "$dateStr": $e');
      return DateTime.now();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: VittPageIntro(
              eyebrow: 'A little ahead of time',
              title: 'Stay a step ahead.',
            ),
          ),
          // Tab bar in body for embedded use
          TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.schedule, size: 18),
                    const SizedBox(width: 6),
                    const Text('Upcoming'),
                    if (_upcomingPayments.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${_upcomingPayments.length}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.warning_amber, size: 18),
                    const SizedBox(width: 6),
                    const Text('Overdue'),
                    if (_overduePayments.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.expenseRed,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${_overduePayments.length}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Tab(text: 'All'),
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.handshake_outlined, size: 18),
                    const SizedBox(width: 6),
                    const Text('Debt & Lend'),
                    if (_debtItems.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryDark,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${_debtItems.length}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _PaymentsList(
                        payments: _upcomingPayments,
                        emptyMessage: 'No upcoming payments',
                        emptyIcon: Icons.event_available,
                        categoryIcons: _categoryIcons,
                        onMarkPaid: _markAsPaid,
                        onEdit: _showEditPaymentDialog,
                        onDelete: _deletePayment,
                        onRefresh: _loadPayments,
                      ),
                      _PaymentsList(
                        payments: _overduePayments,
                        emptyMessage: 'No overdue payments',
                        emptyIcon: Icons.check_circle_outline,
                        categoryIcons: _categoryIcons,
                        onMarkPaid: _markAsPaid,
                        onEdit: _showEditPaymentDialog,
                        onDelete: _deletePayment,
                        onRefresh: _loadPayments,
                        isOverdue: true,
                      ),
                      _PaymentsList(
                        payments: _allPayments,
                        emptyMessage: 'No scheduled payments',
                        emptyIcon: Icons.payments_outlined,
                        categoryIcons: _categoryIcons,
                        onMarkPaid: _markAsPaid,
                        onEdit: _showEditPaymentDialog,
                        onDelete: _deletePayment,
                        onRefresh: _loadPayments,
                      ),
                      _buildDebtLendTab(
                        Theme.of(context).brightness == Brightness.dark,
                      ),
                    ],
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _showAddPaymentDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Payment'),
      ).vittAnimate(context).scale(delay: 300.ms),
    );
  }

  Widget _buildDebtLendTab(bool isDark) {
    double totalOwedToMe = 0;
    double totalIOwe = 0;

    for (final item in _debtItems) {
      if (item['isSettled'] == true) continue;
      final amt = (item['amount'] as num?)?.toDouble() ?? 0;
      if (item['type'] == 'lend') {
        totalOwedToMe += amt;
      } else {
        totalIOwe += amt;
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Summary Banner
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [const Color(0xFFFFF9F5), const Color(0xFFFFF0E6)]
                    : [AppColors.brandNavy, AppColors.brandBlue],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Owed to Me (Lent)',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: isDark
                              ? AppColors.textDarkMuted
                              : Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '₹${totalOwedToMe.toStringAsFixed(0)}',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.income,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  height: 40,
                  color: Colors.grey.withValues(alpha: 0.3),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'I Owe (Borrowed)',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            color: isDark
                                ? AppColors.textDarkMuted
                                : Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '₹${totalIOwe.toStringAsFixed(0)}',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppColors.expense,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Action Bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Debt & Udhar Ledger',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _showAddDebtLendDialog(context),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add Item'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brandBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (_debtItems.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    Icon(
                      Icons.handshake_outlined,
                      size: 48,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No debt or lend entries tracked yet.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _debtItems.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (ctx, index) {
                final item = _debtItems[index];
                final isLend = item['type'] == 'lend';
                final isSettled = item['isSettled'] == true;
                final amt = (item['amount'] as num?)?.toDouble() ?? 0;
                final person = item['name'] ?? 'Person';

                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceDark : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSettled
                          ? Colors.grey.shade300
                          : (isDark
                                ? AppColors.borderDark
                                : AppColors.borderSubtle),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (isLend ? AppColors.income : AppColors.expense)
                              .withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isLend
                              ? Icons.arrow_outward_rounded
                              : Icons.arrow_downward_rounded,
                          color: isLend ? AppColors.income : AppColors.expense,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              person,
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                decoration: isSettled
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            Text(
                              '${isLend ? "Lent to" : "Borrowed from"} • ${item['dueDate'] ?? "No due date"}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '₹${amt.toStringAsFixed(0)}',
                            style: GoogleFonts.jetBrainsMono(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: isLend
                                  ? AppColors.income
                                  : AppColors.expense,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (!isSettled)
                            GestureDetector(
                              onTap: () async {
                                setState(() {
                                  _debtItems[index]['isSettled'] = true;
                                });
                                await _saveDebtItems();

                                // Auto-record settlement transaction into DB!
                                await dataService.createTransaction(
                                  userId: _userId,
                                  amount: amt,
                                  category: 'EMI & Loans',
                                  type: isLend ? 'income' : 'expense',
                                  description: 'Settled Udhar with $person',
                                  date: DateTime.now().toIso8601String(),
                                );

                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Settled ₹$amt with $person & logged transaction!',
                                      ),
                                      backgroundColor: AppColors.income,
                                    ),
                                  );
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.brandBlue,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Settle',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            )
                          else
                            Text(
                              'Settled',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                color: Colors.grey,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  void _showAddDebtLendDialog(BuildContext context) {
    final nameController = TextEditingController();
    final amountController = TextEditingController();
    String type = 'borrow';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add Debt or Udhar Item',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Person / Entity Name',
                      hintText: 'e.g. Ramesh, Rahul, Landlord',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Amount (₹)',
                      prefixIcon: Icon(Icons.currency_rupee),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('I Borrowed (I Owe)'),
                          ),
                          selected: type == 'borrow',
                          onSelected: (_) =>
                              setSheetState(() => type = 'borrow'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(
                            child: Text('I Lent (Owed to Me)'),
                          ),
                          selected: type == 'lend',
                          onSelected: (_) => setSheetState(() => type = 'lend'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () async {
                        final name = nameController.text.trim();
                        final amount =
                            double.tryParse(amountController.text) ?? 0;
                        if (name.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Please enter a name or entity'),
                            ),
                          );
                          return;
                        }
                        if (amount <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Please enter a valid amount greater than 0',
                              ),
                            ),
                          );
                          return;
                        }
                        Navigator.pop(ctx);

                        setState(() {
                          _debtItems.add({
                            'name': name,
                            'amount': amount,
                            'type': type,
                            'dueDate': DateTime.now()
                                .add(const Duration(days: 14))
                                .toIso8601String()
                                .split('T')
                                .first,
                            'isSettled': false,
                          });
                        });
                        await _saveDebtItems();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.brandBlue,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Save Entry'),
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

  void _showAddPaymentDialog(BuildContext context) {
    final nameController = TextEditingController();
    final amountController = TextEditingController();
    String selectedCategory = 'Bills';
    String selectedFrequency = 'monthly';
    DateTime nextDue = DateTime.now().add(const Duration(days: 7));
    bool autoTrack = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 24,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: VittTheme.gray300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Schedule Payment',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Payment Name',
                        hintText: 'e.g., Netflix, Electricity Bill',
                        prefixIcon: Icon(Icons.label),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountController,
                      decoration: const InputDecoration(
                        labelText: 'Amount',
                        prefixIcon: Icon(Icons.currency_rupee),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        prefixIcon: Icon(Icons.category),
                      ),
                      items: _categoryIcons.keys.map((cat) {
                        return DropdownMenuItem(
                          value: cat,
                          child: Row(
                            children: [
                              Icon(_categoryIcons[cat], size: 20),
                              const SizedBox(width: 10),
                              Text(cat),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) =>
                          setModalState(() => selectedCategory = val!),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: selectedFrequency,
                      decoration: const InputDecoration(
                        labelText: 'Frequency',
                        prefixIcon: Icon(Icons.repeat),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'weekly',
                          child: Text('Weekly'),
                        ),
                        DropdownMenuItem(
                          value: 'biweekly',
                          child: Text('Bi-weekly'),
                        ),
                        DropdownMenuItem(
                          value: 'monthly',
                          child: Text('Monthly'),
                        ),
                        DropdownMenuItem(
                          value: 'quarterly',
                          child: Text('Quarterly'),
                        ),
                        DropdownMenuItem(
                          value: 'yearly',
                          child: Text('Yearly'),
                        ),
                      ],
                      onChanged: (val) =>
                          setModalState(() => selectedFrequency = val!),
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today),
                      title: Text('Next Due: ${_formatDate(nextDue)}'),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: nextDue,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
                        );
                        if (picked != null) {
                          setModalState(() => nextDue = picked);
                        }
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Auto-track transactions'),
                      subtitle: const Text('Automatically record when paid'),
                      value: autoTrack,
                      onChanged: (val) => setModalState(() => autoTrack = val),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: () async {
                          final name = nameController.text.trim();
                          final amount =
                              double.tryParse(amountController.text) ?? 0;
                          if (name.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please enter a payment name'),
                              ),
                            );
                            return;
                          }
                          if (amount <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Please enter a valid amount greater than 0',
                                ),
                              ),
                            );
                            return;
                          }
                          final result = await dataService
                              .createScheduledPayment(
                                userId: _userId,
                                name: name,
                                amount: amount,
                                category: selectedCategory,
                                dueDate: nextDue.toIso8601String().split(
                                  'T',
                                )[0],
                                frequency: selectedFrequency,
                                isAutopay: autoTrack,
                              );
                          if (context.mounted) Navigator.pop(context);
                          if (result != null) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Payment "$name" scheduled successfully!',
                                    ),
                                    backgroundColor: AppTheme.incomeGreen,
                                  ),
                                );
                              }
                            });
                          } else {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Failed to schedule payment'),
                                    backgroundColor: AppTheme.expenseRed,
                                  ),
                                );
                              }
                            });
                          }
                          _loadPayments();
                        },
                        child: const Text('Schedule Payment'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showEditPaymentDialog(
    BuildContext context,
    ScheduledPaymentData payment,
  ) {
    final nameController = TextEditingController(text: payment.name);
    final amountController = TextEditingController(
      text: payment.amount.toString(),
    );
    String selectedCategory = payment.category.isNotEmpty
        ? payment.category
        : 'Bills';
    String selectedFrequency = payment.frequency;
    DateTime nextDue = _parseDate(payment.nextDueDate);
    bool autoTrack = payment.isAutopay;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 24,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: VittTheme.gray300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Edit Payment',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Payment Name',
                        prefixIcon: Icon(Icons.label),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountController,
                      decoration: const InputDecoration(
                        labelText: 'Amount',
                        prefixIcon: Icon(Icons.currency_rupee),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        prefixIcon: Icon(Icons.category),
                      ),
                      items: _categoryIcons.keys.map((cat) {
                        return DropdownMenuItem(
                          value: cat,
                          child: Row(
                            children: [
                              Icon(_categoryIcons[cat], size: 20),
                              const SizedBox(width: 10),
                              Text(cat),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) =>
                          setModalState(() => selectedCategory = val!),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: selectedFrequency,
                      decoration: const InputDecoration(
                        labelText: 'Frequency',
                        prefixIcon: Icon(Icons.repeat),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'weekly',
                          child: Text('Weekly'),
                        ),
                        DropdownMenuItem(
                          value: 'biweekly',
                          child: Text('Bi-weekly'),
                        ),
                        DropdownMenuItem(
                          value: 'monthly',
                          child: Text('Monthly'),
                        ),
                        DropdownMenuItem(
                          value: 'quarterly',
                          child: Text('Quarterly'),
                        ),
                        DropdownMenuItem(
                          value: 'yearly',
                          child: Text('Yearly'),
                        ),
                      ],
                      onChanged: (val) =>
                          setModalState(() => selectedFrequency = val!),
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today),
                      title: Text('Next Due: ${_formatDate(nextDue)}'),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: nextDue,
                          firstDate: DateTime(
                            nextDue.year < DateTime.now().year
                                ? nextDue.year
                                : DateTime.now().year,
                          ),
                          lastDate: DateTime(
                            (nextDue.year > DateTime.now().year
                                    ? nextDue.year
                                    : DateTime.now().year) +
                                2,
                          ),
                        );
                        if (picked != null) {
                          setModalState(() => nextDue = picked);
                        }
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Auto-track transactions'),
                      value: autoTrack,
                      onChanged: (val) => setModalState(() => autoTrack = val),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: () async {
                          final name = nameController.text.trim();
                          final amount =
                              double.tryParse(amountController.text) ?? 0;
                          if (name.isNotEmpty &&
                              amount > 0 &&
                              payment.id != null) {
                            final result = await dataService
                                .updateScheduledPayment(
                                  userId: _userId,
                                  paymentId: payment.id!,
                                  name: name,
                                  amount: amount,
                                  category: selectedCategory,
                                  frequency: selectedFrequency,
                                  dueDate:
                                      nextDue
                                              .toIso8601String()
                                              .split('T')
                                              .first ==
                                          payment.nextDueDate.split('T').first
                                      ? null
                                      : nextDue
                                            .toIso8601String()
                                            .split('T')
                                            .first,
                                  isAutopay: autoTrack,
                                );
                            if (context.mounted) Navigator.pop(context);
                            if (result != null) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) {
                                  ScaffoldMessenger.of(
                                    this.context,
                                  ).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Payment "$name" updated successfully!',
                                      ),
                                      backgroundColor: AppTheme.incomeGreen,
                                    ),
                                  );
                                }
                              });
                            } else {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) {
                                  ScaffoldMessenger.of(
                                    this.context,
                                  ).showSnackBar(
                                    const SnackBar(
                                      content: Text('Failed to update payment'),
                                      backgroundColor: AppTheme.expenseRed,
                                    ),
                                  );
                                }
                              });
                            }
                            _loadPayments();
                          }
                        },
                        child: const Text('Save Changes'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _markAsPaid(ScheduledPaymentData payment) async {
    if (payment.id != null) {
      final result = await dataService.markPaymentPaid(_userId, payment.id!);
      if (result != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${payment.name} marked as paid!'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppTheme.incomeGreen,
            ),
          );
        }
        _loadPayments();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to mark ${payment.name} as paid'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppTheme.expenseRed,
            ),
          );
        }
      }
    }
  }

  Future<void> _deletePayment(ScheduledPaymentData payment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Payment'),
        content: Text('Delete "${payment.name}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.expenseRed,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && payment.id != null) {
      final success = await dataService.deleteScheduledPayment(
        _userId,
        payment.id!,
      );
      if (success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('"${payment.name}" deleted'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        _loadPayments();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to delete "${payment.name}"'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppTheme.expenseRed,
            ),
          );
        }
      }
    }
  }
}

/// Payments list widget
class _PaymentsList extends StatelessWidget {
  final List<ScheduledPaymentData> payments;
  final String emptyMessage;
  final IconData emptyIcon;
  final Map<String, IconData> categoryIcons;
  final Function(ScheduledPaymentData) onMarkPaid;
  final Function(BuildContext, ScheduledPaymentData) onEdit;
  final Function(ScheduledPaymentData) onDelete;
  final VoidCallback onRefresh;
  final bool isOverdue;

  const _PaymentsList({
    required this.payments,
    required this.emptyMessage,
    required this.emptyIcon,
    required this.categoryIcons,
    required this.onMarkPaid,
    required this.onEdit,
    required this.onDelete,
    required this.onRefresh,
    this.isOverdue = false,
  });

  @override
  Widget build(BuildContext context) {
    if (payments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: VittColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(emptyIcon, size: 40, color: VittColors.primary),
              ),
              const SizedBox(height: 20),
              Text(
                emptyMessage,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: VittTheme.gray600,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Schedule payments to never miss a due date',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: VittTheme.gray400,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: payments.length,
        itemBuilder: (context, index) {
          final payment = payments[index];
          return _PaymentCard(
            payment: payment,
            icon: categoryIcons[payment.category] ?? Icons.payments,
            onMarkPaid: () => onMarkPaid(payment),
            onEdit: () => onEdit(context, payment),
            onDelete: () => onDelete(payment),
            isOverdue: isOverdue,
          ).vittAnimate(context, delay: (index * 50).ms).fadeIn().slideX();
        },
      ),
    );
  }
}

/// Individual payment card
class _PaymentCard extends StatelessWidget {
  final ScheduledPaymentData payment;
  final IconData icon;
  final VoidCallback onMarkPaid;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final bool isOverdue;

  const _PaymentCard({
    required this.payment,
    required this.icon,
    required this.onMarkPaid,
    required this.onEdit,
    required this.onDelete,
    this.isOverdue = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final daysUntil = ScheduledPaymentDates.daysUntil(
      payment.nextDueDate,
      DateTime.now(),
    );
    final isDueSoon =
        payment.isActive &&
        daysUntil != null &&
        daysUntil <= 3 &&
        daysUntil >= 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isOverdue
            ? const BorderSide(color: AppTheme.expenseRed, width: 1)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isOverdue
                          ? AppTheme.expenseRed.withValues(alpha: 0.1)
                          : isDueSoon
                          ? AppTheme.warning.withValues(alpha: 0.1)
                          : AppTheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      icon,
                      color: isOverdue
                          ? AppTheme.expenseRed
                          : isDueSoon
                          ? AppTheme.warning
                          : AppTheme.primary,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                payment.name,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (!payment.isActive)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: VittTheme.gray200,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Paused',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: VittTheme.gray600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '₹${payment.amount.toStringAsFixed(0)} • ${_capitalizeFirst(payment.frequency)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton(
                    icon: const Icon(Icons.more_vert),
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit, size: 20),
                            SizedBox(width: 8),
                            Text('Edit'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete,
                              size: 20,
                              color: AppTheme.expenseRed,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Delete',
                              style: TextStyle(color: AppTheme.expenseRed),
                            ),
                          ],
                        ),
                      ),
                    ],
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isOverdue
                              ? Icons.error
                              : isDueSoon
                              ? Icons.warning_amber
                              : Icons.event,
                          size: 15,
                          color: isOverdue
                              ? AppTheme.expenseRed
                              : isDueSoon
                              ? AppTheme.warning
                              : VittTheme.gray600,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            daysUntil == null
                                ? 'Check payment due date'
                                : isOverdue
                                ? 'Overdue by ${-daysUntil} days'
                                : daysUntil == 0
                                ? 'Due today'
                                : daysUntil == 1
                                ? 'Due tomorrow'
                                : 'Due in $daysUntil days',
                            style: TextStyle(
                              fontSize: 12,
                              color: isOverdue
                                  ? AppTheme.expenseRed
                                  : isDueSoon
                                  ? AppTheme.warning
                                  : VittTheme.gray600,
                              fontWeight: isOverdue || isDueSoon
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: onMarkPaid,
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text(
                      'Mark Paid',
                      style: TextStyle(fontSize: 12),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.incomeGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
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
}

String _formatDate(DateTime date) {
  return '${date.day}/${date.month}/${date.year}';
}

String _capitalizeFirst(String text) {
  if (text.isEmpty) return text;
  return text[0].toUpperCase() + text.substring(1);
}
