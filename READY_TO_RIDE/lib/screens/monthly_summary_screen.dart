import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';

class MonthlySummaryScreen extends StatelessWidget {
  const MonthlySummaryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final currentMonth = state.selectedMonth;
    final monthStr = DateFormat('MMMM yyyy').format(currentMonth);

    final fuelUsage = state.getMonthlyFuelUsage(currentMonth);
    final fuelCost = state.getMonthlyFuelCost(currentMonth);
    final avgMileage = state.getMonthlyMileage(currentMonth);
    final otherExpenses = state.getMonthlyOtherExpenses(currentMonth);
    final totalSpending = state.getMonthlyTotalSpending(currentMonth);

    // Calculate Top Category
    final breakdown = state.getExpenseCategoryBreakdown(currentMonth);
    String topCategory = 'None';
    double topAmt = 0.0;
    breakdown.forEach((cat, data) {
      final amt = data['amount'] as double;
      if (amt > topAmt) {
        topAmt = amt;
        topCategory = cat;
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'MONTHLY SUMMARY',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.8),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Month Selector Bar (< May 2026 >)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF141416),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: Icon(Icons.chevron_left, color: KtmTheme.orange),
                      onPressed: () {
                        final prev = DateTime(currentMonth.year, currentMonth.month - 1);
                        state.setSelectedMonth(prev);
                      },
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: currentMonth,
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                            builder: (context, child) => Theme(
                              data: ThemeData.dark().copyWith(
                                colorScheme: ColorScheme.dark(
                                  primary: KtmTheme.orange,
                                  onPrimary: Colors.white,
                                  surface: const Color(0xFF141416),
                                  onSurface: Colors.white,
                                ),
                              ),
                              child: child!,
                            ),
                          );
                          if (picked != null) {
                            state.setSelectedMonth(picked);
                          }
                        },
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  monthStr,
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                                ),
                                const SizedBox(width: 6),
                                Icon(Icons.calendar_today_outlined, size: 16, color: KtmTheme.orange),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.chevron_right, color: KtmTheme.orange),
                      onPressed: () {
                        final next = DateTime(currentMonth.year, currentMonth.month + 1);
                        state.setSelectedMonth(next);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 1. Fuel Summary Card
              _buildSectionCard(
                title: 'Fuel Summary',
                child: Column(
                  children: [
                    _buildRow('Fuel Usage', '${fuelUsage.toStringAsFixed(1)} L'),
                    _divider(),
                    _buildRow('Fuel Cost', '₹ ${fuelCost.round()}'),
                    _divider(),
                    _buildRow(
                      'Average Mileage',
                      avgMileage != null ? '$avgMileage km/L' : 'Mileage Pending',
                      valueColor: avgMileage != null ? KtmTheme.success : KtmTheme.textSecondary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 2. Expense Summary Card
              _buildSectionCard(
                title: 'Expense Summary',
                child: Column(
                  children: [
                    _buildRow('Expenses', '₹ ${otherExpenses.round()}'),
                    _divider(),
                    _buildRow('Top Category', topCategory),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 3. Total Summary Card (with Total Ownership Spending)
              _buildSectionCard(
                title: 'Total Summary',
                child: Column(
                  children: [
                    _buildRow('Total Fuel Cost', '₹ ${fuelCost.round()}'),
                    _divider(),
                    _buildRow('Total Expenses', '₹ ${otherExpenses.round()}'),
                    _divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text(
                              'Total Ownership Spending',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Colors.white),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '₹ ${totalSpending.round()}',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              color: KtmTheme.orange,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard({required String title, required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF12141A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.5),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: KtmTheme.textSecondary, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: valueColor ?? Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() {
    return const Divider(height: 1, color: Colors.white10);
  }
}