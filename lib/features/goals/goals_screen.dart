import '../../core/theme/sovereign_theme.dart';
import '../../core/widgets/vitt_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:vitt_app/core/widgets/vitt_animate.dart';
import '../../main.dart' show authService;
import '../../core/theme/app_theme.dart';
import '../../core/services/data_service.dart';
import '../../core/services/database_helper.dart';
import '../../core/utils/responsive_utils.dart';

/// Savings Goals Screen - Track progress towards financial goals
class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Savings Goals')),
      body: const GoalsScreenBody(),
    );
  }
}

/// Body content for embedding in tabs
class GoalsScreenBody extends StatefulWidget {
  const GoalsScreenBody({super.key});

  @override
  State<GoalsScreenBody> createState() => _GoalsScreenBodyState();
}

class _GoalsScreenBodyState extends State<GoalsScreenBody> {
  bool _isLoading = true;
  List<GoalData> _goals = [];
  List<Map<String, dynamic>> _savingsTransactions = [];
  List<Map<String, dynamic>> _incomeTransactions = [];
  Map<String, dynamic> _progress = {};

  String get _userId => authService.currentUserId;

  @override
  void initState() {
    super.initState();
    _loadGoals();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadGoals() async {
    setState(() => _isLoading = true);
    try {
      final goals = await dataService.getGoals(_userId);
      final savingsTx = await DatabaseHelper().getSavingsTransactions(
        limit: 10,
      );
      final incomeTx = await DatabaseHelper().getIncomeTransactions(limit: 10);

      // Calculate progress
      double totalTarget = 0;
      double totalCurrent = 0;
      int completed = 0;
      for (final g in goals) {
        totalTarget += g.targetAmount;
        totalCurrent += g.currentAmount;
        if (g.currentAmount >= g.targetAmount) completed++;
      }

      if (mounted) {
        setState(() {
          _goals = goals;
          _savingsTransactions = savingsTx;
          _incomeTransactions = incomeTx;
          _progress = {
            'totalGoals': goals.length,
            'completedGoals': completed,
            'totalTarget': totalTarget,
            'totalCurrent': totalCurrent,
          };
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading goals: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = ResponsiveUtils.getResponsivePadding(context);
    final maxWidth = ResponsiveUtils.getMaxCardWidth(context);

    return Stack(
      children: [
        if (_isLoading)
          const Center(child: CircularProgressIndicator())
        else
          RefreshIndicator(
            onRefresh: _loadGoals,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(padding, padding, padding, 100),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const VittPageIntro(
                        eyebrow: 'The bigger picture',
                        title: 'One step closer.',
                        description: 'Turn your someday into a plan for today.',
                      ),
                      // Overall Progress Card
                      if (_goals.isNotEmpty) ...[
                        _OverallProgressCard(
                          progress: _progress,
                        ).vittAnimate(context).fadeIn().slideY(begin: -0.1),
                        const SizedBox(height: 16),
                      ],

                      // Section Header
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          Text(
                            'Your Goals',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => _showAddGoalDialog(context),
                            icon: const Icon(Icons.add, size: 20),
                            label: const Text('Add Goal'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Goals List
                      if (_goals.isEmpty)
                        _EmptyGoalsPlaceholder(
                          onAdd: () => _showAddGoalDialog(context),
                        )
                      else
                        ..._goals.asMap().entries.map((entry) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child:
                                _GoalCard(
                                      goal: entry.value,
                                      onEdit: () => _showEditGoalDialog(
                                        context,
                                        entry.value,
                                      ),
                                      onAddFunds: () => _showAddFundsDialog(
                                        context,
                                        entry.value,
                                      ),
                                      onDelete: () => _deleteGoal(entry.value),
                                    )
                                    .vittAnimate(
                                      context,
                                      delay: (entry.key * 50).ms,
                                    )
                                    .fadeIn()
                                    .slideX(),
                          );
                        }),

                      if (_savingsTransactions.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Text(
                          'Recent Savings Activity',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Card(
                          elevation: 1,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _savingsTransactions.length,
                            separatorBuilder: (_, _) =>
                                Divider(height: 1, color: Colors.grey[100]),
                            itemBuilder: (context, index) {
                              final tx = _savingsTransactions[index];
                              final amount =
                                  (tx['amount'] as num?)?.toDouble() ?? 0;
                              final description =
                                  tx['description'] as String? ?? 'Unknown';
                              final date = tx['date'] as String? ?? '';
                              final category = tx['category'] as String? ?? '';

                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: AppTheme.incomeGreen
                                      .withValues(alpha: 0.1),
                                  child: const Icon(
                                    Icons.savings_outlined,
                                    color: AppTheme.incomeGreen,
                                    size: 20,
                                  ),
                                ),
                                title: Text(
                                  description,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  category.isNotEmpty ? category : 'Savings',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '+₹${_formatAmount(amount)}',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.incomeGreen,
                                          ),
                                    ),
                                    Text(
                                      _formatTransactionDate(date),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 10,
                                            color: theme.colorScheme.onSurface
                                                .withValues(alpha: 0.5),
                                          ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],

                      if (_incomeTransactions.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Text(
                          'Income Sources',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Card(
                          elevation: 1,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _incomeTransactions.length,
                            separatorBuilder: (_, _) =>
                                Divider(height: 1, color: Colors.grey[100]),
                            itemBuilder: (context, index) {
                              final tx = _incomeTransactions[index];
                              final amount =
                                  (tx['amount'] as num?)?.toDouble() ?? 0;
                              final description =
                                  tx['description'] as String? ?? 'Unknown';
                              final date = tx['date'] as String? ?? '';
                              final category = tx['category'] as String? ?? '';

                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: AppTheme.incomeGreen
                                      .withValues(alpha: 0.1),
                                  child: const Icon(
                                    Icons.trending_up,
                                    color: AppTheme.incomeGreen,
                                    size: 20,
                                  ),
                                ),
                                title: Text(
                                  description,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  category.isNotEmpty ? category : 'Income',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '+₹${_formatAmount(amount)}',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.incomeGreen,
                                          ),
                                    ),
                                    Text(
                                      _formatTransactionDate(date),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 10,
                                            color: theme.colorScheme.onSurface
                                                .withValues(alpha: 0.5),
                                          ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],

                      const SizedBox(height: 80), // Pad for FAB
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (!_isLoading)
          Positioned(
            bottom: 16,
            right: 16,
            child: FloatingActionButton.extended(
              heroTag: null,
              onPressed: () => _showAddGoalDialog(context),
              icon: const Icon(Icons.flag),
              label: const Text('New Goal'),
            ).vittAnimate(context).scale(delay: 300.ms),
          ),
      ],
    );
  }

  String _formatTransactionDate(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      final now = DateTime.now();
      if (date.year == now.year &&
          date.month == now.month &&
          date.day == now.day) {
        return 'Today';
      } else if (date.year == now.year &&
          date.month == now.month &&
          date.day == now.day - 1) {
        return 'Yesterday';
      }
      final months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${months[date.month - 1]} ${date.day}';
    } catch (e) {
      return dateStr;
    }
  }

  void _showAddGoalDialog(BuildContext context) {
    final nameController = TextEditingController();
    final amountController = TextEditingController();
    final initialAmountController = TextEditingController();
    DateTime? deadline;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  left: 24,
                  right: 24,
                  top: 24,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey[300],
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Create Savings Goal',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Goal Name',
                        hintText: 'e.g., Emergency Fund, Vacation, New Car',
                        prefixIcon: Icon(Icons.flag),
                      ),
                      textCapitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountController,
                      decoration: const InputDecoration(
                        labelText: 'Target Amount',
                        hintText: '100000',
                        prefixIcon: Icon(Icons.currency_rupee),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: initialAmountController,
                      decoration: const InputDecoration(
                        labelText: 'Initial Amount (Optional)',
                        hintText: '0',
                        prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today),
                      title: Text(
                        deadline != null
                            ? 'Deadline: ${_formatDate(deadline!)}'
                            : 'Set Deadline (Optional)',
                      ),
                      trailing: deadline != null
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () =>
                                  setModalState(() => deadline = null),
                            )
                          : null,
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: DateTime.now().add(
                            const Duration(days: 90),
                          ),
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 3650),
                          ),
                        );
                        if (picked != null) {
                          setModalState(() => deadline = picked);
                        }
                      },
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
                          final initialAmount =
                              double.tryParse(initialAmountController.text) ??
                              0;
                          if (name.isNotEmpty && amount > 0) {
                            // Create goal via API
                            final created = await dataService.createGoal(
                              userId: _userId,
                              name: name,
                              targetAmount: amount,
                              initialAmount: initialAmount,
                              deadline: deadline?.toIso8601String(),
                            );

                            if (context.mounted) Navigator.pop(context);

                            if (created != null) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) {
                                  ScaffoldMessenger.of(
                                    this.context,
                                  ).showSnackBar(
                                    SnackBar(
                                      content: Text('Goal "$name" created! 🎯'),
                                      backgroundColor: AppTheme.success,
                                    ),
                                  );
                                }
                              });
                              _loadGoals();
                            } else {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) {
                                  ScaffoldMessenger.of(
                                    this.context,
                                  ).showSnackBar(
                                    const SnackBar(
                                      content: Text('Failed to create goal'),
                                      backgroundColor: AppTheme.error,
                                    ),
                                  );
                                }
                              });
                            }
                          }
                        },
                        child: const Text('Create Goal'),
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

  void _showEditGoalDialog(BuildContext context, GoalData goal) {
    final nameController = TextEditingController(text: goal.name);
    final amountController = TextEditingController(
      text: goal.targetAmount.toString(),
    );
    DateTime? deadline = goal.deadline != null
        ? DateTime.tryParse(goal.deadline!)
        : null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  left: 24,
                  right: 24,
                  top: 24,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey[300],
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Edit Goal',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Goal Name',
                        prefixIcon: Icon(Icons.flag),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountController,
                      decoration: const InputDecoration(
                        labelText: 'Target Amount',
                        prefixIcon: Icon(Icons.currency_rupee),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today),
                      title: Text(
                        deadline != null
                            ? 'Deadline: ${_formatDate(deadline!)}'
                            : 'Set Deadline',
                      ),
                      trailing: deadline != null
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () =>
                                  setModalState(() => deadline = null),
                            )
                          : null,
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate:
                              deadline ??
                              DateTime.now().add(const Duration(days: 90)),
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 3650),
                          ),
                        );
                        if (picked != null) {
                          setModalState(() => deadline = picked);
                        }
                      },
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
                          if (name.isNotEmpty && amount > 0) {
                            if (context.mounted) Navigator.pop(context);

                            // Update goal via API
                            final updated = await dataService.updateGoal(
                              userId: _userId,
                              goalId: goal.id!,
                              name: name,
                              targetAmount: amount,
                              deadline: deadline?.toIso8601String(),
                            );

                            if (!mounted) return;
                            if (updated != null) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(
                                  content: Text('Goal "$name" updated! ✅'),
                                  backgroundColor: AppTheme.success,
                                ),
                              );
                            } else {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                const SnackBar(
                                  content: Text('Failed to update goal'),
                                  backgroundColor: AppTheme.error,
                                ),
                              );
                            }
                            _loadGoals();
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

  void _showAddFundsDialog(BuildContext context, GoalData goal) {
    final amountController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Funds'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Current: ₹${_formatAmount(goal.currentAmount)} / ₹${_formatAmount(goal.targetAmount)}',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: amountController,
              decoration: const InputDecoration(
                labelText: 'Amount to Add',
                prefixText: '₹',
              ),
              keyboardType: TextInputType.number,
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final amount = double.tryParse(amountController.text) ?? 0;
              if (amount > 0) {
                if (context.mounted) Navigator.pop(context);

                // Add funds via API
                final updated = await dataService.addFundsToGoal(
                  userId: _userId,
                  goalId: goal.id!,
                  amount: amount,
                );

                if (!mounted) return;
                if (updated != null) {
                  final message = updated.isCompleted
                      ? '🎉 Goal "${goal.name}" completed!'
                      : '₹${_formatAmount(amount)} added to "${goal.name}"';
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    SnackBar(
                      content: Text(message),
                      backgroundColor: AppTheme.success,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    const SnackBar(
                      content: Text('Failed to add funds'),
                      backgroundColor: AppTheme.error,
                    ),
                  );
                }
                _loadGoals();
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteGoal(GoalData goal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Goal'),
        content: Text('Delete "${goal.name}"? This cannot be undone.'),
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

    if (confirmed == true && goal.id != null) {
      final deleted = await dataService.deleteGoal(_userId, goal.id!);
      if (!mounted) return;
      if (deleted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Goal "${goal.name}" deleted'),
            backgroundColor: AppTheme.success,
          ),
        );
      }
      _loadGoals();
    }
  }
}

