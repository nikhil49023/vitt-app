import '../../core/widgets/vitt_motion.dart';
import 'package:flutter/material.dart';
import '../../core/theme/sovereign_theme.dart';
import '../../core/widgets/vitt_design.dart';
import '../budgets/budgets_screen.dart';
import '../goals/goals_screen.dart';
import '../payments/scheduled_payments_screen.dart';
import '../investment/investment_calculator_screen.dart';
import '../split/sovereign_split_lend.dart';
import '../analytics/sovereign_analytics.dart';

class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, String, Widget)>[
      (
        Icons.pie_chart_outline,
        'Budgets',
        'Make room for what matters.',
        const BudgetsScreen(),
      ),
      (
        Icons.flag_outlined,
        'Savings goals',
        'Give your next chapter a head start.',
        const GoalsScreen(),
      ),
      (
        Icons.event_outlined,
        'Bills & reminders',
        'Keep the everyday under control.',
        const ScheduledPaymentsScreen(),
      ),
      (
        Icons.call_split_outlined,
        'Splits & lending',
        'Good company. Clear accounts.',
        const SovereignSplitLend(),
      ),
      (
        Icons.insights_outlined,
        'Spending insights',
        'Find the story behind your spending.',
        const SovereignAnalyticsScreen(),
      ),
      (
        Icons.calculate_outlined,
        'Calculators',
        'See what the future could look like.',
        const InvestmentCalculatorScreen(),
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 24),
            child: Icon(
              Icons.north_east,
              color: SovereignTheme.getHeadingColor(context),
              size: 22,
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 100),
            children: [
              const VittPageIntro(
                eyebrow: 'A future of your choosing',
                title: 'A little clarity.\nMore possibility.',
                description: 'Small decisions today. More freedom tomorrow.',
              ),
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: SovereignTheme.ink,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Stack(
                  children: [
                    const Positioned(
                      right: -40,
                      top: -20,
                      child: VittParallax(
                        child: VittOrbit(size: 220, color: Color(0x44D9ED92)),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'YOUR NEXT CHAPTER',
                            style: SovereignTheme.overline(
                              color: SovereignTheme.onInkMuted,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'Make a plan.\nMake it yours.',
                            style: SovereignTheme.displaySerif(
                              fontSize: 30,
                              color: SovereignTheme.onInk,
                            ),
                          ),
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: SovereignTheme.citron,
                              foregroundColor: SovereignTheme.ink,
                            ),
                            onPressed: () =>
                                _open(context, const BudgetsScreen()),
                            icon: const Icon(Icons.north_east, size: 18),
                            label: const Text('Build your budget'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              const VittSectionHeading(title: 'Your toolkit', index: '01'),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns =
                      constraints.maxWidth >= 560 &&
                          MediaQuery.textScalerOf(context).scale(14) <= 20
                      ? 2
                      : 1;
                  final width =
                      (constraints.maxWidth - (columns - 1) * 12) / columns;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (var i = 0; i < items.length; i++)
                        SizedBox(
                          width: width,
                          child: VittReveal(
                            index: i % 2,
                            child: _tool(context, items[i], i),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 14,
                    color: SovereignTheme.getTextSecondary(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Your plans belong to you. Stored on your device.',
                      style: SovereignTheme.bodySans(
                        fontSize: 11,
                        color: SovereignTheme.getTextSecondary(context),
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

  void _open(BuildContext context, Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  Widget _tool(
    BuildContext context,
    (IconData, String, String, Widget) item,
    int index,
  ) => Material(
    color: SovereignTheme.getCardBg(context),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
      side: BorderSide(color: SovereignTheme.getBorder(context)),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => _open(context, item.$4),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                item.$1,
                size: 21,
                color: SovereignTheme.getHeadingColor(context),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.$2,
                    style: SovereignTheme.bodySans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      context: context,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.$3,
                    style: SovereignTheme.bodySans(
                      fontSize: 12,
                      color: SovereignTheme.getTextSecondary(context),
                      context: context,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(
              Icons.north_east,
              size: 18,
              color: SovereignTheme.getTextSecondary(context),
            ),
          ],
        ),
      ),
    ),
  );
}
