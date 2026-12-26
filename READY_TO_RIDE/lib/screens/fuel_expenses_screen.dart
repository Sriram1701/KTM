import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/app_models.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_segmented_tab.dart';
import 'add_expense_screen.dart';
import 'add_fuel_screen.dart';
import 'expense_detail_screen.dart';
import 'fuel_log_detail_screen.dart';
import 'monthly_summary_screen.dart';

class FuelExpensesScreen extends StatefulWidget {
  const FuelExpensesScreen({super.key});

  @override
  State<FuelExpensesScreen> createState() => _FuelExpensesScreenState();
}

class _FuelExpensesScreenState extends State<FuelExpensesScreen> {
  int _selectedTab = 0; // 0: Fuel, 1: Expenses

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final fuelEntries = state.activeBikeFuelEntries;
    final expenseEntries = state.activeBikeExpenseEntries;
    final selectedMonth = state.selectedMonth;
    final monthDisplay = DateFormat('MMMM yyyy').format(selectedMonth);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'FUEL & EXPENSES',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.8),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Segmented Tabs: Fuel / Expenses
                    KtmSegmentedTab(
                      tabs: const ['Fuel', 'Expenses'],
                      selectedIndex: _selectedTab,
                      onTabChanged: (index) => setState(() => _selectedTab = index),
                    ),
                    const SizedBox(height: 18),

                    if (_selectedTab == 0) ...[
                      // ==========================================
                      // FUEL TAB VIEW
                      // ==========================================
                      // 1. Top Metric Tiles (Avg. Mileage, Total Fuel Cost, Total Expenses)
                      Row(
                        children: [
                          Expanded(
                            child: _buildMetricTile(
                              'Avg. Mileage',
                              state.averageMileage != null ? '${state.averageMileage} km/L' : 'Pending',
                              Icons.speed,
                              valueColor: state.averageMileage != null ? KtmTheme.success : Colors.white,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildMetricTile(
                              'Total Fuel Cost',
                              '${state.currencySymbol} ${state.totalFuelCost.round().toLocaleString()}',
                              Icons.local_gas_station,
                              valueColor: KtmTheme.orange,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildMetricTile(
                              'Total Expenses',
                              '${state.currencySymbol} ${state.totalOtherExpenses.round().toLocaleString()}',
                              Icons.receipt_long,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // 2. Month Selector Card ("This Month (May 2026) ⌵")
                      InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (ctx) => const MonthlySummaryScreen()),
                        ),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF141416),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'This Month ($monthDisplay)',
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(Icons.keyboard_arrow_down, size: 18, color: KtmTheme.orange),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Icon(Icons.arrow_forward_ios, size: 12, color: Colors.white38),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0F1118),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: Colors.white10),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${state.getMonthlyFuelUsage(selectedMonth).toStringAsFixed(1)} L',
                                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                                          ),
                                          const SizedBox(height: 2),
                                          const Text(
                                            'Fuel Usage',
                                            style: TextStyle(fontSize: 10, color: KtmTheme.textSecondary, fontWeight: FontWeight.w600),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0F1118),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: Colors.white10),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${state.currencySymbol} ${state.getMonthlyFuelCost(selectedMonth).round().toLocaleString()}',
                                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: KtmTheme.orange),
                                          ),
                                          const SizedBox(height: 2),
                                          const Text(
                                            'Fuel Cost',
                                            style: TextStyle(fontSize: 10, color: KtmTheme.textSecondary, fontWeight: FontWeight.w600),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 3. Fuel Usage (Litres) Bar Chart
                      _buildFuelUsageBarChart(state),
                      const SizedBox(height: 20),

                      // 4. Recent Fuel Logs Header & List
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text(
                              'Recent Fuel Logs',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.5),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (fuelEntries.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (ctx) => const MonthlySummaryScreen()),
                              ),
                              child: Text(
                                'View All',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: KtmTheme.orange),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (fuelEntries.isEmpty)
                        _buildEmptyState(
                          icon: Icons.local_gas_station_outlined,
                          title: 'No Fuel Logs Yet',
                          subtitle: 'Tap "+ Add Fuel" below to start tracking real refills, mileage, and expenses.',
                        )
                      else
                        ...fuelEntries.take(5).map((entry) => _buildFuelEntryCard(context, entry)),
                    ] else ...[
                      // ==========================================
                      // EXPENSES TAB VIEW
                      // ==========================================
                      // 1. Top Metric Tiles (Total Expenses, This Month, Total Ownership Spending)
                      Row(
                        children: [
                          Expanded(
                            child: _buildMetricTile(
                              'Total Expenses',
                              '${state.currencySymbol} ${state.totalOtherExpenses.round().toLocaleString()}',
                              Icons.receipt_long,
                              valueColor: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildMetricTile(
                              'This Month',
                              '${state.currencySymbol} ${state.getMonthlyOtherExpenses(selectedMonth).round().toLocaleString()}',
                              Icons.calendar_month,
                              valueColor: KtmTheme.orange,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildMetricTile(
                              'Total Spending',
                              '${state.currencySymbol} ${state.totalOwnershipSpending.round().toLocaleString()}',
                              Icons.account_balance_wallet,
                              valueColor: const Color(0xFFFFB300),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // 2. Expense Breakdown Card (Donut Chart & Percentages)
                      _buildExpenseBreakdownCard(state),
                      const SizedBox(height: 20),

                      // 3. Recent Expenses Header & List
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Recent Expenses',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.5),
                          ),
                          if (expenseEntries.isNotEmpty)
                            InkWell(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (ctx) => const MonthlySummaryScreen()),
                              ),
                              child: Text(
                                'View All',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: KtmTheme.orange),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (expenseEntries.isEmpty)
                        _buildEmptyState(
                          icon: Icons.build_circle_outlined,
                          title: 'No Expenses Recorded',
                          subtitle: 'Tap "+ Add Expense" below to track maintenance, oil changes, tyres, and repairs.',
                        )
                      else
                        ...expenseEntries.take(5).map((entry) => _buildExpenseEntryCard(context, entry)),
                    ],
                    const SizedBox(height: 80), // Bottom padding for sticky button
                  ],
                ),
              ),
            ),

            // Bottom Sticky Action Button
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF0D0E14),
                border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
              ),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: KtmTheme.orange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 6,
                  ),
                  icon: const Icon(Icons.add, size: 20),
                  label: Text(
                    _selectedTab == 0 ? 'Add Fuel' : 'Add Expense',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                  ),
                  onPressed: () {
                    if (_selectedTab == 0) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (ctx) => const AddFuelScreen()),
                      );
                    } else {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (ctx) => const AddExpenseScreen()),
                      );
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile(String label, String value, IconData icon, {Color? valueColor}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: KtmTheme.orange, size: 18),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: valueColor ?? Colors.white,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: KtmTheme.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildFuelUsageBarChart(AppStateProvider state) {
    final barData = state.getMonthlyFuelUsageBarData();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Fuel Usage (Litres)',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white),
          ),
          const SizedBox(height: 4),
          const Text(
            'Monthly consumption in litres',
            style: TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: barData.map((data) {
              final month = data['month'] as String;
              final label = data['label'] as String;
              final ratio = data['ratio'] as double;
              final litres = data['litres'] as double;

              return Expanded(
                child: Column(
                  children: [
                    Text(
                      litres > 0 ? label : '',
                      style: const TextStyle(fontSize: 8, color: Colors.white54, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                  Container(
                    width: 22,
                    height: 100,
                    alignment: Alignment.bottomCenter,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B1B1E),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Container(
                      width: 22,
                      height: 100 * (ratio > 0 ? ratio : 0.04),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: ratio > 0
                              ? [const Color(0xFFCC4400), KtmTheme.orange]
                              : const [Color(0xFF2A2D37), Color(0xFF2A2D37)],
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(month, style: const TextStyle(fontSize: 10.5, color: Colors.white70, fontWeight: FontWeight.bold)),
                ],
              ),
            );
          }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildExpenseBreakdownCard(AppStateProvider state) {
    final breakdown = state.getExpenseCategoryBreakdown(state.selectedMonth);
    final colors = [
      const Color(0xFF00E676), // Service: teal/cyan
      const Color(0xFFFF6600), // Tyres: orange
      const Color(0xFF9C27B0), // Oil & Filters: purple
      const Color(0xFF2979FF), // Repairs: blue
      const Color(0xFFFFB300), // Others: amber/yellow
      const Color(0xFFFF5252), // Red
      const Color(0xFF00BCD4), // Cyan
    ];

    if (breakdown.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF141416),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: const Center(
          child: Text(
            'No maintenance expenses for this period.',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ),
      );
    }

    final categories = breakdown.keys.toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Expense Breakdown',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              // Custom Donut Chart
              SizedBox(
                width: 100,
                height: 100,
                child: CustomPaint(
                  painter: _DonutChartPainter(
                    breakdown: breakdown,
                    colors: colors,
                  ),
                ),
              ),
              const SizedBox(width: 20),

              // Legend
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: List.generate(categories.length.clamp(0, 5), (i) {
                    final cat = categories[i];
                    final pct = breakdown[cat]!['percentage'] as int;
                    final color = colors[i % colors.length];

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              cat,
                              style: const TextStyle(fontSize: 11.5, color: Colors.white70, fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '$pct%',
                            style: const TextStyle(fontSize: 11.5, color: Colors.white, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFuelEntryCard(BuildContext context, FuelEntry entry) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (ctx) => FuelLogDetailScreen(entryId: entry.id)),
          );
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF12141A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: KtmTheme.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.local_gas_station, color: KtmTheme.orange, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${entry.quantityLitres.toStringAsFixed(1)} Litres • ${entry.isFullTank ? 'Full Tank' : 'Partial'}',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${entry.date} • ODO ${entry.odometerKm} km',
                      style: const TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${context.read<AppStateProvider>().currencySymbol} ${entry.totalAmount.round().toLocaleString()}',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: KtmTheme.orange),
                  ),
                  const SizedBox(height: 2),
                  if (entry.calculatedMileage != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: KtmTheme.success.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${entry.calculatedMileage} km/L',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: KtmTheme.success),
                      ),
                    )
                  else
                    const Text(
                      'Pending',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.white38),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExpenseEntryCard(BuildContext context, ExpenseEntry entry) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (ctx) => ExpenseDetailScreen(entryId: entry.id)),
          );
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF12141A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: KtmTheme.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(_getCategoryIcon(entry.category), color: KtmTheme.orange, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.category,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${entry.date} • ODO ${entry.odometerKm} km',
                      style: const TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
                    ),
                    if (entry.vendor.isNotEmpty)
                      Text(
                        entry.vendor,
                        style: const TextStyle(fontSize: 10, color: Colors.white54),
                      ),
                  ],
                ),
              ),
              Text(
                '${context.read<AppStateProvider>().currencySymbol} ${entry.amount.round().toLocaleString()}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState({required IconData icon, required String title, required String subtitle}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: BoxDecoration(
        color: const Color(0xFF12141A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: Colors.white38, size: 28),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11.5, color: KtmTheme.textSecondary, height: 1.4),
          ),
        ],
      ),
    );
  }

  IconData _getCategoryIcon(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('oil') && !lower.contains('filter')) return Icons.opacity;
    if (lower.contains('filter')) return Icons.filter_alt_outlined;
    if (lower.contains('chain')) return Icons.link;
    if (lower.contains('tyre') || lower.contains('tire')) return Icons.album_outlined;
    if (lower.contains('brake')) return Icons.pan_tool_outlined;
    if (lower.contains('service')) return Icons.build_circle_outlined;
    if (lower.contains('repair')) return Icons.home_repair_service_outlined;
    if (lower.contains('insurance')) return Icons.shield_outlined;
    if (lower.contains('accessory')) return Icons.motorcycle;
    return Icons.receipt_long;
  }
}

class _DonutChartPainter extends CustomPainter {
  final Map<String, Map<String, dynamic>> breakdown;
  final List<Color> colors;

  _DonutChartPainter({required this.breakdown, required this.colors});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    const strokeWidth = 14.0;

    double startAngle = -math.pi / 2;
    int colorIdx = 0;

    breakdown.forEach((cat, data) {
      final pct = data['percentage'] as int;
      if (pct <= 0) return;
      final sweepAngle = (pct / 100) * 2 * math.pi;

      final paint = Paint()
        ..color = colors[colorIdx % colors.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius - strokeWidth / 2),
        startAngle,
        sweepAngle,
        false,
        paint,
      );

      startAngle += sweepAngle;
      colorIdx++;
    });
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) => true;
}

extension _NumFormatting on num {
  String toLocaleString() {
    final formatter = NumberFormat('#,##,###');
    return formatter.format(this);
  }
}