/// Overall progress card
class _OverallProgressCard extends StatelessWidget {
  final Map<String, dynamic> progress;
  const _OverallProgressCard({required this.progress});
  @override
  Widget build(BuildContext context) {
    final target = (progress['totalTarget'] as num?)?.toDouble() ?? 0;
    final current = (progress['totalCurrent'] as num?)?.toDouble() ?? 0;
    final ratio = target > 0 ? (current / target).clamp(0.0, 1.0) : 0.0;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: SovereignTheme.ink,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              Text(
                'YOUR PROGRESS',
                style: SovereignTheme.overline(
                  color: SovereignTheme.onInkMuted,
                ),
              ),
              Text(
                '${progress['completedGoals'] ?? 0}/${progress['totalGoals'] ?? 0} complete',
                style: SovereignTheme.bodySans(
                  fontSize: 12,
                  color: SovereignTheme.citron,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '₹${_formatAmount(current)}',
              style: SovereignTheme.monoNumeric(
                fontSize: 32,
                color: SovereignTheme.onInk,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'saved towards ₹${_formatAmount(target)}',
            style: SovereignTheme.bodySans(
              fontSize: 12,
              color: SovereignTheme.onInkMuted,
            ),
          ),
          const SizedBox(height: 24),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              color: SovereignTheme.citron,
              backgroundColor: SovereignTheme.onInk.withValues(alpha: .15),
            ),
          ),
        ],
      ),
    );
  }
}

