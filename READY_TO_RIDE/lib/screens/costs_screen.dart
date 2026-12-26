import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/app_models.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';
import 'add_expense_screen.dart';
import 'add_fuel_screen.dart';
import 'add_maintenance_screen.dart';
import 'expense_detail_screen.dart';
import 'fuel_log_detail_screen.dart';
import 'monthly_summary_screen.dart';

class CostsScreen extends StatefulWidget {
  final int initialTab;
  final VoidCallback? onBack;

  const CostsScreen({super.key, this.initialTab = 0, this.onBack});

  @override
  State<CostsScreen> createState() => _CostsScreenState();
}

class _CostsScreenState extends State<CostsScreen> {
  late int _selectedTab;
  int _reportPeriodIndex = 0; // 0: Monthly, 1: Yearly
  String _maintenanceCategoryFilter = 'All';
  int _selectedYear = 2026;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    _selectedYear = DateTime.now().year;
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final activeBike = state.activeBike;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0C),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              widget.onBack?.call();
            }
          },
        ),
        title: const Text(
          'EXPENSES',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.8),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.analytics_outlined, color: Colors.white70),
            tooltip: 'Monthly Analytics',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MonthlySummaryScreen()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Top Tab Bar (5 Tabs: Overview, Fuel, Expenses, Maintenance, Reports)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: _buildTopTabBar(),
            ),

            // Active Bike Sub-banner
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF141416),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.two_wheeler, color: KtmTheme.orange, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${activeBike.model} ("${activeBike.nickname}")',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black45,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Text(
                            'ODO: ${activeBike.odometer} ${state.distanceUnit}',
                            style: const TextStyle(
                              color: Color(0xFF8E95A5),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Main Tab Content
            Expanded(
              child: IndexedStack(
                index: _selectedTab,
                children: [
                  _buildOverviewTab(state),
                  _buildFuelTab(state),
                  _buildExpensesTab(state),
                  _buildMaintenanceTab(state),
                  _buildReportsTab(state),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TOP HORIZONTAL TAB BAR (5 TABS)
  // ---------------------------------------------------------------------------
  Widget _buildTopTabBar() {
    final tabs = ['Overview', 'Fuel', 'Expenses', 'Maintenance', 'Reports'];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Container(
        height: 42,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: const Color(0xFF141416),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(tabs.length, (index) {
            final isSelected = _selectedTab == index;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: GestureDetector(
                onTap: () => setState(() => _selectedTab = index),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeInOut,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected ? KtmTheme.orange : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: isSelected
                        ? const [
                            BoxShadow(
                              color: Color(0x66FF6600),
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    tabs[index],
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                      color: isSelected ? Colors.white : const Color(0xFF8E95A5),
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. OVERVIEW TAB
  // ---------------------------------------------------------------------------
  Widget _buildOverviewTab(AppStateProvider state) {
    final fuelEntries = state.activeBikeFuelEntries;
    final expenseEntries = state.activeBikeExpenseEntries;
    final maintenanceEntries = state.activeBikeMaintenanceEntries;

    final hasData = fuelEntries.isNotEmpty || expenseEntries.isNotEmpty || maintenanceEntries.isNotEmpty;
    final monthlySpending = state.getMonthlyTotalSpending(state.selectedMonth);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Hero Card: Total Ownership Spending
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1F222C), Color(0xFF141416)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.35)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33FF6600),
                  blurRadius: 14,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'TOTAL OWNERSHIP SPENDING',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFB0B7C3),
                          letterSpacing: 0.8,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: KtmTheme.orange.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        DateFormat('MMM yyyy').format(state.selectedMonth),
                        style: TextStyle(
                          color: KtmTheme.orange,
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${state.currencySymbol} ${state.totalOwnershipSpending.round().toLocaleString()}',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'This Month: ${state.currencySymbol} ${monthlySpending.round().toLocaleString()}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF00E676),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 4-Pack Summary Metrics
          Row(
            children: [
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
                  'Other Expenses',
                  '${state.currencySymbol} ${state.totalOtherExpenses.round().toLocaleString()}',
                  Icons.receipt_long,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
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
                  'Maintenance',
                  '${state.currencySymbol} ${state.totalMaintenanceExpenses.round().toLocaleString()}',
                  Icons.build,
                  valueColor: const Color(0xFF4FC3F7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Quick Action Buttons
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddFuelScreen()),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('+ ADD FUEL', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: KtmTheme.orange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddExpenseScreen()),
                  ),
                  icon: Icon(Icons.receipt, size: 16, color: KtmTheme.orange),
                  label: const Text('+ ADD EXPENSE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Colors.white)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: KtmTheme.orange),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 6-Month Spending Trend Chart
          _buildSpendingTrendCard(state),
          const SizedBox(height: 20),

          // Recent Activities Section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'RECENT ACTIVITIES',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF8E95A5), letterSpacing: 0.8),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => setState(() => _selectedTab = 1),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: Text('View All', style: TextStyle(color: KtmTheme.orange, fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (!hasData)
            _buildEmptyStateCard(
              'No Expenses Logged Yet',
              'Tap + Add Fuel or + Add Expense to begin tracking your motorcycle expenses and fuel efficiency.',
              Icons.account_balance_wallet_outlined,
            )
          else ...[
            // Combined Recent Activity Items
            if (fuelEntries.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text('Recent Refills', style: TextStyle(color: Color(0xFF8E95A5), fontSize: 11, fontWeight: FontWeight.w700)),
              ),
              ...fuelEntries.take(2).map((e) => _buildFuelEntryCard(context, e)),
              const SizedBox(height: 10),
            ],
            if (maintenanceEntries.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text('Recent Maintenance', style: TextStyle(color: Color(0xFF8E95A5), fontSize: 11, fontWeight: FontWeight.w700)),
              ),
              ...maintenanceEntries.take(2).map((m) => _buildMaintenanceCard(context, state, m)),
              const SizedBox(height: 10),
            ],
            if (expenseEntries.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text('Recent Expenses', style: TextStyle(color: Color(0xFF8E95A5), fontSize: 11, fontWeight: FontWeight.w700)),
              ),
              ...expenseEntries.take(2).map((e) => _buildExpenseEntryCard(context, e)),
            ],
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. FUEL TAB
  // ---------------------------------------------------------------------------
  Widget _buildFuelTab(AppStateProvider state) {
    final fuelEntries = state.activeBikeFuelEntries;
    final selectedMonth = state.selectedMonth;
    final monthDisplay = DateFormat('MMMM yyyy').format(selectedMonth);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 4 Metric Tiles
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
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  'Monthly Usage',
                  '${state.getMonthlyFuelUsage(selectedMonth).toStringAsFixed(1)} L',
                  Icons.water_drop,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMetricTile(
                  'Total Filled',
                  '${state.totalFuelLitres.toStringAsFixed(1)} L',
                  Icons.opacity,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Month Selector Card
          InkWell(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MonthlySummaryScreen()),
            ),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF141416),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'This Month ($monthDisplay)',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.white),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${state.getMonthlyFuelUsage(selectedMonth).toStringAsFixed(1)} L • ${state.currencySymbol} ${state.getMonthlyFuelCost(selectedMonth).round().toLocaleString()}',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF8E95A5)),
                      ),
                    ],
                  ),
                  Icon(Icons.arrow_forward_ios, size: 14, color: KtmTheme.orange),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 6-Month Fuel Usage Bar Chart
          _buildFuelUsageBarChartCard(state),
          const SizedBox(height: 16),

          // Action + Recent Logs Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'RECENT FUEL LOGS',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF8E95A5), letterSpacing: 0.8),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddFuelScreen()),
                ),
                icon: const Icon(Icons.add, size: 14),
                label: const Text('+ Add Fuel', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: KtmTheme.orange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (fuelEntries.isEmpty)
            _buildEmptyStateCard(
              'No Fuel Logs Yet',
              'Record your first fuel fill-up to start computing genuine full-tank-to-full-tank mileage.',
              Icons.local_gas_station,
            )
          else
            ...fuelEntries.map((e) => _buildFuelEntryCard(context, e)),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. EXPENSES TAB
  // ---------------------------------------------------------------------------
  Widget _buildExpensesTab(AppStateProvider state) {
    final expenseEntries = state.activeBikeExpenseEntries;
    final breakdown = state.getExpenseCategoryBreakdown(state.selectedMonth);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 3 Metric Tiles
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  'Total Expenses',
                  '${state.currencySymbol} ${state.totalOtherExpenses.round().toLocaleString()}',
                  Icons.receipt_long,
                  valueColor: KtmTheme.orange,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMetricTile(
                  'This Month',
                  '${state.currencySymbol} ${state.getMonthlyOtherExpenses(state.selectedMonth).round().toLocaleString()}',
                  Icons.calendar_today,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Category Breakdown Card
          _buildExpenseCategoryBreakdownCard(breakdown, currencySymbol: state.currencySymbol),
          const SizedBox(height: 16),

          // Header + Add Action
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'RECENT EXPENSES',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF8E95A5), letterSpacing: 0.8),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddExpenseScreen()),
                ),
                icon: const Icon(Icons.add, size: 14),
                label: const Text('+ Add Expense', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: KtmTheme.orange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (expenseEntries.isEmpty)
            _buildEmptyStateCard(
              'No Expenses Logged',
              'Track regular service, engine oil, chain maintenance, insurance, and accessories.',
              Icons.receipt_long,
            )
          else
            ...expenseEntries.map((e) => _buildExpenseEntryCard(context, e)),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. MAINTENANCE TAB
  // ---------------------------------------------------------------------------
  Widget _buildMaintenanceTab(AppStateProvider state) {
    var list = state.activeBikeMaintenanceEntries;

    if (_maintenanceCategoryFilter != 'All') {
      list = list.where((m) => m.maintenanceType.toLowerCase().contains(_maintenanceCategoryFilter.toLowerCase())).toList();
    }

    final categories = [
      'All',
      'Engine Oil',
      'Oil Filter',
      'Air Filter',
      'Chain',
      'Brake Pads',
      'Tyre',
      'General Service',
      'Repairs',
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 3 Metric Tiles
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  'Maintenance Cost',
                  '${state.currencySymbol} ${state.totalMaintenanceExpenses.round().toLocaleString()}',
                  Icons.build,
                  valueColor: KtmTheme.orange,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMetricTile(
                  'Services Logged',
                  '${state.activeBikeMaintenanceEntries.length}',
                  Icons.history_edu,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Add Maintenance Banner Button
          InkWell(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AddMaintenanceScreen()),
            ),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF20232E), Color(0xFF141416)],
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: KtmTheme.orange.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.build_circle, color: KtmTheme.orange, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Add Maintenance Record', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                        Text('Log oil change, filter replacement, chain lube or service', style: TextStyle(color: Color(0xFF8E95A5), fontSize: 10)),
                      ],
                    ),
                  ),
                  Icon(Icons.add_circle, color: KtmTheme.orange, size: 24),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Category Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: categories.map((cat) {
                final isSelected = _maintenanceCategoryFilter == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: Text(cat),
                    selected: isSelected,
                    onSelected: (val) {
                      setState(() => _maintenanceCategoryFilter = cat);
                    },
                    selectedColor: KtmTheme.orange,
                    backgroundColor: const Color(0xFF141416),
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.white : const Color(0xFF8E95A5),
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 11,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: isSelected ? KtmTheme.orange : Colors.white10)),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),

          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'MAINTENANCE HISTORY (${list.length})',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF8E95A5), letterSpacing: 0.8),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (list.isEmpty)
            _buildEmptyStateCard(
              'No Maintenance Records',
              _maintenanceCategoryFilter == 'All'
                  ? 'No maintenance logs found. Tap above to log your motorcycle services and oil changes.'
                  : 'No maintenance records found for "$_maintenanceCategoryFilter".',
              Icons.build,
            )
          else
            ...list.map((m) => _buildMaintenanceCard(context, state, m)),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 5. REPORTS TAB
  // ---------------------------------------------------------------------------
  Widget _buildReportsTab(AppStateProvider state) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Period Switcher: Monthly vs Yearly
          Container(
            height: 38,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFF141416),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _reportPeriodIndex = 0),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _reportPeriodIndex == 0 ? KtmTheme.orange : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Monthly Analytics',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: _reportPeriodIndex == 0 ? FontWeight.w900 : FontWeight.w600,
                          color: _reportPeriodIndex == 0 ? Colors.white : const Color(0xFF8E95A5),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _reportPeriodIndex = 1),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _reportPeriodIndex == 1 ? KtmTheme.orange : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Yearly Analytics',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: _reportPeriodIndex == 1 ? FontWeight.w900 : FontWeight.w600,
                          color: _reportPeriodIndex == 1 ? Colors.white : const Color(0xFF8E95A5),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (_reportPeriodIndex == 0)
            _buildMonthlyReportView(state)
          else
            _buildYearlyReportView(state),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // Monthly Report Sub-view
  Widget _buildMonthlyReportView(AppStateProvider state) {
    final selectedMonth = state.selectedMonth;
    final fuelCost = state.getMonthlyFuelCost(selectedMonth);
    final maintCost = state.getMonthlyMaintenanceExpenses(selectedMonth);
    final otherCost = state.getMonthlyGeneralExpenses(selectedMonth);
    final total = fuelCost + maintCost + otherCost;
    final fuelUsage = state.getMonthlyFuelUsage(selectedMonth);
    final mileage = state.getMonthlyMileage(selectedMonth);
    final breakdown = state.getExpenseCategoryBreakdown(selectedMonth);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Month Selector Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left, color: Colors.white70),
                onPressed: () {
                  final prev = DateTime(selectedMonth.year, selectedMonth.month - 1);
                  state.setSelectedMonth(prev);
                },
              ),
              Text(
                DateFormat('MMMM yyyy').format(selectedMonth),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Colors.white),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right, color: Colors.white70),
                onPressed: () {
                  final next = DateTime(selectedMonth.year, selectedMonth.month + 1);
                  state.setSelectedMonth(next);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Monthly Summary 4-pack
        Row(
          children: [
            Expanded(
              child: _buildMetricTile(
                'Total Spending',
                '${state.currencySymbol} ${total.round().toLocaleString()}',
                Icons.account_balance_wallet,
                valueColor: KtmTheme.orange,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricTile(
                'Fuel Cost',
                '${state.currencySymbol} ${fuelCost.round().toLocaleString()}',
                Icons.local_gas_station,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildMetricTile(
                'Maintenance',
                '${state.currencySymbol} ${maintCost.round().toLocaleString()}',
                Icons.build,
                valueColor: const Color(0xFF4FC3F7),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricTile(
                'Other Expenses',
                '${state.currencySymbol} ${otherCost.round().toLocaleString()}',
                Icons.receipt_long,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Efficiency & Usage Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Column(
                children: [
                  const Text('Fuel Used', style: TextStyle(color: Color(0xFF8E95A5), fontSize: 11)),
                  const SizedBox(height: 4),
                  Text(
                    '${fuelUsage.toStringAsFixed(1)} L',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                ],
              ),
              Container(height: 30, width: 1, color: Colors.white10),
              Column(
                children: [
                  const Text('Interval Mileage', style: TextStyle(color: Color(0xFF8E95A5), fontSize: 11)),
                  const SizedBox(height: 4),
                  Text(
                    mileage != null ? '$mileage km/L' : 'Pending',
                    style: TextStyle(
                      color: mileage != null ? KtmTheme.success : Colors.white70,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Fuel Usage Trends Bar Chart
        _buildFuelUsageBarChartCard(state),
        const SizedBox(height: 16),

        // Expense Category Breakdown
        _buildExpenseCategoryBreakdownCard(breakdown, currencySymbol: state.currencySymbol),
      ],
    );
  }

  // Yearly Report Sub-view
  Widget _buildYearlyReportView(AppStateProvider state) {
    final yearlyFuelCost = state.getYearlyFuelCost(_selectedYear);
    final yearlyFuelLitres = state.getYearlyFuelLitres(_selectedYear);
    final yearlyMaintCost = state.getYearlyMaintenanceCost(_selectedYear);
    final yearlyGeneralExpenses = state.getYearlyGeneralExpenses(_selectedYear);
    final yearlyTotal = state.getYearlyTotalSpending(_selectedYear);
    final yearlyMonthlyBars = state.getYearlyMonthlySpendingBarData(_selectedYear);
    final yearlyBreakdown = state.getExpenseCategoryBreakdown(null, _selectedYear);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Year Selector Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left, color: Colors.white70),
                onPressed: () => setState(() => _selectedYear--),
              ),
              Text(
                'Year $_selectedYear',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Colors.white),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right, color: Colors.white70),
                onPressed: () => setState(() => _selectedYear++),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Yearly Summary 4-pack
        Row(
          children: [
            Expanded(
              child: _buildMetricTile(
                'Yearly Spending',
                '${state.currencySymbol} ${yearlyTotal.round().toLocaleString()}',
                Icons.account_balance_wallet,
                valueColor: KtmTheme.orange,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricTile(
                'Yearly Fuel',
                '${state.currencySymbol} ${yearlyFuelCost.round().toLocaleString()} (${yearlyFuelLitres.toStringAsFixed(0)}L)',
                Icons.local_gas_station,
                valueColor: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildMetricTile(
                'Maintenance',
                '${state.currencySymbol} ${yearlyMaintCost.round().toLocaleString()}',
                Icons.build,
                valueColor: const Color(0xFF4FC3F7),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricTile(
                'Other Expenses',
                '${state.currencySymbol} ${yearlyGeneralExpenses.round().toLocaleString()}',
                Icons.receipt_long,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 12-Month Yearly Spending Breakdown Card
        Container(
          width: double.infinity,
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
                'MONTHLY SPENDING DISTRIBUTION (12 MONTHS)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF8E95A5),
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 130,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: yearlyMonthlyBars.map((item) {
                    final ratio = (item['ratio'] as num).toDouble();
                    final month = item['month'].toString().substring(0, 1);
                    final total = (item['total'] as num).toDouble();

                    return Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (total > 0)
                            Text(
                              '${state.currencySymbol}${(total / 1000).toStringAsFixed(0)}k',
                              style: const TextStyle(color: Color(0xFF8E95A5), fontSize: 7, fontWeight: FontWeight.bold),
                            ),
                          const SizedBox(height: 3),
                          Container(
                            height: math.max(4.0, ratio * 85),
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: total > 0 ? KtmTheme.orange : Colors.white10,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            month,
                            style: const TextStyle(color: Color(0xFF8E95A5), fontSize: 9, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Yearly Category Breakdown
        _buildExpenseCategoryBreakdownCard(yearlyBreakdown, currencySymbol: state.currencySymbol),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // HELPER CARDS & WIDGETS
  // ---------------------------------------------------------------------------
  Widget _buildMetricTile(String label, String value, IconData icon, {Color valueColor = Colors.white}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFF8E95A5), size: 14),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 10, color: Color(0xFF8E95A5), fontWeight: FontWeight.w700),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: valueColor, letterSpacing: 0.3),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyStateCard(String title, String description, IconData icon) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Icon(icon, size: 36, color: const Color(0xFF6B7280)),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(height: 4),
          Text(
            description,
            style: const TextStyle(color: Color(0xFF8E95A5), fontSize: 11, height: 1.4),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildFuelUsageBarChartCard(AppStateProvider state) {
    final barData = state.getMonthlyFuelUsageBarData();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'FUEL USAGE TRENDS (LITRES)',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF8E95A5), letterSpacing: 0.6),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 110,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: barData.map((item) {
                final ratio = (item['ratio'] as num).toDouble();
                final month = item['month'] as String;
                final label = item['label'] as String;

                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(color: Color(0xFF8E95A5), fontSize: 9, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: math.max(6.0, ratio * 70),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: KtmTheme.orange,
                          borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        month,
                        style: const TextStyle(color: Color(0xFF8E95A5), fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpendingTrendCard(AppStateProvider state) {
    final trendData = state.getMonthlySpendingTrendBarData();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '6-MONTH SPENDING TREND (${state.currencySymbol})',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF8E95A5), letterSpacing: 0.6),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 110,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: trendData.map((item) {
                final ratio = (item['ratio'] as num).toDouble();
                final month = item['month'] as String;
                final label = item['label'] as String;

                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(color: Color(0xFF8E95A5), fontSize: 8, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: math.max(6.0, ratio * 70),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [KtmTheme.orange, Color(0xFFFF9100)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        month,
                        style: const TextStyle(color: Color(0xFF8E95A5), fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpenseCategoryBreakdownCard(
    Map<String, Map<String, dynamic>> breakdown, {
    String currencySymbol = '₹',
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'EXPENSE BREAKDOWN BY CATEGORY',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF8E95A5), letterSpacing: 0.6),
          ),
          const SizedBox(height: 12),
          if (breakdown.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No expenses logged for this period.',
                style: TextStyle(color: Color(0xFF8E95A5), fontSize: 12),
              ),
            )
          else
            ...breakdown.entries.map((entry) {
              final cat = entry.key;
              final amt = (entry.value['amount'] as num).toDouble();
              final pct = (entry.value['percentage'] as num).toInt();

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(cat, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                        Text('$currencySymbol ${amt.round().toLocaleString()} ($pct%)', style: TextStyle(color: KtmTheme.orange, fontSize: 12, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (pct / 100).clamp(0.02, 1.0),
                        backgroundColor: Colors.white10,
                        valueColor: AlwaysStoppedAnimation<Color>(KtmTheme.orange),
                        minHeight: 4,
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildFuelEntryCard(BuildContext context, FuelEntry entry) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: ListTile(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => FuelLogDetailScreen(entryId: entry.id)),
        ),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: KtmTheme.orange.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(Icons.local_gas_station, color: KtmTheme.orange, size: 20),
        ),
        title: Row(
          children: [
            Text(
              '${entry.quantityLitres.toStringAsFixed(1)} L',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: entry.isFullTank ? Colors.green.withValues(alpha: 0.2) : Colors.amber.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                entry.isFullTank ? 'FULL TANK' : 'PARTIAL',
                style: TextStyle(
                  color: entry.isFullTank ? Colors.greenAccent : Colors.amberAccent,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        subtitle: Text(
          '${entry.date} • ${entry.odometerKm} km • ${entry.stationName.isNotEmpty ? entry.stationName : "Fuel Refill"}',
          style: const TextStyle(color: Color(0xFF8E95A5), fontSize: 11),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${context.read<AppStateProvider>().currencySymbol} ${entry.totalAmount.round().toLocaleString()}',
              style: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.w900, fontSize: 14),
            ),
            if (entry.calculatedMileage != null)
              Text(
                '${entry.calculatedMileage} km/L',
                style: const TextStyle(color: KtmTheme.success, fontSize: 11, fontWeight: FontWeight.bold),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpenseEntryCard(BuildContext context, ExpenseEntry entry) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: ListTile(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ExpenseDetailScreen(entryId: entry.id)),
        ),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.receipt_long, color: Colors.white70, size: 20),
        ),
        title: Text(
          entry.category,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
        ),
        subtitle: Text(
          '${entry.date} • ${entry.odometerKm} km • ${entry.vendor.isNotEmpty ? entry.vendor : "Expense"}',
          style: const TextStyle(color: Color(0xFF8E95A5), fontSize: 11),
        ),
        trailing: Text(
          '${context.read<AppStateProvider>().currencySymbol} ${entry.amount.round().toLocaleString()}',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14),
        ),
      ),
    );
  }

  Widget _buildMaintenanceCard(BuildContext context, AppStateProvider state, MaintenanceEntry m) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF4FC3F7).withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.build, color: Color(0xFF4FC3F7), size: 20),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                m.maintenanceType,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (m.nextServiceOdo != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.purpleAccent.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Next: ${m.nextServiceOdo} km',
                  style: const TextStyle(color: Colors.purpleAccent, fontSize: 9, fontWeight: FontWeight.bold),
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              '${m.dateStr} • ${m.odometerKm} km • ${m.serviceCenter.isNotEmpty ? m.serviceCenter : "Service"}',
              style: const TextStyle(color: Color(0xFF8E95A5), fontSize: 11),
            ),
            if (m.description.isNotEmpty)
              Text(
                m.description,
                style: const TextStyle(color: Colors.white70, fontSize: 10),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${state.currencySymbol} ${m.amount.round().toLocaleString()}',
              style: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.w900, fontSize: 14),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: Colors.white60, size: 18),
              color: const Color(0xFF1E222D),
              onSelected: (action) async {
                if (action == 'edit') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => AddMaintenanceScreen(existingEntry: m)),
                  );
                } else if (action == 'delete') {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: const Color(0xFF141416),
                      title: const Text('Delete Record', style: TextStyle(color: Colors.white)),
                      content: const Text('Are you sure you want to remove this maintenance entry?', style: TextStyle(color: Colors.white70)),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Delete', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true) {
                    await state.deleteMaintenanceEntry(m.id);
                  }
                }
              },
              itemBuilder: (ctx) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit', style: TextStyle(color: Colors.white))),
                const PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.redAccent))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

extension NumberFormatting on int {
  String toLocaleString() {
    return toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
  }
}