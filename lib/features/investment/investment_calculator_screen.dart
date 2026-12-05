import '../../core/widgets/vitt_design.dart';
import '../../core/widgets/vitt_motion.dart';
import '../../core/theme/sovereign_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/financial_calculator.dart';
import '../../core/theme/vitt_theme.dart';

/// Investment Calculator Screen
/// Provides SIP, FD, EMI, RD calculators with visual results
class InvestmentCalculatorScreen extends StatefulWidget {
  const InvestmentCalculatorScreen({super.key});

  @override
  State<InvestmentCalculatorScreen> createState() =>
      _InvestmentCalculatorScreenState();
}

class _InvestmentCalculatorScreenState extends State<InvestmentCalculatorScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // SIP Controllers
  final _sipAmountController = TextEditingController(text: '5000');
  final _sipRateController = TextEditingController(text: '12');
  final _sipYearsController = TextEditingController(text: '10');

  // FD Controllers
  final _fdPrincipalController = TextEditingController(text: '100000');
  final _fdRateController = TextEditingController(text: '7');
  final _fdYearsController = TextEditingController(text: '5');

  // EMI Controllers
  final _emiPrincipalController = TextEditingController(text: '1000000');
  final _emiRateController = TextEditingController(text: '8.5');
  final _emiYearsController = TextEditingController(text: '20');

  // RD Controllers
  final _rdAmountController = TextEditingController(text: '5000');
  final _rdRateController = TextEditingController(text: '6.5');
  final _rdYearsController = TextEditingController(text: '5');

  Map<String, dynamic>? _sipResult;
  Map<String, dynamic>? _fdResult;
  Map<String, dynamic>? _emiResult;
  Map<String, dynamic>? _rdResult;

  bool _isCalculating = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _sipAmountController.dispose();
    _sipRateController.dispose();
    _sipYearsController.dispose();
    _fdPrincipalController.dispose();
    _fdRateController.dispose();
    _fdYearsController.dispose();
    _emiPrincipalController.dispose();
    _emiRateController.dispose();
    _emiYearsController.dispose();
    _rdAmountController.dispose();
    _rdRateController.dispose();
    _rdYearsController.dispose();
    super.dispose();
  }

  double _number(TextEditingController controller, String label) {
    final value = double.tryParse(controller.text);
    if (value == null || !value.isFinite) {
      throw ArgumentError('Enter a valid $label.');
    }
    return value;
  }

  int _years(TextEditingController controller) {
    final value = int.tryParse(controller.text);
    if (value == null || value <= 0 || value > 100) {
      throw ArgumentError('Enter a whole duration from 1 to 100 years.');
    }
    return value;
  }

  Future<void> _calculateSIP() async {
    setState(() {
      _isCalculating = true;
      _sipResult = null;
    });
    try {
      final monthlyInvestment = _number(_sipAmountController, 'Amount or rate');
      final expectedRate = _number(_sipRateController, 'Amount or rate');
      final durationMonths = (_years(_sipYearsController)) * 12;

      final result = FinancialCalculator.calculateSIP(
        monthlyInvestment: monthlyInvestment,
        expectedRate: expectedRate,
        durationMonths: durationMonths,
      );

      setState(() => _sipResult = result);
    } on ArgumentError catch (e) {
      _showError(e.message.toString());
    } catch (e) {
      _showError('SIP calculation failed');
    }
    setState(() => _isCalculating = false);
  }

  Future<void> _calculateFD() async {
    setState(() {
      _isCalculating = true;
      _fdResult = null;
    });
    try {
      final principal = _number(_fdPrincipalController, 'Amount or rate');
      final rate = _number(_fdRateController, 'Amount or rate');
      final tenureMonths = (_years(_fdYearsController)) * 12;

      final result = FinancialCalculator.calculateFD(
        principal: principal,
        rate: rate,
        tenureMonths: tenureMonths,
      );

      setState(() => _fdResult = result);
    } on ArgumentError catch (e) {
      _showError(e.message.toString());
    } catch (e) {
      _showError('FD calculation failed');
    }
    setState(() => _isCalculating = false);
  }

  Future<void> _calculateEMI() async {
    setState(() {
      _isCalculating = true;
      _emiResult = null;
    });
    try {
      final principal = _number(_emiPrincipalController, 'Amount or rate');
      final rate = _number(_emiRateController, 'Amount or rate');
      final tenureMonths = (_years(_emiYearsController)) * 12;

      final result = FinancialCalculator.calculateEMI(
        principal: principal,
        rate: rate,
        tenureMonths: tenureMonths,
      );

      setState(() => _emiResult = result);
    } on ArgumentError catch (e) {
      _showError(e.message.toString());
    } catch (e) {
      _showError('EMI calculation failed');
    }
    setState(() => _isCalculating = false);
  }

  Future<void> _calculateRD() async {
    setState(() {
      _isCalculating = true;
      _rdResult = null;
    });
    try {
      final monthlyDeposit = _number(_rdAmountController, 'Amount or rate');
      final rate = _number(_rdRateController, 'Amount or rate');
      final tenureMonths = (_years(_rdYearsController)) * 12;

      final result = FinancialCalculator.calculateRD(
        monthlyDeposit: monthlyDeposit,
        rate: rate,
        tenureMonths: tenureMonths,
      );

      setState(() => _rdResult = result);
    } on ArgumentError catch (e) {
      _showError(e.message.toString());
    } catch (e) {
      _showError('RD calculation failed');
    }
    setState(() => _isCalculating = false);
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: VittTheme.coral),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Investment Calculators'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'SIP', icon: Icon(Icons.trending_up, size: 18)),
            Tab(text: 'FD', icon: Icon(Icons.savings, size: 18)),
            Tab(text: 'EMI', icon: Icon(Icons.calculate, size: 18)),
            Tab(text: 'RD', icon: Icon(Icons.account_balance, size: 18)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildSIPCalculator(),
          _buildFDCalculator(),
          _buildEMICalculator(),
          _buildRDCalculator(),
        ],
      ),
    );
  }

  Widget _buildSIPCalculator() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const VittPageIntro(
            eyebrow: 'Invest in your tomorrow',
            title: 'Little by little. More over time.',
          ),
          _buildInfoCard(
            'SIP Calculator',
            'Calculate returns on your Systematic Investment Plan',
            Icons.trending_up,
          ),
          const SizedBox(height: 24),
          _buildTextField(
            controller: _sipAmountController,
            label: 'Monthly Investment',
            prefix: '₹',
            suffix: '/month',
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: _sipRateController,
            label: 'Expected Return Rate',
            suffix: '% p.a.',
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: _sipYearsController,
            label: 'Investment Period',
            suffix: 'years',
          ),
          const SizedBox(height: 24),
          _buildCalculateButton(
            onPressed: _calculateSIP,
            label: 'Calculate SIP Returns',
          ),
          if (_sipResult != null) ...[
            const SizedBox(height: 24),
            _buildSIPResult(_sipResult!),
          ],
        ],
      ),
    );
  }

  Widget _buildFDCalculator() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const VittPageIntro(
            eyebrow: 'A steady foundation',
            title: 'Let time do its work.',
          ),
          _buildInfoCard(
            'FD Calculator',
            'Calculate maturity amount on Fixed Deposit',
            Icons.savings,
          ),
          const SizedBox(height: 24),
          _buildTextField(
            controller: _fdPrincipalController,
            label: 'Principal Amount',
            prefix: '₹',
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: _fdRateController,
            label: 'Interest Rate',
            suffix: '% p.a.',
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: _fdYearsController,
            label: 'Tenure',
            suffix: 'years',
          ),
          const SizedBox(height: 24),
          _buildCalculateButton(
            onPressed: _calculateFD,
            label: 'Calculate FD Maturity',
          ),
          if (_fdResult != null) ...[
            const SizedBox(height: 24),
            _buildFDResult(_fdResult!),
          ],
        ],
      ),
    );
  }

  Widget _buildEMICalculator() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const VittPageIntro(
            eyebrow: 'Borrow with clarity',
            title: 'Know what lies ahead.',
          ),
          _buildInfoCard(
            'EMI Calculator',
            'Calculate your Equated Monthly Installment',
            Icons.calculate,
          ),
          const SizedBox(height: 24),
          _buildTextField(
            controller: _emiPrincipalController,
            label: 'Loan Amount',
            prefix: '₹',
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: _emiRateController,
            label: 'Interest Rate',
            suffix: '% p.a.',
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: _emiYearsController,
            label: 'Loan Tenure',
            suffix: 'years',
          ),
          const SizedBox(height: 24),
          _buildCalculateButton(
            onPressed: _calculateEMI,
            label: 'Calculate EMI',
          ),
          if (_emiResult != null) ...[
            const SizedBox(height: 24),
            _buildEMIResult(_emiResult!),
          ],
        ],
      ),
    );
  }

  Widget _buildRDCalculator() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const VittPageIntro(
            eyebrow: 'A habit worth keeping',
            title: 'Small steps. Steady progress.',
          ),
          _buildInfoCard(
            'RD Calculator',
            'Calculate Recurring Deposit maturity amount',
            Icons.account_balance,
          ),
          const SizedBox(height: 24),
          _buildTextField(
            controller: _rdAmountController,
            label: 'Monthly Deposit',
            prefix: '₹',
            suffix: '/month',
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: _rdRateController,
            label: 'Interest Rate',
            suffix: '% p.a.',
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: _rdYearsController,
            label: 'Tenure',
            suffix: 'years',
          ),
          const SizedBox(height: 24),
          _buildCalculateButton(
            onPressed: _calculateRD,
            label: 'Calculate RD Maturity',
          ),
          if (_rdResult != null) ...[
            const SizedBox(height: 24),
            _buildRDResult(_rdResult!),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoCard(String title, String subtitle, IconData icon) {
    final heading = SovereignTheme.getHeadingColor(context);
    return VittReveal(
      index: 2,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: SovereignTheme.cardDecoration(context: context),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: SovereignTheme.getCardRaisedBg(context),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: heading, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: SovereignTheme.bodySans(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: heading,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: SovereignTheme.bodySans(
                      fontSize: 12,
                      context: context,
                      color: SovereignTheme.getTextSecondary(context),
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

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    String? prefix,
    String? suffix,
  }) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
      ],
      decoration: InputDecoration(
        labelText: label,
        prefixText: prefix,
        suffixText: suffix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
      ),
    );
  }

  Widget _buildCalculateButton({
    required VoidCallback onPressed,
    required String label,
  }) {
    return FilledButton.icon(
      onPressed: () {
        if (_isCalculating) return;
        onPressed();
      },
      icon: _isCalculating
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Theme.of(context).colorScheme.onPrimary,
              ),
            )
          : const Icon(Icons.calculate),
      label: Text(label),
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
      ),
    );
  }

  Widget _buildSIPResult(Map<String, dynamic> result) {
    final totalInvested = result['total_invested'] ?? 0;
    final futureValue = result['future_value'] ?? 0;
    final wealthGained = result['wealth_gained'] ?? 0;
    final returns = result['returns_percentage'] ?? 0;

    return _buildResultCard(
      title: 'SIP Projection',
      items: [
        _ResultItem('Total Invested', _formatCurrency(totalInvested), false),
        _ResultItem('Future Value', _formatCurrency(futureValue), true),
        _ResultItem('Wealth Gained', _formatCurrency(wealthGained), false),
        _ResultItem('Total Returns', '$returns%', false),
      ],
      investedAmount: totalInvested.toDouble(),
      returns: wealthGained.toDouble(),
    );
  }

  Widget _buildFDResult(Map<String, dynamic> result) {
    final principal = result['principal'] ?? 0;
    final maturity = result['maturity_amount'] ?? 0;
    final interest = result['interest_earned'] ?? 0;
    final effectiveRate = result['effective_annual_rate'] ?? 0;

    return _buildResultCard(
      title: 'FD Maturity',
      items: [
        _ResultItem('Principal', _formatCurrency(principal), false),
        _ResultItem('Maturity Amount', _formatCurrency(maturity), true),
        _ResultItem('Interest Earned', _formatCurrency(interest), false),
        _ResultItem('Effective Rate', '$effectiveRate% p.a.', false),
      ],
      investedAmount: principal.toDouble(),
      returns: interest.toDouble(),
    );
  }

  Widget _buildEMIResult(Map<String, dynamic> result) {
    final principal = result['principal'] ?? 0;
    final emi = result['emi'] ?? 0;
    final totalPayment = result['total_payment'] ?? 0;
    final totalInterest = result['total_interest'] ?? 0;

    return _buildResultCard(
      title: 'EMI Breakdown',
      items: [
        _ResultItem('Loan Amount', _formatCurrency(principal), false),
        _ResultItem('Monthly EMI', _formatCurrency(emi), true),
        _ResultItem('Total Payment', _formatCurrency(totalPayment), false),
        _ResultItem('Total Interest', _formatCurrency(totalInterest), false),
      ],
      investedAmount: principal.toDouble(),
      returns: totalInterest.toDouble(),
      isLoan: true,
    );
  }

  Widget _buildRDResult(Map<String, dynamic> result) {
    final totalDeposited = result['total_deposited'] ?? 0;
    final maturity = result['maturity_amount'] ?? 0;
    final interest = result['interest_earned'] ?? 0;

    return _buildResultCard(
      title: 'RD Maturity',
      items: [
        _ResultItem('Total Deposited', _formatCurrency(totalDeposited), false),
        _ResultItem('Maturity Amount', _formatCurrency(maturity), true),
        _ResultItem('Interest Earned', _formatCurrency(interest), false),
      ],
      investedAmount: totalDeposited.toDouble(),
      returns: interest.toDouble(),
    );
  }

  Widget _buildResultCard({
    required String title,
    required List<_ResultItem> items,
    required double investedAmount,
    required double returns,
    bool isLoan = false,
  }) {
    final accent = SovereignTheme.getHeadingColor(context);
    final track = SovereignTheme.getBorder(context);
    final total = investedAmount + returns;
    final fraction = total > 0 ? (investedAmount / total).clamp(0.0, 1.0) : 0.0;
    final percentage = total > 0
        ? (returns / total * 100).clamp(0.0, 100.0)
        : 0.0;
    final gauge = SizedBox.square(
      dimension: 112,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.square(
            dimension: 100,
            child: CircularProgressIndicator(
              value: fraction,
              strokeWidth: 9,
              backgroundColor: track,
              valueColor: AlwaysStoppedAnimation(accent),
              strokeCap: StrokeCap.round,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isLoan ? 'Interest' : 'Returns',
                style: SovereignTheme.bodySans(
                  fontSize: 10,
                  color: SovereignTheme.getTextSecondary(context),
                ),
              ),
              Text(
                '${percentage.toStringAsFixed(1)}%',
                style: SovereignTheme.monoNumeric(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: accent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
    final legend = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _LegendItem(
          color: accent,
          label: isLoan ? 'Principal' : 'Invested',
          value: _formatCurrency(investedAmount.round()),
        ),
        const SizedBox(height: 16),
        _LegendItem(
          color: track,
          label: isLoan ? 'Interest' : 'Returns',
          value: _formatCurrency(returns.round()),
        ),
      ],
    );
    return VittReveal(
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: SovereignTheme.cardDecoration(context: context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.auto_graph, color: accent, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: SovereignTheme.displaySerif(
                      fontSize: 22,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 360 &&
                    MediaQuery.textScalerOf(context).scale(1) < 1.4) {
                  return Row(
                    children: [
                      gauge,
                      const SizedBox(width: 24),
                      Expanded(child: legend),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: gauge),
                    const SizedBox(height: 24),
                    legend,
                  ],
                );
              },
            ),
            const Divider(height: 40),
            ...items.map((item) => _buildResultRow(item, accent)),
          ],
        ),
      ),
    );
  }

  Widget _buildResultRow(_ResultItem item, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 6,
        children: [
          Text(
            item.label,
            style: SovereignTheme.bodySans(
              fontSize: 12,
              color: SovereignTheme.getTextSecondary(context),
            ),
          ),
          Text(
            item.value,
            style: SovereignTheme.monoNumeric(
              fontWeight: item.isHighlighted
                  ? FontWeight.w700
                  : FontWeight.w500,
              fontSize: item.isHighlighted ? 20 : 14,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  String _formatCurrency(num value) {
    if (value >= 10000000) {
      return '₹${(value / 10000000).toStringAsFixed(2)} Cr';
    } else if (value >= 100000) {
      return '₹${(value / 100000).toStringAsFixed(2)} L';
    }
    return '₹${value.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    )}';
  }
}

class _ResultItem {
  final String label;
  final String value;
  final bool isHighlighted;

  _ResultItem(this.label, this.value, this.isHighlighted);
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final String value;

  const _LegendItem({
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 10,
          height: 10,
          margin: const EdgeInsets.only(top: 5),
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: SovereignTheme.bodySans(
                  fontSize: 11,
                  color: SovereignTheme.getTextSecondary(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: SovereignTheme.monoNumeric(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  context: context,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