/// Individual goal card
class _GoalCard extends StatelessWidget {
  final GoalData goal;
  final VoidCallback onEdit;
  final VoidCallback onAddFunds;
  final VoidCallback onDelete;

  const _GoalCard({
    required this.goal,
    required this.onEdit,
    required this.onAddFunds,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = goal.targetAmount > 0
        ? (goal.currentAmount / goal.targetAmount)
        : 0.0;
    final isCompleted = goal.currentAmount >= goal.targetAmount;
    final daysLeft = goal.deadline != null
        ? DateTime.tryParse(goal.deadline!)?.difference(DateTime.now()).inDays
        : null;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? AppTheme.incomeGreen.withValues(alpha: 0.1)
                        : AppTheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isCompleted ? Icons.check_circle : Icons.flag,
                    color: isCompleted
                        ? AppTheme.incomeGreen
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
                              goal.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (goal.status == 'completed')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.incomeGreen.withValues(
                                  alpha: 0.1,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Completed',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: AppTheme.incomeGreen,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '₹${_formatAmount(goal.currentAmount)} / ₹${_formatAmount(goal.targetAmount)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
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
            const SizedBox(height: 16),
            // Progress Bar
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                minHeight: 10,
                backgroundColor: Colors.grey[200],
                valueColor: AlwaysStoppedAnimation(
                  isCompleted ? AppTheme.incomeGreen : AppTheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Footer row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (daysLeft != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: daysLeft < 30
                          ? AppTheme.warning.withValues(alpha: 0.1)
                          : Colors.grey[100],
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 14,
                          color: daysLeft < 30
                              ? AppTheme.warning
                              : Colors.grey[600],
                        ),
                        const SizedBox(width: 4),
                        Text(
                          daysLeft > 0 ? '$daysLeft days left' : 'Overdue',
                          style: TextStyle(
                            fontSize: 12,
                            color: daysLeft < 30
                                ? AppTheme.warning
                                : Colors.grey[600],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  const SizedBox(),
                Text(
                  '${(progress * 100).toInt()}%',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isCompleted
                        ? AppTheme.incomeGreen
                        : AppTheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Add funds button
            if (!isCompleted)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onAddFunds,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add Funds'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            if (isCompleted)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: AppTheme.incomeGreen.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.celebration,
                      color: AppTheme.incomeGreen,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Goal Achieved! 🎉',
                      style: TextStyle(
                        color: AppTheme.incomeGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Empty state placeholder
class _EmptyGoalsPlaceholder extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyGoalsPlaceholder({required this.onAdd});
  @override
  Widget build(BuildContext context) => VittEmptyState(
    icon: Icons.flag_outlined,
    title: 'What are you looking forward to?',
    description:
        'A trip, a little security, or something entirely your own. Give it a name and start saving.',
    actionLabel: 'Create First Goal',
    onAction: onAdd,
  );
}

String _formatAmount(double amount) {
  if (amount >= 100000) {
    return '${(amount / 100000).toStringAsFixed(1)}L';
  } else if (amount >= 1000) {
    return '${(amount / 1000).toStringAsFixed(1)}K';
  }
  return amount.toStringAsFixed(0);
}

String _formatDate(DateTime date) {
  return '${date.day}/${date.month}/${date.year}';
}
