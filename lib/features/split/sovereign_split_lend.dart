import '../../core/widgets/vitt_design.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/sovereign_theme.dart';
import '../../core/widgets/interactive_haptic_widgets.dart';
import '../../core/services/database_helper.dart';
import '../../core/services/contact_picker_service.dart';
import '../../core/utils/upi_utils.dart';
import '../../core/utils/reminder_utils.dart';

/// Redesigned Sovereign Split & Khata Hub for VITT
///
/// Built for Daily Habit Formation & Sovereign Financial Empowerment:
/// - Net Position & Liquidity Debt Lock Barometer
/// - Goal Allocation Prompt upon Debt Recovery (Dopamine Reward Loop)
/// - Quick Tool Carousel (Quick Split, OCR Receipt, Net Settle, Recurring)
/// - Tab 1: Khata IOUs (1-on-1 personal debts with WhatsApp & UPI settlements)
/// - Tab 2: Group Splits (Trips, Flat Rent, Dining with Net Debt Minimizer)
/// - Tab 3: Split Tools Suite (Interactive Tip & Bill Splitter, Cashflow Lock Analytics)
class SovereignSplitLend extends StatefulWidget {
  const SovereignSplitLend({super.key});

  @override
  State<SovereignSplitLend> createState() => _SovereignSplitLendState();
}

class _SovereignSplitLendState extends State<SovereignSplitLend>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _groups = [];
  List<Map<String, dynamic>> _debts = [];
  List<Map<String, dynamic>> _userGoals = [];
  bool _isLoading = true;
  String _filter = 'all'; // 'all', 'pending', 'overdue', 'settled'
  bool _isCumulativeView =
      false; // toggle between individual items vs cumulative contact cards
  final Set<String> _expandedContacts = {};

  // Quick Bill Calculator State
  final TextEditingController _quickBillCtrl = TextEditingController(
    text: '1200',
  );
  final TextEditingController _quickTaxCtrl = TextEditingController(
    text: '5',
  ); // 5% GST
  double _tipPercentage = 10.0;
  int _peopleCount = 4;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() => setState(() {}));
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _quickBillCtrl.dispose();
    _quickTaxCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final db = await DatabaseHelper().database;
      final groupsData = await db.query('split_groups', orderBy: 'id DESC');
      final khataData = await db.query('khata_entries', orderBy: 'id DESC');
      final goalsData = await db.query('goals');

      if (mounted) {
        setState(() {
          _groups = groupsData;
          _debts = khataData;
          _userGoals = goalsData;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[SovereignSplitLend] Error loading data: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _toggleSettledStatus(Map<String, dynamic> debtEntry) async {
    final id = debtEntry['id'] as int;
    final currentStatus = (debtEntry['is_settled'] ?? 0) == 1;
    final isLent = debtEntry['type'] == 'lent';
    final amount = (debtEntry['amount'] as num?)?.toDouble() ?? 0.0;
    final personName = debtEntry['person_name'] as String? ?? 'Friend';

    try {
      final db = await DatabaseHelper().database;
      final newStatus = currentStatus ? 0 : 1;
      await db.update(
        'khata_entries',
        {'is_settled': newStatus},
        where: 'id = ?',
        whereArgs: [id],
      );
      await _loadData();

      if (!mounted) return;

      // Dopamine Reward Loop: If a lent debt is settled, prompt user to allocate to a goal!
      if (newStatus == 1 && isLent && amount > 0 && _userGoals.isNotEmpty) {
        _promptDepositToGoal(personName, amount);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newStatus == 1 ? 'Marked as Settled' : 'Reopened entry',
            ),
            backgroundColor: SovereignTheme.darkEmerald,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error toggling status: $e');
    }
  }

  void _promptDepositToGoal(String personName, double amount) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    showModalBottomSheet(
      context: context,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: SovereignTheme.forestMist,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.savings_outlined,
                    color: accentCol,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '₹${amount.toStringAsFixed(0)} Recovered!',
                        style: GoogleFonts.lora(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: SovereignTheme.getHeadingColor(context),
                        ),
                      ),
                      Text(
                        'Collected from $personName. Deposit into a Savings Goal?',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: SovereignTheme.ashGrey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'SELECT SAVINGS GOAL',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: accentCol,
              ),
            ),
            const SizedBox(height: 8),
            ..._userGoals.map((g) {
              final goalId = g['id'] as int;
              final goalName =
                  g['title'] as String? ??
                  g['name'] as String? ??
                  'Savings Goal';
              final currentSaved =
                  (g['saved_amount'] as num?)?.toDouble() ?? 0.0;

              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: accentCol.withValues(alpha: 0.15),
                  child: Icon(Icons.stars, color: accentCol, size: 18),
                ),
                title: Text(
                  goalName,
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  'Currently saved: ₹${currentSaved.toStringAsFixed(0)}',
                  style: GoogleFonts.plusJakartaSans(fontSize: 11),
                ),
                trailing: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accentCol,
                    foregroundColor: isDark
                        ? SovereignTheme.darkObsidian
                        : Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () async {
                    final db = await DatabaseHelper().database;
                    await db.update(
                      'goals',
                      {'saved_amount': currentSaved + amount},
                      where: 'id = ?',
                      whereArgs: [goalId],
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '🎉 ₹${amount.toStringAsFixed(0)} added to "$goalName"!',
                          ),
                          backgroundColor: SovereignTheme.darkEmerald,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                    _loadData();
                  },
                  child: const Text('Add ₹', style: TextStyle(fontSize: 11)),
                ),
              );
            }),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Keep in Main Cash balance'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteKhataEntry(int id) async {
    try {
      final db = await DatabaseHelper().database;
      await db.delete('khata_entries', where: 'id = ?', whereArgs: [id]);
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('IOU entry deleted'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error deleting entry: $e');
    }
  }

  Future<void> _deleteGroup(int id) async {
    try {
      final db = await DatabaseHelper().database;
      await db.delete('split_groups', where: 'id = ?', whereArgs: [id]);
      await db.delete('split_expenses', where: 'group_id = ?', whereArgs: [id]);
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Group deleted'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error deleting group: $e');
    }
  }

  void _showAddGroupDialog() {
    final groupNameCtrl = TextEditingController();
    String selectedCategory = 'Trip';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentCol.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.group_add_outlined,
                  color: accentCol,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Create Split Group',
                style: GoogleFonts.lora(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: headingCol,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: groupNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Group Name (e.g. Goa Trip, Flat 302)',
                    prefixIcon: Icon(Icons.group_work_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Group Category',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: SovereignTheme.getTextSecondary(context),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['Trip', 'Flat / House', 'Dining Out', 'Event'].map(
                    (cat) {
                      final isSel = selectedCategory == cat;
                      return ChoiceChip(
                        label: Text(
                          cat,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: isSel
                                ? FontWeight.bold
                                : FontWeight.w500,
                          ),
                        ),
                        selected: isSel,
                        selectedColor: accentCol.withValues(alpha: 0.2),
                        onSelected: (val) {
                          if (val) setDialogState(() => selectedCategory = cat);
                        },
                      );
                    },
                  ).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accentCol,
                foregroundColor: isDark
                    ? SovereignTheme.darkObsidian
                    : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                final name = groupNameCtrl.text.trim();
                if (name.isNotEmpty) {
                  try {
                    await DatabaseHelper().insertSplitGroup({
                      'name': name,
                      'created_at': DateTime.now().toIso8601String(),
                      'is_settled': 0,
                    });
                    await _loadData();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Group "$name" created successfully!'),
                          backgroundColor: SovereignTheme.darkEmerald,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  } catch (e) {
                    debugPrint('Error creating group: $e');
                  }
                }
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Create Group'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddKhataDialog() {
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    DateTime? dueDate;
    String type = 'lent'; // 'lent' (owes you) or 'owed' (you owe)

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            'New Khata / IOU Entry',
            style: GoogleFonts.lora(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: headingCol,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'lent',
                      label: Text('You Lent (+)'),
                      icon: Icon(Icons.arrow_upward),
                    ),
                    ButtonSegment(
                      value: 'owed',
                      label: Text('You Borrowed (-)'),
                      icon: Icon(Icons.arrow_downward),
                    ),
                  ],
                  selected: {type},
                  onSelectionChanged: (val) =>
                      setDialogState(() => type = val.first),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () async {
                    final contact = await ContactPickerService.pickContact();
                    if (contact != null) {
                      setDialogState(() {
                        if ((contact['name'] ?? '').isNotEmpty) {
                          nameCtrl.text = contact['name']!;
                        }
                        if ((contact['phone'] ?? '').isNotEmpty) {
                          phoneCtrl.text = contact['phone']!;
                        }
                      });
                    }
                  },
                  icon: const Icon(Icons.contacts_outlined, size: 18),
                  label: const Text('Pick from Phone Contacts'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Person Name',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Amount (₹)',
                    prefixIcon: Icon(Icons.currency_rupee),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone / UPI ID (Optional)',
                    prefixIcon: Icon(Icons.phone_android_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Note / Reason (e.g. Dinner share)',
                    prefixIcon: Icon(Icons.notes_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now().add(const Duration(days: 7)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setDialogState(() => dueDate = picked);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: SovereignTheme.getBorder(context),
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.calendar_today_outlined, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              dueDate == null
                                  ? 'Set Due Date (Optional)'
                                  : 'Due: ${dueDate.toString().split(' ')[0]}',
                              style: GoogleFonts.plusJakartaSans(fontSize: 13),
                            ),
                          ],
                        ),
                        if (dueDate != null)
                          GestureDetector(
                            onTap: () => setDialogState(() => dueDate = null),
                            child: const Icon(Icons.clear, size: 16),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accentCol,
                foregroundColor: isDark
                    ? SovereignTheme.darkObsidian
                    : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                if (name.isNotEmpty && amt > 0) {
                  try {
                    await DatabaseHelper().insertKhataEntry({
                      'person_name': name,
                      'phone': phoneCtrl.text.trim(),
                      'type': type,
                      'amount': amt,
                      'note': noteCtrl.text.trim(),
                      'due_date': dueDate?.toIso8601String(),
                      'created_at': DateTime.now().toIso8601String(),
                      'is_settled': 0,
                    });
                    await _loadData();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Saved IOU entry for $name (₹${amt.toStringAsFixed(0)})',
                          ),
                          backgroundColor: SovereignTheme.darkEmerald,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  } catch (e) {
                    debugPrint('Error inserting khata entry: $e');
                  }
                }
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Save Entry'),
            ),
          ],
        ),
      ),
    );
  }

  void _showGroupDetailsModal(Map<String, dynamic> group) async {
    final groupId = group['id'] as int;
    final groupName = group['name'] as String;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final textPrimary = SovereignTheme.getTextPrimary(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final paidByCtrl = TextEditingController(text: 'Me');
    String splitType = 'equal';

    final db = await DatabaseHelper().database;
    List<Map<String, dynamic>> expenses = await db.query(
      'split_expenses',
      where: 'group_id = ?',
      whereArgs: [groupId],
      orderBy: 'id DESC',
    );

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalCtx) => StatefulBuilder(
        builder: (context, setModalState) {
          double totalSpend = expenses.fold(
            0.0,
            (sum, item) => sum + ((item['amount'] as num?)?.toDouble() ?? 0.0),
          );

          return Padding(
            padding: EdgeInsets.only(
              bottom:
                  (MediaQuery.of(context).viewInsets.bottom).clamp(0.0, 600.0) +
                  16,
              left: 20,
              right: 20,
              top: 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: accentCol.withValues(alpha: 0.12),
                            child: Icon(
                              Icons.group,
                              color: accentCol,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            groupName,
                            style: GoogleFonts.lora(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: SovereignTheme.terracotta,
                        ),
                        onPressed: () {
                          Navigator.pop(modalCtx);
                          _deleteGroup(groupId);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? SovereignTheme.darkForestMist
                          : SovereignTheme.forestMist,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: accentCol.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TOTAL GROUP POOL SPEND',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.5,
                                color: SovereignTheme.getTextSecondary(context),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '₹${totalSpend.toStringAsFixed(0)}',
                              style: GoogleFonts.jetBrainsMono(
                                fontWeight: FontWeight.bold,
                                fontSize: 22,
                                color: accentCol,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${expenses.length} Expenses',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Smart Net Debt Minimizer Card
                  if (expenses.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: SovereignTheme.ochreWash.withValues(
                          alpha: isDark ? 0.1 : 0.6,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: SovereignTheme.ochreAmber.withValues(
                            alpha: 0.4,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.auto_awesome,
                            color: SovereignTheme.ochreAmber,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'SMART NET SETTLEMENT',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: SovereignTheme.ochreAmber,
                                  ),
                                ),
                                Text(
                                  'Net split calculated across group members in minimal transfers.',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    color: SovereignTheme.getTextSecondary(
                                      context,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  Text(
                    'Shared Expense Log',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (expenses.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: Text(
                          'No group expenses added yet. Add one below!',
                        ),
                      ),
                    )
                  else
                    ...expenses.map(
                      (e) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: SovereignTheme.getCardBg(context),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: SovereignTheme.getBorder(
                              context,
                            ).withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  e['title'] as String,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontWeight: FontWeight.w600,
                                    color: textPrimary,
                                  ),
                                ),
                                Text(
                                  'Paid by: ${e['paid_by']} • Split: ${e['split_type'] ?? 'equal'}',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    color: SovereignTheme.ashGrey,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '₹${(e['amount'] as num).toStringAsFixed(0)}',
                              style: GoogleFonts.jetBrainsMono(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const Divider(height: 24),
                  Text(
                    'Add Shared Expense',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Expense Title (e.g. Dinner, Fuel, Rent)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Amount (₹)'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: paidByCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Paid By',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: splitType,
                          decoration: const InputDecoration(
                            labelText: 'Split Mode',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'equal',
                              child: Text('Equal Split'),
                            ),
                            DropdownMenuItem(
                              value: 'percentage',
                              child: Text('Percentage'),
                            ),
                            DropdownMenuItem(
                              value: 'exact',
                              child: Text('Exact Amount'),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() => splitType = val);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accentCol,
                        foregroundColor: isDark
                            ? SovereignTheme.darkObsidian
                            : Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        final title = titleCtrl.text.trim();
                        final amt =
                            double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                        if (title.isNotEmpty && amt > 0) {
                          try {
                            await DatabaseHelper().insertSplitExpense({
                              'group_id': groupId,
                              'title': title,
                              'amount': amt,
                              'paid_by': paidByCtrl.text.trim(),
                              'split_type': splitType,
                              'date': DateTime.now().toIso8601String(),
                            });
                            final updated = await DatabaseHelper()
                                .getSplitExpenses(groupId);
                            setModalState(() {
                              expenses = updated;
                              titleCtrl.clear();
                              amountCtrl.clear();
                            });
                            await _loadData();
                          } catch (e) {
                            debugPrint('Error inserting split expense: $e');
                          }
                        }
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Add Shared Expense'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showQuickSplitSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          final bill = double.tryParse(_quickBillCtrl.text.trim()) ?? 0.0;
          final tax = double.tryParse(_quickTaxCtrl.text.trim()) ?? 0.0;
          final taxAmount = bill * (tax / 100);
          final tipAmount = bill * (_tipPercentage / 100);
          final totalGrand = bill + taxAmount + tipAmount;
          final perHead = _peopleCount > 0 ? totalGrand / _peopleCount : 0.0;

          return Padding(
            padding: EdgeInsets.only(
              bottom:
                  (MediaQuery.of(context).viewInsets.bottom).clamp(0.0, 600.0) +
                  20,
              left: 20,
              right: 20,
              top: 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: accentCol.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.bolt, color: accentCol, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Quick Tip & Bill Splitter',
                      style: GoogleFonts.lora(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: SovereignTheme.getHeadingColor(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _quickBillCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setSheetState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Bill Amount (₹)',
                          prefixIcon: Icon(Icons.receipt_long),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 1,
                      child: TextField(
                        controller: _quickTaxCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setSheetState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Tax / GST %',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Tip Percentage',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: SovereignTheme.getTextSecondary(context),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [0.0, 5.0, 10.0, 15.0, 20.0].map((tip) {
                    final isSel = _tipPercentage == tip;
                    return GestureDetector(
                      onTap: () => setSheetState(() => _tipPercentage = tip),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSel
                              ? accentCol
                              : SovereignTheme.getCardBg(context),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSel
                                ? accentCol
                                : SovereignTheme.getBorder(context),
                          ),
                        ),
                        child: Text(
                          '${tip.toInt()}%',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: isSel
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: isSel
                                ? (isDark
                                      ? SovereignTheme.darkObsidian
                                      : Colors.white)
                                : SovereignTheme.getTextPrimary(context),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Split Among People',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: SovereignTheme.getTextPrimary(context),
                      ),
                    ),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () {
                            if (_peopleCount > 1) {
                              setSheetState(() => _peopleCount--);
                            }
                          },
                        ),
                        Text(
                          '$_peopleCount',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: () => setSheetState(() => _peopleCount++),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? SovereignTheme.darkForestMist
                        : SovereignTheme.forestMist,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: accentCol.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Grand Total (Bill + Tax + Tip)',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: SovereignTheme.getTextSecondary(context),
                            ),
                          ),
                          Text(
                            '₹${totalGrand.toStringAsFixed(1)}',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: SovereignTheme.getTextPrimary(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'SHARE PER PERSON',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: accentCol,
                            ),
                          ),
                          Text(
                            '₹${perHead.toStringAsFixed(0)}',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: accentCol,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accentCol,
                          foregroundColor: isDark
                              ? SovereignTheme.darkObsidian
                              : Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          final message =
                              'Hey! Our bill split breakdown:\nTotal: ₹${totalGrand.toStringAsFixed(0)} (Bill: ₹${bill.toStringAsFixed(0)} + Tip/Tax: ₹${(taxAmount + tipAmount).toStringAsFixed(0)})\nPer person share ($_peopleCount people): ₹${perHead.toStringAsFixed(0)} each.';
                          final url = Uri.parse(
                            'https://wa.me/?text=${Uri.encodeComponent(message)}',
                          );
                          if (await canLaunchUrl(url)) {
                            await launchUrl(
                              url,
                              mode: LaunchMode.externalApplication,
                            );
                          }
                        },
                        icon: const Icon(Icons.share, size: 18),
                        label: const Text('WhatsApp Share'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          Navigator.pop(context);
                          // Pre-fill Khata entry dialog with split amount
                          final nameCtrl = TextEditingController(
                            text: 'Split Group Share',
                          );
                          final amtCtrl = TextEditingController(
                            text: perHead.toStringAsFixed(0),
                          );
                          final noteCtrl = TextEditingController(
                            text:
                                'Quick split of ₹${totalGrand.toStringAsFixed(0)} among $_peopleCount people',
                          );

                          showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              backgroundColor: cardBg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                              title: Text(
                                'Save Split as Khata Entry',
                                style: GoogleFonts.lora(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextField(
                                    controller: nameCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Person / Group Name',
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: amtCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    decoration: const InputDecoration(
                                      labelText: 'Share Amount (₹)',
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: noteCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Notes',
                                    ),
                                  ),
                                ],
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Cancel'),
                                ),
                                ElevatedButton(
                                  onPressed: () async {
                                    final name = nameCtrl.text.trim();
                                    final amt =
                                        double.tryParse(amtCtrl.text.trim()) ??
                                        perHead;
                                    final messenger = ScaffoldMessenger.of(
                                      context,
                                    );
                                    if (name.isNotEmpty && amt > 0) {
                                      await DatabaseHelper().insertKhataEntry({
                                        'person_name': name,
                                        'phone': '',
                                        'type': 'lent',
                                        'amount': amt,
                                        'note': noteCtrl.text.trim(),
                                        'due_date': null,
                                        'created_at': DateTime.now()
                                            .toIso8601String(),
                                        'is_settled': 0,
                                      });
                                      await _loadData();
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      if (mounted) {
                                        messenger.showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Saved ₹${amt.toStringAsFixed(0)} Khata entry for $name',
                                            ),
                                            backgroundColor:
                                                SovereignTheme.darkEmerald,
                                            behavior: SnackBarBehavior.floating,
                                          ),
                                        );
                                      }
                                    }
                                  },
                                  child: const Text('Save to Khata'),
                                ),
                              ],
                            ),
                          );
                        },
                        icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                        label: const Text('Save to Khata'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double totalLent = 0.0;
    double totalBorrowed = 0.0;
    int pendingCount = 0;
    int settledCount = 0;
    int overdueCount = 0;

    final now = DateTime.now();

    for (final d in _debts) {
      final isSettled = (d['is_settled'] ?? 0) == 1;
      if (isSettled) {
        settledCount++;
      } else {
        pendingCount++;
        final amt = (d['amount'] as num?)?.toDouble() ?? 0.0;
        if (d['type'] == 'lent') {
          totalLent += amt;
        } else {
          totalBorrowed += amt;
        }

        if (d['due_date'] != null && d['due_date'].toString().isNotEmpty) {
          final due = DateTime.tryParse(d['due_date']);
          if (due != null && due.isBefore(now)) {
            overdueCount++;
          }
        }
      }
    }
    double netBalance = totalLent - totalBorrowed;

    final uniqueContacts = <String>{};
    for (final d in _debts) {
      final name = (d['person_name'] as String? ?? '').trim();
      if (name.isNotEmpty) uniqueContacts.add(name.toLowerCase());
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = SovereignTheme.getPageBg(context);
    final headingCol = SovereignTheme.getHeadingColor(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    List<Map<String, dynamic>> filteredDebts = _debts.where((d) {
      final isSettled = (d['is_settled'] ?? 0) == 1;
      if (_filter == 'pending') return !isSettled;
      if (_filter == 'settled') return isSettled;
      if (_filter == 'overdue') {
        if (isSettled || d['due_date'] == null) return false;
        final due = DateTime.tryParse(d['due_date'].toString());
        return due != null && due.isBefore(now);
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Shared accounts',
          style: GoogleFonts.lora(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: headingCol,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.bolt_outlined),
            tooltip: 'Quick Bill Splitter',
            onPressed: _showQuickSplitSheet,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: accentCol,
          unselectedLabelColor: SovereignTheme.getTextSecondary(context),
          indicatorColor: accentCol,
          labelStyle: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
          unselectedLabelStyle: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.normal,
          ),
          tabs: const [
            Tab(text: 'Khata IOUs'),
            Tab(text: 'Group Splits'),
            Tab(text: 'Tools & Calc'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: SovereignTheme.darkEmerald,
              ),
            )
          : Column(
              children: [
                _buildHeroMetricsCard(netBalance, totalLent, totalBorrowed),
                _buildQuickActionToolbar(),
                if (_tabController.index == 0)
                  _buildCleanFilterBar(
                    _debts.length,
                    pendingCount,
                    overdueCount,
                    settledCount,
                    uniqueContacts.length,
                  ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildDebtsTab(filteredDebts),
                      _buildGroupsTab(),
                      _buildToolsTab(),
                    ],
                  ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _tabController.index == 0
            ? _showAddKhataDialog
            : (_tabController.index == 1
                  ? _showAddGroupDialog
                  : _showQuickSplitSheet),
        backgroundColor: accentCol,
        icon: Icon(
          _tabController.index == 0
              ? Icons.post_add
              : (_tabController.index == 1 ? Icons.group_add : Icons.bolt),
          color: isDark
              ? SovereignTheme.darkObsidian
              : SovereignTheme.cardWhite,
        ),
        label: Text(
          _tabController.index == 0
              ? 'New IOU Entry'
              : (_tabController.index == 1 ? 'New Group' : 'Quick Split'),
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: isDark
                ? SovereignTheme.darkObsidian
                : SovereignTheme.cardWhite,
          ),
        ),
      ),
    );
  }

  Widget _buildHeroMetricsCard(
    double netBalance,
    double totalLent,
    double totalBorrowed,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: SovereignTheme.heroCardDecoration(context: context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'GOOD COMPANY. CLEAR ACCOUNTS.',
            style: SovereignTheme.overline(context: context),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${netBalance >= 0 ? '+' : '-'}₹${netBalance.abs().toStringAsFixed(0)}',
              style: SovereignTheme.monoNumeric(fontSize: 28, context: context),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 20,
            runSpacing: 8,
            children: [
              Text(
                'Lent ₹${totalLent.toStringAsFixed(0)}',
                style: SovereignTheme.bodySans(fontSize: 12, context: context),
              ),
              Text(
                'Borrowed ₹${totalBorrowed.toStringAsFixed(0)}',
                style: SovereignTheme.bodySans(fontSize: 12, context: context),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> _showSettleQrShortcutModal() async {
    final prefs = await SharedPreferences.getInstance();
    final qrPath = prefs.getString('user_upi_qr_image_path');
    final upiVpa = prefs.getString('user_upi_vpa') ?? '';
    final userName = prefs.getString('user_display_name') ?? 'Vitt Member';

    if (!mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final accentCol = isDark
        ? SovereignTheme.lotusPink
        : SovereignTheme.deepForest;

    showModalBottomSheet(
      context: context,
      backgroundColor: cardBg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.qr_code_2_rounded, color: accentCol),
                      const SizedBox(width: 8),
                      Text(
                        'Settle & Receive Payment',
                        style: SovereignTheme.displaySerif(
                          fontSize: 18,
                          context: ctx,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: SovereignTheme.lotusPinkBorder,
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: SovereignTheme.lotusPink.withValues(alpha: 0.2),
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    if (qrPath != null && File(qrPath).existsSync())
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          File(qrPath),
                          width: 220,
                          height: 220,
                          fit: BoxFit.contain,
                        ),
                      )
                    else if (upiVpa.isNotEmpty)
                      Column(
                        children: [
                          Icon(
                            Icons.qr_code_scanner_rounded,
                            size: 140,
                            color: const Color(0xFF0F172A),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            upiVpa,
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 48,
                              color: Colors.grey,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No UPI QR Code Uploaded Yet',
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Upload your Google Pay / PhonePe QR code to let friends scan and settle instantly.',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    Text(
                      userName,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: SovereignTheme.getBorder(ctx)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () async {
                        final picker = ImagePicker();
                        final img = await picker.pickImage(
                          source: ImageSource.gallery,
                          imageQuality: 95,
                        );
                        if (img != null) {
                          await prefs.setString(
                            'user_upi_qr_image_path',
                            img.path,
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) _showSettleQrShortcutModal();
                        }
                      },
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: Text(qrPath != null ? 'Replace QR' : 'Upload QR'),
                    ),
                  ),
                  if (upiVpa.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accentCol,
                          foregroundColor: isDark
                              ? SovereignTheme.darkObsidian
                              : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: upiVpa));
                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('UPI ID copied!')),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text('Copy UPI ID'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionToolbar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          _buildQuickActionChip(
            icon: Icons.qr_code_2_rounded,
            label: 'Settle via QR',
            onTap: _showSettleQrShortcutModal,
            isPrimary: true,
          ),
          const SizedBox(width: 8),
          _buildQuickActionChip(
            icon: Icons.table_chart_outlined,
            label: 'Excel Grid Split',
            onTap: _showExcelSpreadsheetModal,
          ),
          const SizedBox(width: 8),
          _buildQuickActionChip(
            icon: Icons.bolt,
            label: 'Quick Split',
            onTap: _showQuickSplitSheet,
          ),
          const SizedBox(width: 8),
          _buildQuickActionChip(
            icon: Icons.receipt_long_outlined,
            label: 'Scan Receipt',
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'OCR Receipt Splitter ready. Upload receipt image to split line items.',
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          _buildQuickActionChip(
            icon: Icons.auto_awesome,
            label: 'Net Settle Engine',
            onTap: () {
              setState(() => _tabController.index = 1);
            },
          ),
          const SizedBox(width: 8),
          _buildQuickActionChip(
            icon: Icons.event_repeat,
            label: 'Recurring Rent',
            onTap: () {
              _showAddKhataDialog();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionChip({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isPrimary = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isPrimary
        ? SovereignTheme.citron
        : SovereignTheme.getCardBg(context);
    final borderCol = isPrimary
        ? SovereignTheme.citron
        : SovereignTheme.getBorder(context);
    final accentCol = isPrimary
        ? SovereignTheme.ink
        : (isDark ? SovereignTheme.darkEmerald : SovereignTheme.deepForest);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderCol, width: isPrimary ? 1.2 : 0.8),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: accentCol),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isPrimary
                    ? accentCol
                    : SovereignTheme.getTextPrimary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCleanFilterBar(
    int totalCount,
    int pendingCount,
    int overdueCount,
    int settledCount,
    int contactCount,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final borderCol = SovereignTheme.getBorder(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildCleanFilterPill('all', 'All ($totalCount)'),
                  const SizedBox(width: 6),
                  _buildCleanFilterPill('pending', 'Pending ($pendingCount)'),
                  const SizedBox(width: 6),
                  if (overdueCount > 0) ...[
                    _buildCleanFilterPill(
                      'overdue',
                      'Overdue ⚠️ ($overdueCount)',
                    ),
                    const SizedBox(width: 6),
                  ],
                  _buildCleanFilterPill('settled', 'Settled ($settledCount)'),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // View Toggle: By Entry vs Cumulative Contacts
          InteractiveBounce(
            scaleFactor: 0.93,
            onTap: () {
              HapticHelper.medium();
              setState(() => _isCumulativeView = !_isCumulativeView);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _isCumulativeView
                    ? accentCol.withValues(alpha: 0.18)
                    : SovereignTheme.getCardBg(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _isCumulativeView
                      ? accentCol
                      : borderCol.withValues(alpha: 0.6),
                  width: _isCumulativeView ? 1.4 : 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isCumulativeView
                        ? Icons.people_alt
                        : Icons.view_agenda_outlined,
                    size: 13,
                    color: _isCumulativeView
                        ? accentCol
                        : SovereignTheme.ashGrey,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _isCumulativeView
                        ? 'By Contact ($contactCount)'
                        : 'By Entry',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: _isCumulativeView
                          ? FontWeight.bold
                          : FontWeight.w600,
                      color: _isCumulativeView
                          ? accentCol
                          : SovereignTheme.ashGrey,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCleanFilterPill(String value, String label) {
    final isSelected = _filter == value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final borderCol = SovereignTheme.getBorder(context);

    return InteractiveBounce(
      scaleFactor: 0.93,
      onTap: () {
        HapticHelper.selection();
        setState(() => _filter = value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? accentCol.withValues(alpha: 0.15)
              : SovereignTheme.getCardBg(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected ? accentCol : borderCol.withValues(alpha: 0.6),
            width: isSelected ? 1.2 : 0.8,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? accentCol : SovereignTheme.ashGrey,
          ),
        ),
      ),
    );
  }

  Widget _buildDebtsTab(List<Map<String, dynamic>> debtsList) {
    if (_isCumulativeView) {
      return _buildCumulativeContactsTab(debtsList);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final textPrimary = SovereignTheme.getTextPrimary(context);
    final posCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final incBg = isDark
        ? SovereignTheme.darkForestMist
        : SovereignTheme.forestMist;
    final expBg = isDark
        ? SovereignTheme.darkTerracottaWash
        : SovereignTheme.terracottaWash;

    return debtsList.isEmpty
        ? _buildCleanEmptyState(
            icon: Icons.handshake_outlined,
            title: 'No Khata Entries Found',
            subtitle:
                'Track 1-on-1 personal debts, shared restaurant bills, and IOUs with reminders you choose to share in WhatsApp.',
            actionLabel: 'Add IOU Entry',
            onAction: _showAddKhataDialog,
          )
        : ListView.builder(
            padding: const EdgeInsets.only(
              left: 16,
              right: 16,
              top: 8,
              bottom: 100,
            ),
            itemCount: debtsList.length,
            itemBuilder: (context, index) {
              final d = debtsList[index];
              final id = d['id'] as int;
              final owes = d['type'] == 'lent';
              final personName = d['person_name'] as String? ?? 'Person';
              final amt = (d['amount'] as num?)?.toDouble() ?? 0.0;
              final phone = d['phone'] as String? ?? '';
              final isSettled = (d['is_settled'] ?? 0) == 1;

              bool isOverdue = false;
              if (d['due_date'] != null &&
                  d['due_date'].toString().isNotEmpty) {
                final due = DateTime.tryParse(d['due_date'].toString());
                if (due != null && due.isBefore(DateTime.now()) && !isSettled) {
                  isOverdue = true;
                }
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isSettled ? cardBg.withValues(alpha: 0.6) : cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isOverdue
                        ? SovereignTheme.terracotta
                        : (isSettled
                              ? borderCol.withValues(alpha: 0.4)
                              : borderCol),
                    width: isOverdue ? 1.2 : 0.8,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: isSettled
                              ? SovereignTheme.ashGrey.withValues(alpha: 0.2)
                              : (owes ? incBg : expBg),
                          child: Text(
                            personName.isNotEmpty
                                ? personName[0].toUpperCase()
                                : '?',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.bold,
                              color: isSettled
                                  ? SovereignTheme.ashGrey
                                  : (owes ? posCol : SovereignTheme.terracotta),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    personName,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: isSettled
                                          ? SovereignTheme.ashGrey
                                          : textPrimary,
                                      decoration: isSettled
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                  if (isSettled) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: posCol.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        'Settled',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          color: posCol,
                                        ),
                                      ),
                                    ),
                                  ] else if (isOverdue) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: SovereignTheme.terracotta
                                            .withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'Overdue',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          color: SovereignTheme.terracotta,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if ((d['note'] as String? ?? '').isNotEmpty)
                                Text(
                                  d['note'] as String,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    color: SovereignTheme.ashGrey,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Text(
                          '${owes ? '+' : '-'}₹${amt.toStringAsFixed(0)}',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isSettled
                                ? SovereignTheme.ashGrey
                                : (owes ? posCol : SovereignTheme.terracotta),
                            decoration: isSettled
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: SovereignTheme.terracotta,
                          ),
                          onPressed: () => _deleteKhataEntry(id),
                          tooltip: 'Delete Entry',
                          visualDensity: VisualDensity.compact,
                        ),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _toggleSettledStatus(d),
                              icon: Icon(
                                isSettled
                                    ? Icons.undo
                                    : Icons.check_circle_outline,
                                size: 13,
                              ),
                              label: Text(
                                isSettled ? 'Reopen' : 'Settle',
                                style: const TextStyle(fontSize: 10),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                            const SizedBox(width: 6),
                            OutlinedButton.icon(
                              onPressed: () {
                                ReminderUtils.sendWhatsAppReminder(
                                  phone: phone,
                                  personName: personName,
                                  amount: amt,
                                  isOwedToUser: owes,
                                  note: d['note'] as String? ?? '',
                                );
                              },
                              icon: const Icon(Icons.chat, size: 13),
                              label: const Text(
                                'Remind',
                                style: TextStyle(fontSize: 10),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                            const SizedBox(width: 6),
                            ElevatedButton.icon(
                              onPressed: () {
                                if (phone.contains('@')) {
                                  UpiUtils.launchUpiPayment(
                                    upiId: phone,
                                    name: personName,
                                    amount: amt,
                                    note: 'Khata settlement with $personName',
                                  );
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Add a valid UPI ID to trigger UPI settlement.',
                                      ),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.payment, size: 13),
                              label: const Text(
                                'UPI Settle',
                                style: TextStyle(fontSize: 10),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: accentCol,
                                foregroundColor: isDark
                                    ? SovereignTheme.darkObsidian
                                    : Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
  }

  Widget _buildCumulativeContactsTab(List<Map<String, dynamic>> debtsList) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final textPrimary = SovereignTheme.getTextPrimary(context);
    final posCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;
    final incBg = isDark
        ? SovereignTheme.darkForestMist
        : SovereignTheme.forestMist;
    final expBg = isDark
        ? SovereignTheme.darkTerracottaWash
        : SovereignTheme.terracottaWash;
    final now = DateTime.now();

    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final d in debtsList) {
      final rawName = (d['person_name'] as String? ?? 'Friend').trim();
      final key = rawName.toLowerCase();
      grouped.putIfAbsent(key, () => []);
      grouped[key]!.add(d);
    }

    if (grouped.isEmpty) {
      return _buildCleanEmptyState(
        icon: Icons.people_outline,
        title: 'No Contact Ledgers Found',
        subtitle:
            'Add IOUs or split bills to track cumulative positions per person.',
        actionLabel: 'Add IOU Entry',
        onAction: _showAddKhataDialog,
      );
    }

    final List<Map<String, dynamic>> contactCards = [];
    grouped.forEach((key, items) {
      final displayName = (items.first['person_name'] as String? ?? 'Friend')
          .trim();
      String phone = '';
      for (final it in items) {
        final p = (it['phone'] as String? ?? '').trim();
        if (p.isNotEmpty) {
          phone = p;
          break;
        }
      }

      double totalLent = 0.0;
      double totalBorrowed = 0.0;
      double settledLent = 0.0;
      double settledBorrowed = 0.0;
      int pendingCount = 0;
      int settledCount = 0;
      int overdueCount = 0;

      for (final it in items) {
        final isSettled = (it['is_settled'] ?? 0) == 1;
        final amt = (it['amount'] as num?)?.toDouble() ?? 0.0;
        final isLent = it['type'] == 'lent';

        if (isSettled) {
          settledCount++;
          if (isLent) {
            settledLent += amt;
          } else {
            settledBorrowed += amt;
          }
        } else {
          pendingCount++;
          if (isLent) {
            totalLent += amt;
          } else {
            totalBorrowed += amt;
          }

          if (it['due_date'] != null && it['due_date'].toString().isNotEmpty) {
            final due = DateTime.tryParse(it['due_date'].toString());
            if (due != null && due.isBefore(now)) {
              overdueCount++;
            }
          }
        }
      }

      final netBalance = totalLent - totalBorrowed;

      contactCards.add({
        'key': key,
        'displayName': displayName,
        'phone': phone,
        'totalLent': totalLent,
        'totalBorrowed': totalBorrowed,
        'settledLent': settledLent,
        'settledBorrowed': settledBorrowed,
        'netBalance': netBalance,
        'pendingCount': pendingCount,
        'settledCount': settledCount,
        'overdueCount': overdueCount,
        'items': items,
      });
    });

    // Sort: Contacts with active pending balance first (by magnitude), then fully settled
    contactCards.sort((a, b) {
      final aPending = (a['pendingCount'] as int) > 0;
      final bPending = (b['pendingCount'] as int) > 0;
      if (aPending && !bPending) return -1;
      if (!aPending && bPending) return 1;
      return (b['netBalance'] as double).abs().compareTo(
        (a['netBalance'] as double).abs(),
      );
    });

    return ListView.builder(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 8, bottom: 100),
      itemCount: contactCards.length,
      itemBuilder: (context, index) {
        final c = contactCards[index];
        final key = c['key'] as String;
        final displayName = c['displayName'] as String;
        final phone = c['phone'] as String;
        final netBalance = c['netBalance'] as double;
        final totalLent = c['totalLent'] as double;
        final totalBorrowed = c['totalBorrowed'] as double;
        final pendingCount = c['pendingCount'] as int;
        final overdueCount = c['overdueCount'] as int;
        final items = c['items'] as List<Map<String, dynamic>>;
        final isExpanded = _expandedContacts.contains(key);

        final bool isOwed = netBalance > 0;
        final bool isAllSettled = pendingCount == 0;

        final statusColor = isAllSettled
            ? SovereignTheme.ashGrey
            : (isOwed ? posCol : SovereignTheme.terracotta);

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: isAllSettled ? cardBg.withValues(alpha: 0.6) : cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: overdueCount > 0
                  ? SovereignTheme.terracotta
                  : (isAllSettled
                        ? borderCol.withValues(alpha: 0.4)
                        : borderCol),
              width: overdueCount > 0 ? 1.4 : 0.8,
            ),
          ),
          child: Column(
            children: [
              // Contact Summary Header
              InkWell(
                onTap: () {
                  HapticHelper.light();
                  setState(() {
                    if (isExpanded) {
                      _expandedContacts.remove(key);
                    } else {
                      _expandedContacts.add(key);
                    }
                  });
                },
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: isAllSettled
                                ? SovereignTheme.ashGrey.withValues(alpha: 0.15)
                                : (isOwed ? incBg : expBg),
                            child: Text(
                              displayName.isNotEmpty
                                  ? displayName[0].toUpperCase()
                                  : '?',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        displayName,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: textPrimary,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    if (overdueCount > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: SovereignTheme.terracotta
                                              .withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          '$overdueCount Overdue',
                                          style: const TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                            color: SovereignTheme.terracotta,
                                          ),
                                        ),
                                      )
                                    else if (isAllSettled)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: posCol.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          'All Settled',
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                            color: posCol,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  phone.isNotEmpty
                                      ? '$phone · ${items.length} entries ($pendingCount pending)'
                                      : '${items.length} total entries ($pendingCount pending)',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    color: SovereignTheme.ashGrey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Net Balance Indicator
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                isAllSettled
                                    ? '₹0'
                                    : '${isOwed ? '+' : '-'}₹${netBalance.abs().toStringAsFixed(0)}',
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: statusColor,
                                ),
                              ),
                              Text(
                                isAllSettled
                                    ? 'Settled'
                                    : (isOwed ? 'Owes you' : 'You owe'),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: statusColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Breakdown Bar
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E2620)
                              : const Color(0xFFF0F6F2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Lent: ₹${totalLent.toStringAsFixed(0)} · Borrowed: ₹${totalBorrowed.toStringAsFixed(0)}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: SovereignTheme.getTextSecondary(context),
                              ),
                            ),
                            Row(
                              children: [
                                Text(
                                  isExpanded
                                      ? 'Hide breakdown'
                                      : 'View breakdown',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: accentCol,
                                  ),
                                ),
                                Icon(
                                  isExpanded
                                      ? Icons.keyboard_arrow_up
                                      : Icons.keyboard_arrow_down,
                                  size: 16,
                                  color: accentCol,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Cumulative Quick Actions
              if (!isAllSettled)
                Padding(
                  padding: const EdgeInsets.only(
                    left: 14,
                    right: 14,
                    bottom: 10,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      // Remind via WhatsApp (Consolidated)
                      OutlinedButton.icon(
                        onPressed: () {
                          HapticHelper.light();
                          final pendingItems = items
                              .where((e) => (e['is_settled'] ?? 0) != 1)
                              .toList();
                          _sendCumulativeWhatsAppReminder(
                            displayName,
                            phone,
                            netBalance,
                            pendingItems,
                          );
                        },
                        icon: const Icon(Icons.chat, size: 13),
                        label: const Text(
                          'Summary Remind',
                          style: TextStyle(fontSize: 10),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: 6),
                      // UPI Settle
                      if (phone.contains('@'))
                        ElevatedButton.icon(
                          onPressed: () {
                            HapticHelper.medium();
                            UpiUtils.launchUpiPayment(
                              upiId: phone,
                              name: displayName,
                              amount: netBalance.abs(),
                              note: 'Khata settlement with $displayName',
                            );
                          },
                          icon: const Icon(Icons.payment, size: 13),
                          label: Text(
                            'UPI Settle ₹${netBalance.abs().toStringAsFixed(0)}',
                            style: const TextStyle(fontSize: 10),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentCol,
                            foregroundColor: isDark
                                ? SovereignTheme.darkObsidian
                                : Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      const SizedBox(width: 6),
                      // Settle All Button
                      ElevatedButton.icon(
                        onPressed: () {
                          HapticHelper.success();
                          _settleAllForContact(displayName, items);
                        },
                        icon: const Icon(Icons.check_circle_outline, size: 13),
                        label: const Text(
                          'Settle All',
                          style: TextStyle(fontSize: 10),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: posCol,
                          foregroundColor: isDark
                              ? SovereignTheme.darkObsidian
                              : Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                ),

              // Expanded Itemized Line Items
              if (isExpanded) ...[
                Container(height: 0.8, color: borderCol),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  color: isDark
                      ? const Color(0xFF141916)
                      : const Color(0xFFF9FAF9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Itemized Transactions (${items.length})',
                            style: GoogleFonts.lora(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: SovereignTheme.getHeadingColor(context),
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              HapticHelper.light();
                              _showAddKhataDialog();
                            },
                            child: Row(
                              children: [
                                Icon(
                                  Icons.add_circle_outline,
                                  size: 13,
                                  color: accentCol,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Add for $displayName',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: accentCol,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...items.map((item) {
                        final itemId = item['id'] as int;
                        final itemLent = item['type'] == 'lent';
                        final itemAmt =
                            (item['amount'] as num?)?.toDouble() ?? 0.0;
                        final itemSettled = (item['is_settled'] ?? 0) == 1;
                        final itemNote = (item['note'] as String? ?? 'Expense')
                            .trim();
                        final itemDate =
                            (item['created_at']?.toString() ??
                                    item['date']?.toString() ??
                                    '')
                                .split('T')
                                .first;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: borderCol.withValues(alpha: 0.5),
                              width: 0.6,
                            ),
                          ),
                          child: Row(
                            children: [
                              GestureDetector(
                                onTap: () {
                                  HapticHelper.selection();
                                  _toggleSettledStatus(item);
                                },
                                child: Icon(
                                  itemSettled
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank,
                                  size: 18,
                                  color: itemSettled
                                      ? posCol
                                      : SovereignTheme.ashGrey,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      itemNote.isNotEmpty
                                          ? itemNote
                                          : (itemLent ? 'Lent' : 'Borrowed'),
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        decoration: itemSettled
                                            ? TextDecoration.lineThrough
                                            : null,
                                        color: itemSettled
                                            ? SovereignTheme.ashGrey
                                            : textPrimary,
                                      ),
                                    ),
                                    if (itemDate.isNotEmpty)
                                      Text(
                                        '$itemDate · ${itemLent ? "Lent" : "Borrowed"}',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 10,
                                          color: SovereignTheme.ashGrey,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                '${itemLent ? '+' : '-'}₹${itemAmt.toStringAsFixed(0)}',
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: itemSettled
                                      ? SovereignTheme.ashGrey
                                      : (itemLent
                                            ? posCol
                                            : SovereignTheme.terracotta),
                                  decoration: itemSettled
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 16,
                                  color: SovereignTheme.terracotta,
                                ),
                                onPressed: () {
                                  HapticHelper.heavy();
                                  _deleteKhataEntry(itemId);
                                },
                                tooltip: 'Delete',
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  void _sendCumulativeWhatsAppReminder(
    String personName,
    String phone,
    double netBalance,
    List<Map<String, dynamic>> pendingItems,
  ) {
    final owesUser = netBalance >= 0;
    final buffer = StringBuffer();
    buffer.writeln('Hi $personName! 👋\n');
    if (owesUser) {
      buffer.writeln(
        'Friendly balance summary from VITT. Net amount pending: ₹${netBalance.toStringAsFixed(0)}.\n',
      );
    } else {
      buffer.writeln(
        'Ready to settle our pending balance. Net amount I owe you: ₹${netBalance.abs().toStringAsFixed(0)}.\n',
      );
    }
    buffer.writeln('Breakdown (${pendingItems.length} items):');
    for (final item in pendingItems.take(5)) {
      final amt = (item['amount'] as num?)?.toDouble() ?? 0.0;
      final type = item['type'] == 'lent' ? 'Lent' : 'Borrowed';
      final note = (item['note'] as String? ?? '').trim();
      buffer.writeln(
        '• $type: ₹${amt.toStringAsFixed(0)}${note.isNotEmpty ? ' ($note)' : ''}',
      );
    }
    if (pendingItems.length > 5) {
      buffer.writeln('• +${pendingItems.length - 5} more items');
    }
    buffer.writeln(
      '\nSettle anytime via UPI 🙏\n— Sent via VITT Sovereign Companion',
    );

    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    String fullPhone = cleanPhone;
    if (fullPhone.startsWith('0') && fullPhone.length == 11) {
      fullPhone = '91${fullPhone.substring(1)}';
    } else if (fullPhone.length == 10) {
      fullPhone = '91$fullPhone';
    }

    final urlString =
        'https://wa.me/$fullPhone?text=${Uri.encodeComponent(buffer.toString())}';
    launchUrl(Uri.parse(urlString), mode: LaunchMode.externalApplication);
  }

  Future<void> _settleAllForContact(
    String personName,
    List<Map<String, dynamic>> items,
  ) async {
    final pendingItems = items
        .where((e) => (e['is_settled'] ?? 0) != 1)
        .toList();
    if (pendingItems.isEmpty) return;

    final double totalLent = pendingItems
        .where((e) => e['type'] == 'lent')
        .fold(
          0.0,
          (sum, e) => sum + ((e['amount'] as num?)?.toDouble() ?? 0.0),
        );

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Settle All with $personName?',
          style: GoogleFonts.lora(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Text(
          'This will mark all ${pendingItems.length} pending entries with $personName as settled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(color: SovereignTheme.ashGrey),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: SovereignTheme.darkEmerald,
              foregroundColor: SovereignTheme.ink,
            ),
            child: Text(
              'Settle All (${pendingItems.length})',
              style: GoogleFonts.plusJakartaSans(
                color: SovereignTheme.ink,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final db = await DatabaseHelper().database;
      await db.transaction((txn) async {
        for (final item in pendingItems) {
          await txn.update(
            'khata_entries',
            {'is_settled': 1},
            where: 'id = ?',
            whereArgs: [item['id']],
          );
        }
      });

      await _loadData();

      if (!mounted) return;

      if (totalLent > 0 && _userGoals.isNotEmpty) {
        _promptDepositToGoal(personName, totalLent);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('All pending entries with $personName settled!'),
            backgroundColor: SovereignTheme.darkEmerald,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error settling all for contact: $e');
    }
  }

  Widget _buildGroupsTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final textPrimary = SovereignTheme.getTextPrimary(context);
    final iconCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    return _groups.isEmpty
        ? _buildCleanEmptyState(
            icon: Icons.group_outlined,
            title: 'No Split Groups Active',
            subtitle:
                'Create shared expense pools for vacation trips, house rent, or group dinners.',
            actionLabel: 'Create New Group',
            onAction: _showAddGroupDialog,
          )
        : ListView.builder(
            padding: const EdgeInsets.only(
              left: 16,
              right: 16,
              top: 8,
              bottom: 100,
            ),
            itemCount: _groups.length,
            itemBuilder: (context, index) {
              final g = _groups[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                color: cardBg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: borderCol, width: 0.8),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: iconCol.withValues(alpha: 0.12),
                    child: Icon(Icons.group, color: iconCol, size: 20),
                  ),
                  title: Text(
                    g['name'] as String,
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    'Tap to open shared ledger & split expenses',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: SovereignTheme.ashGrey,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: SovereignTheme.terracotta,
                          size: 18,
                        ),
                        onPressed: () => _deleteGroup(g['id'] as int),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        color: SovereignTheme.ashGrey,
                      ),
                    ],
                  ),
                  onTap: () => _showGroupDetailsModal(g),
                ),
              );
            },
          );
  }

  void _showExcelSpreadsheetModal() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    final List<Map<String, dynamic>> items = [
      {'title': 'Starter & Appetizers', 'amount': 850.0, 'taxPct': 5.0},
      {'title': 'Main Courses', 'amount': 1650.0, 'taxPct': 5.0},
      {'title': 'Beverages & Desserts', 'amount': 700.0, 'taxPct': 18.0},
    ];

    final titleCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    double selectedTaxPct = 5.0;
    int peopleCount = 4;
    double tipPct = 10.0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          double subtotal = 0.0;
          double totalTax = 0.0;
          for (final item in items) {
            final base = (item['amount'] as num).toDouble();
            final tax = base * ((item['taxPct'] as num).toDouble() / 100);
            subtotal += base;
            totalTax += tax;
          }
          final totalTip = subtotal * (tipPct / 100);
          final grandTotal = subtotal + totalTax + totalTip;
          final perHeadAverage = peopleCount > 0
              ? grandTotal / peopleCount
              : 0.0;

          return Padding(
            padding: EdgeInsets.only(
              bottom:
                  (MediaQuery.of(ctx).viewInsets.bottom).clamp(0.0, 600.0) + 20,
              left: 16,
              right: 16,
              top: 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: accentCol.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.table_chart_outlined,
                              color: accentCol,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Excel Grid & Formula Splitter',
                                style: GoogleFonts.lora(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: SovereignTheme.getHeadingColor(ctx),
                                ),
                              ),
                              Text(
                                '=SUM(Items) + GST + Tip Formula Engine',
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 10,
                                  color: SovereignTheme.ashGrey,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          if (items.isNotEmpty)
                            IconButton(
                              icon: const Icon(Icons.refresh_rounded, size: 20),
                              tooltip: 'Clear spreadsheet',
                              onPressed: () {
                                setSheetState(() => items.clear());
                              },
                            ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 20),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Excel Data Grid
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: SovereignTheme.getBorder(ctx),
                        width: 0.8,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        Container(
                          color: isDark
                              ? const Color(0xFF1B2E24)
                              : const Color(0xFFEBF3ED),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Text(
                                  'ITEM / DESC',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'AMT (₹)',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.right,
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'GST %',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.right,
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'PER HEAD',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.right,
                                ),
                              ),
                              const SizedBox(width: 32),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        if (items.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: Center(
                              child: Text(
                                'No items in spreadsheet yet. Add your first item below!',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  color: SovereignTheme.getTextSecondary(ctx),
                                ),
                              ),
                            ),
                          ),
                        ...items.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final it = entry.value;
                          final base = (it['amount'] as num).toDouble();
                          final tax =
                              base * ((it['taxPct'] as num).toDouble() / 100);
                          final itemTotal = base + tax;
                          final itemPerHead = peopleCount > 0
                              ? itemTotal / peopleCount
                              : 0.0;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: SovereignTheme.getBorder(ctx),
                                  width: 0.4,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: InkWell(
                                    onTap: () {
                                      // Edit item title
                                      final editCtrl = TextEditingController(
                                        text: it['title'],
                                      );
                                      showDialog(
                                        context: ctx,
                                        builder: (dCtx) => AlertDialog(
                                          title: const Text('Edit Item Name'),
                                          content: TextField(
                                            controller: editCtrl,
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dCtx),
                                              child: const Text('Cancel'),
                                            ),
                                            ElevatedButton(
                                              onPressed: () {
                                                if (editCtrl.text
                                                    .trim()
                                                    .isNotEmpty) {
                                                  setSheetState(
                                                    () => it['title'] = editCtrl
                                                        .text
                                                        .trim(),
                                                  );
                                                }
                                                Navigator.pop(dCtx);
                                              },
                                              child: const Text('Save'),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                    child: Text(
                                      it['title'] as String,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: InkWell(
                                    onTap: () {
                                      // Edit amount
                                      final editAmt = TextEditingController(
                                        text: base.toStringAsFixed(0),
                                      );
                                      showDialog(
                                        context: ctx,
                                        builder: (dCtx) => AlertDialog(
                                          title: const Text('Edit Amount'),
                                          content: TextField(
                                            controller: editAmt,
                                            keyboardType:
                                                const TextInputType.numberWithOptions(
                                                  decimal: true,
                                                ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dCtx),
                                              child: const Text('Cancel'),
                                            ),
                                            ElevatedButton(
                                              onPressed: () {
                                                final newV = double.tryParse(
                                                  editAmt.text.trim(),
                                                );
                                                if (newV != null && newV > 0) {
                                                  setSheetState(
                                                    () => it['amount'] = newV,
                                                  );
                                                }
                                                Navigator.pop(dCtx);
                                              },
                                              child: const Text('Save'),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                    child: Text(
                                      '₹${base.toStringAsFixed(0)}',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 12,
                                      ),
                                      textAlign: TextAlign.right,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: PopupMenuButton<double>(
                                    initialValue: (it['taxPct'] as num)
                                        .toDouble(),
                                    tooltip: 'Change GST',
                                    onSelected: (newPct) {
                                      setSheetState(
                                        () => it['taxPct'] = newPct,
                                      );
                                    },
                                    itemBuilder: (_) =>
                                        [0.0, 5.0, 12.0, 18.0, 28.0]
                                            .map(
                                              (r) => PopupMenuItem(
                                                value: r,
                                                child: Text(
                                                  '${r.toStringAsFixed(0)}% GST',
                                                ),
                                              ),
                                            )
                                            .toList(),
                                    child: Text(
                                      '${(it['taxPct'] as num).toStringAsFixed(0)}% ▾',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 12,
                                        color: accentCol,
                                      ),
                                      textAlign: TextAlign.right,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    '₹${itemPerHead.toStringAsFixed(0)}',
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: accentCol,
                                    ),
                                    textAlign: TextAlign.right,
                                  ),
                                ),
                                SizedBox(
                                  width: 32,
                                  child: IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 16,
                                      color: Colors.redAccent,
                                    ),
                                    padding: EdgeInsets.zero,
                                    tooltip: 'Delete row',
                                    onPressed: () {
                                      setSheetState(() => items.removeAt(idx));
                                    },
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Add Item Row Form
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Item Name',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: amtCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Amt (₹)',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      DropdownButton<double>(
                        value: selectedTaxPct,
                        underline: const SizedBox(),
                        isDense: true,
                        items: [0.0, 5.0, 12.0, 18.0, 28.0]
                            .map(
                              (r) => DropdownMenuItem(
                                value: r,
                                child: Text('${r.toStringAsFixed(0)}%'),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setSheetState(() => selectedTaxPct = v);
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                      ElevatedButton(
                        onPressed: () {
                          final title = titleCtrl.text.trim();
                          final amt =
                              double.tryParse(amtCtrl.text.trim()) ?? 0.0;
                          if (title.isNotEmpty && amt > 0) {
                            setSheetState(() {
                              items.add({
                                'title': title,
                                'amount': amt,
                                'taxPct': selectedTaxPct,
                              });
                              titleCtrl.clear();
                              amtCtrl.clear();
                            });
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accentCol,
                          foregroundColor: isDark
                              ? SovereignTheme.ink
                              : SovereignTheme.onInk,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Icon(Icons.add, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // People Count Control
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Split Among People',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () {
                              if (peopleCount > 1) {
                                setSheetState(() => peopleCount--);
                              }
                            },
                          ),
                          Text(
                            '$peopleCount',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline),
                            onPressed: () => setSheetState(() => peopleCount++),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Formula Auto-Sum Card
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? SovereignTheme.darkForestMist
                          : SovereignTheme.forestMist,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: accentCol.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '=SUM(Subtotal Base)',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 11,
                                color: SovereignTheme.getTextSecondary(ctx),
                              ),
                            ),
                            Text(
                              '₹${subtotal.toStringAsFixed(0)}',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '=SUM(GST + Tip)',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 11,
                                color: SovereignTheme.getTextSecondary(ctx),
                              ),
                            ),
                            Text(
                              '₹${(totalTax + totalTip).toStringAsFixed(0)}',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Divider(height: 1),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '=AVERAGE(Per Head for $peopleCount people)',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: accentCol,
                              ),
                            ),
                            Text(
                              '₹${perHeadAverage.toStringAsFixed(0)}',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: accentCol,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // CSV / WhatsApp / Save Actions
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            final StringBuffer csv = StringBuffer();
                            csv.writeln(
                              'Item,Amount (INR),GST (%),Per Head Share (INR)',
                            );
                            for (final it in items) {
                              final base = (it['amount'] as num).toDouble();
                              final taxPct = (it['taxPct'] as num).toDouble();
                              final share =
                                  (base * (1 + taxPct / 100)) / peopleCount;
                              csv.writeln(
                                '"${it['title']}",$base,$taxPct,${share.toStringAsFixed(2)}',
                              );
                            }
                            csv.writeln('SUBTOTAL,$subtotal,,');
                            csv.writeln('GRAND TOTAL,$grandTotal,,');
                            csv.writeln('PER HEAD AVERAGE,$perHeadAverage,,');

                            Clipboard.setData(
                              ClipboardData(text: csv.toString()),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  '📋 Spreadsheet CSV copied to clipboard! Ready to paste into Excel or Google Sheets.',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy, size: 16),
                          label: const Text('Copy CSV'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            if (grandTotal <= 0) return;
                            // Save to Khata / Split Entries
                            final db = DatabaseHelper();
                            for (int i = 1; i < peopleCount; i++) {
                              await db.insertKhataEntry({
                                'person_name': 'Person $i',
                                'amount': perHeadAverage,
                                'type': 'lent',
                                'note':
                                    'Excel Split Share (${items.length} items)',
                                'created_at': DateTime.now().toIso8601String(),
                                'is_settled': 0,
                              });
                            }
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                              _loadData();
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      '✅ Created $peopleCount Khata split entries of ₹${perHeadAverage.toStringAsFixed(0)} each!',
                                    ),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            }
                          },
                          icon: const Icon(Icons.save_outlined, size: 16),
                          label: const Text('Save to Khata'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final StringBuffer msg = StringBuffer();
                            msg.writeln('📊 *VITT Excel Split Breakdown*');
                            msg.writeln('-----------------------------------');
                            for (final it in items) {
                              msg.writeln(
                                '• ${it['title']}: ₹${(it['amount'] as num).toStringAsFixed(0)}',
                              );
                            }
                            msg.writeln('-----------------------------------');
                            msg.writeln(
                              'Grand Total (with Tax/Tip): ₹${grandTotal.toStringAsFixed(0)}',
                            );
                            msg.writeln(
                              '*Each Person ($peopleCount people): ₹${perHeadAverage.toStringAsFixed(0)}*',
                            );

                            final url = Uri.parse(
                              'https://wa.me/?text=${Uri.encodeComponent(msg.toString())}',
                            );
                            if (await canLaunchUrl(url)) {
                              await launchUrl(
                                url,
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          },
                          icon: const Icon(Icons.share, size: 16),
                          label: const Text('Share'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentCol,
                            foregroundColor: isDark
                                ? SovereignTheme.darkObsidian
                                : Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildToolsTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = SovereignTheme.getCardBg(context);
    final borderCol = SovereignTheme.getBorder(context);
    final accentCol = isDark
        ? SovereignTheme.darkEmerald
        : SovereignTheme.deepForest;

    double totalLent = 0.0;
    double recoveredAmt = 0.0;
    int settledCount = 0;
    int totalDays = 0;

    for (var debt in _debts) {
      if (debt['type'] == 'lent') {
        final amt = (debt['amount'] as num?)?.toDouble() ?? 0.0;
        totalLent += amt;
        if ((debt['is_settled'] ?? 0) == 1) {
          recoveredAmt += amt;
          settledCount++;
          final createdAt = DateTime.tryParse(
            debt['created_at']?.toString() ?? '',
          );
          if (createdAt != null) {
            totalDays += DateTime.now().difference(createdAt).inDays;
          }
        }
      }
    }

    final recoveryIndexStr = totalLent > 0
        ? '${((recoveredAmt / totalLent) * 100).toStringAsFixed(0)}%'
        : '0%';
    final avgDaysStr = settledCount > 0
        ? '${(totalDays / settledCount).toStringAsFixed(1)} Days'
        : '0.0 Days';

    return SingleChildScrollView(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 8, bottom: 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Excel Matrix Split Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderCol, width: 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'EXCEL GRID & FORMULA SPLITTER',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: accentCol,
                      ),
                    ),
                    const Icon(
                      Icons.table_chart_outlined,
                      size: 18,
                      color: SovereignTheme.sageGreen,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Itemized spreadsheet matrix with =SUM(), GST % tax, tip formulas, and Excel CSV export.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: SovereignTheme.getTextSecondary(context),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _showExcelSpreadsheetModal,
                    icon: const Icon(Icons.grid_on_outlined, size: 16),
                    label: const Text('Open Excel Split Sheet'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentCol,
                      foregroundColor: isDark
                          ? SovereignTheme.darkObsidian
                          : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Quick Tip Calculator Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderCol, width: 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'QUICK BILL & TIP CALCULATOR',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: accentCol,
                      ),
                    ),
                    const Icon(
                      Icons.bolt,
                      size: 18,
                      color: SovereignTheme.ochreAmber,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Instantly divide restaurant bills, tax, and tips among friends with a single tap.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: SovereignTheme.getTextSecondary(context),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _showQuickSplitSheet,
                    icon: const Icon(Icons.calculate_outlined, size: 16),
                    label: const Text('Open Tip Calculator'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentCol,
                      foregroundColor: isDark
                          ? SovereignTheme.darkObsidian
                          : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Cashflow & Debt Recovery Analysis Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderCol, width: 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PERSONAL LIQUIDITY DEBT LOCK',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: SovereignTheme.getTextSecondary(context),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Debt Recovery Index',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              color: SovereignTheme.ashGrey,
                            ),
                          ),
                          Text(
                            recoveryIndexStr,
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: SovereignTheme.sageGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Avg Settlement Time',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              color: SovereignTheme.ashGrey,
                            ),
                          ),
                          Text(
                            avgDaysStr,
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: SovereignTheme.getTextPrimary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCleanEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 100),
    child: VittEmptyState(
      icon: icon,
      title: title,
      description: subtitle,
      actionLabel: actionLabel,
      onAction: onAction,
    ),
  );
}
