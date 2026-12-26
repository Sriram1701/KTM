import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_card.dart';
import 'add_fuel_screen.dart';
import 'add_maintenance_screen.dart';
import 'costs_screen.dart';

class UtilitiesScreen extends StatefulWidget {
  final int initialTab;
  const UtilitiesScreen({super.key, this.initialTab = 0});

  @override
  State<UtilitiesScreen> createState() => _UtilitiesScreenState();
}

class _UtilitiesScreenState extends State<UtilitiesScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Tire Pressure State
  String _ridingMode = 'Solo'; // 'Solo' | 'With Pillion' | 'Track / Wet'

  // Unit Converter State
  String _converterType = 'Speed'; // 'Speed' | 'Pressure' | 'Distance' | 'Temp'
  final TextEditingController _convertInputController = TextEditingController(text: '100');
  String _convertedOutput = '62.14 mph';

  // T-CLOCS Checklist State
  final Map<String, bool> _tclocs = {
    'Tires & Wheels (Tread, Pressure)': false,
    'Controls (Levers, Throttle, Cables)': false,
    'Lights & Electric (Headlight, Indicators, Brake)': false,
    'Oil & Fluids (Engine Oil, Coolant, Brake Fluid)': false,
    'Chassis & Chain (Chain Slack, Suspension, Fasteners)': false,
    'Stands (Side stand spring & kill switch)': false,
  };

  // Emergency Strobe State
  bool _isStrobeActive = false;
  Timer? _strobeTimer;
  Color _strobeColor = Colors.red;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this, initialIndex: widget.initialTab);
    _calculateConversion();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _convertInputController.dispose();
    _strobeTimer?.cancel();
    super.dispose();
  }

  void _calculateConversion() {
    final val = double.tryParse(_convertInputController.text.trim()) ?? 0.0;
    setState(() {
      switch (_converterType) {
        case 'Speed':
          final mph = val * 0.621371;
          final kmh = val / 0.621371;
          _convertedOutput = '$val km/h = ${mph.toStringAsFixed(2)} mph\n($val mph = ${kmh.toStringAsFixed(2)} km/h)';
          break;
        case 'Pressure':
          final bar = val * 0.0689476;
          final psi = val / 0.0689476;
          _convertedOutput = '$val PSI = ${bar.toStringAsFixed(2)} bar\n($val bar = ${psi.toStringAsFixed(1)} PSI)';
          break;
        case 'Distance':
          final mi = val * 0.621371;
          final km = val / 0.621371;
          _convertedOutput = '$val km = ${mi.toStringAsFixed(2)} miles\n($val miles = ${km.toStringAsFixed(2)} km)';
          break;
        case 'Temp':
          final f = (val * 9 / 5) + 32;
          final c = (val - 32) * 5 / 9;
          _convertedOutput = '$val°C = ${f.toStringAsFixed(1)}°F\n($val°F = ${c.toStringAsFixed(1)}°C)';
          break;
      }
    });
  }

  void _toggleStrobe() {
    setState(() {
      _isStrobeActive = !_isStrobeActive;
    });

    if (_isStrobeActive) {
      _strobeTimer?.cancel();
      _strobeTimer = Timer.periodic(const Duration(milliseconds: 300), (timer) {
        if (!mounted) return;
        setState(() {
          _strobeColor = _strobeColor == Colors.red ? Colors.amberAccent : Colors.red;
        });
      });
    } else {
      _strobeTimer?.cancel();
    }
  }

  Future<void> _makeEmergencyCall(String phoneNumber) async {
    final uri = Uri.parse('tel:$phoneNumber');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not launch phone dialer for $phoneNumber')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text('RIDER UTILITIES'),
        backgroundColor: KtmTheme.background,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: KtmTheme.orange,
          labelColor: KtmTheme.orange,
          unselectedLabelColor: KtmTheme.textSecondary,
          isScrollable: true,
          tabs: const [
            Tab(text: 'RIDER TOOLS'),
            Tab(text: 'MAINTENANCE'),
            Tab(text: 'FUEL & MILEAGE'),
            Tab(text: 'EMERGENCY SOS'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildRiderToolsTab(state),
          _buildMaintenanceTab(state),
          _buildFuelTab(state),
          _buildSosTab(state),
        ],
      ),
    );
  }

  // ============================================================================
  // TAB 0: RIDER TOOLS & CALCULATORS
  // ============================================================================
  Widget _buildRiderToolsTab(AppStateProvider state) {
    int frontPsi = 29;
    int rearPsi = 32;

    if (_ridingMode == 'With Pillion') {
      frontPsi = 29;
      rearPsi = 34;
    } else if (_ridingMode == 'Track / Wet') {
      frontPsi = 28;
      rearPsi = 30;
    }

    final allChecked = _tclocs.values.every((v) => v);

    return ListView(
      key: const Key('rider_tools_list_view'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      children: [
        // 1. TIRE PRESSURE CALCULATOR
        const Text(
          'KTM TIRE PRESSURE SPECIFICATION',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1),
        ),
        const SizedBox(height: 8),
        KtmCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(Icons.tire_repair, color: KtmTheme.orange, size: 20),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Cold Tire Target Pressure',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: KtmTheme.orange.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      state.activeBike.displayModel,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: KtmTheme.orange),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Mode chips
              Wrap(
                spacing: 8,
                children: ['Solo', 'With Pillion', 'Track / Wet'].map((m) {
                  final isSel = _ridingMode == m;
                  return ChoiceChip(
                    label: Text(m, style: TextStyle(fontSize: 11, color: isSel ? Colors.white : Colors.white70)),
                    selected: isSel,
                    selectedColor: KtmTheme.orange,
                    backgroundColor: const Color(0xFF1B1E28),
                    onSelected: (val) {
                      if (val) setState(() => _ridingMode = m);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),

              // Pressure display cards
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F1118),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('FRONT TIRE', style: TextStyle(fontSize: 10, color: KtmTheme.textSecondary, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text('$frontPsi PSI', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
                          const SizedBox(height: 2),
                          Text('${(frontPsi * 0.0689476).toStringAsFixed(2)} bar', style: const TextStyle(fontSize: 10, color: Colors.white54)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F1118),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('REAR TIRE', style: TextStyle(fontSize: 10, color: KtmTheme.textSecondary, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text('$rearPsi PSI', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: KtmTheme.orange)),
                          const SizedBox(height: 2),
                          Text('${(rearPsi * 0.0689476).toStringAsFixed(2)} bar', style: const TextStyle(fontSize: 10, color: Colors.white54)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                '• Measure when tires are cold before riding.\n• If tires are warm after riding, expect reading to be +2 to +4 PSI higher due to heat expansion.',
                style: TextStyle(fontSize: 10, color: Colors.white54, height: 1.3),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // 2. RIDER UNIT CONVERTER
        const Text(
          'MOTORCYCLE UNIT CONVERTER',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1),
        ),
        const SizedBox(height: 8),
        KtmCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: ['Speed', 'Pressure', 'Distance', 'Temp'].map((type) {
                  final isSel = _converterType == type;
                  return ChoiceChip(
                    label: Text(type, style: TextStyle(fontSize: 11, color: isSel ? Colors.white : Colors.white70)),
                    selected: isSel,
                    selectedColor: KtmTheme.orange,
                    backgroundColor: const Color(0xFF1B1E28),
                    onSelected: (val) {
                      if (val) {
                        setState(() => _converterType = type);
                        _calculateConversion();
                      }
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _convertInputController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                      decoration: InputDecoration(
                        labelText: 'Input Value',
                        labelStyle: const TextStyle(fontSize: 11, color: Colors.white54),
                        filled: true,
                        fillColor: const Color(0xFF0F1118),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: KtmTheme.orange),
                        ),
                      ),
                      onChanged: (_) => _calculateConversion(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F1118),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Text(
                        _convertedOutput,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white, height: 1.3),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // 3. PRE-RIDE T-CLOCS CHECKLIST
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text(
                'PRE-RIDE T-CLOCS CHECKLIST',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () {
                setState(() {
                  for (final k in _tclocs.keys) {
                    _tclocs[k] = false;
                  }
                });
              },
              child: const Text('RESET', style: TextStyle(fontSize: 10, color: KtmTheme.textSecondary)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        KtmCard(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Column(
            children: [
              ..._tclocs.keys.map((key) {
                final isDone = _tclocs[key]!;
                return CheckboxListTile(
                  value: isDone,
                  dense: true,
                  activeColor: KtmTheme.orange,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    key,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDone ? Colors.white54 : Colors.white,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  onChanged: (val) {
                    setState(() => _tclocs[key] = val ?? false);
                  },
                );
              }),
              if (allChecked)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.green, width: 0.8),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.check_circle, color: Colors.greenAccent, size: 18),
                      SizedBox(width: 8),
                      Text(
                        'Motorcycle is ready to ride! Safe travels.',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.greenAccent),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  // ============================================================================
  // TAB 1: MAINTENANCE & SERVICE REMINDERS
  // ============================================================================
  Widget _buildMaintenanceTab(AppStateProvider state) {
    return ListView(
      key: const Key('maintenance_list_view'),
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text(
                'BIKE SERVICE REMINDERS',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 14),
              label: const Text('ADD LOG', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              style: TextButton.styleFrom(foregroundColor: KtmTheme.orange),
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AddMaintenanceScreen()));
              },
            ),
          ],
        ),
        const SizedBox(height: 8),

        if (state.serviceReminders.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: KtmTheme.card, borderRadius: BorderRadius.circular(12)),
            child: const Center(
              child: Text('No active service reminders. Add a log or ride to trigger intervals.', style: TextStyle(fontSize: 12, color: Colors.white54)),
            ),
          )
        else
          ...state.serviceReminders.map((item) {
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: item.urgent ? const Color(0x1FFF3B30) : KtmTheme.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: item.urgent ? const Color(0x66FF3B30) : KtmTheme.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        item.status,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: item.urgent ? KtmTheme.danger : KtmTheme.orange,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: item.percentage.clamp(0.0, 1.0),
                    backgroundColor: Colors.white10,
                    color: item.urgent ? KtmTheme.danger : KtmTheme.orange,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Due at ${item.dueOdometer} km',
                        style: const TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          state.resetServiceReminder(item.id);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Marked "${item.title}" completed!')),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        ),
                        child: const Text('Mark Done', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),

        const SizedBox(height: 14),
        Center(
          child: TextButton.icon(
            icon: const Icon(Icons.receipt_long, size: 16),
            label: const Text('VIEW FULL EXPENSES & MAINTENANCE HISTORY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
            style: TextButton.styleFrom(foregroundColor: Colors.white70),
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const CostsScreen(initialTab: 3)));
            },
          ),
        ),
      ],
    );
  }

  // ============================================================================
  // TAB 2: FUEL & MILEAGE
  // ============================================================================
  Widget _buildFuelTab(AppStateProvider state) {
    // Calculate actual average fuel economy from fuel entries
    String economyDisplay = 'No Logs';
    if (state.fuelEntries.isNotEmpty) {
      double sumMileage = 0.0;
      int countWithMileage = 0;
      for (final e in state.fuelEntries) {
        if (e.mileage > 0) {
          sumMileage += e.mileage;
          countWithMileage++;
        }
      }
      if (countWithMileage > 0) {
        economyDisplay = '${(sumMileage / countWithMileage).toStringAsFixed(1)} km/L';
      } else {
        economyDisplay = 'Calculating...';
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Mileage Header Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0x33FF6600), Color(0xFF14161C)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: KtmTheme.borderOrange),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ESTIMATED ECONOMY',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: KtmTheme.textSecondary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      economyDisplay,
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${state.fuelEntries.length} logged fuel fill-ups',
                      style: const TextStyle(fontSize: 10, color: Colors.white54),
                    ),
                  ],
                ),
                Icon(Icons.local_gas_station, size: 40, color: KtmTheme.orange),
              ],
            ),
          ),
          const SizedBox(height: 16),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'RECENT FUEL ENTRIES',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                icon: const Icon(Icons.add, size: 14),
                label: const Text('ADD FUEL LOG', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                style: TextButton.styleFrom(foregroundColor: KtmTheme.orange),
                onPressed: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const AddFuelScreen()));
                },
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (state.fuelEntries.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: KtmTheme.card, borderRadius: BorderRadius.circular(12)),
              child: const Center(
                child: Text('No fuel logs yet. Tap "ADD FUEL LOG" to start tracking consumption.', style: TextStyle(fontSize: 12, color: Colors.white54), textAlign: TextAlign.center),
              ),
            )
          else
            ...state.fuelEntries.take(8).map((e) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: KtmTheme.card,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${e.litres} Litres • ₹${e.cost}', style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white), overflow: TextOverflow.ellipsis),
                        Text('${e.date} at ${e.odometer} km', style: const TextStyle(fontSize: 10, color: KtmTheme.textSecondary), overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    e.mileage > 0 ? '${e.mileage.toStringAsFixed(1)} km/L' : 'Initial Fill',
                    style: TextStyle(fontWeight: FontWeight.w800, color: e.mileage > 0 ? KtmTheme.success : Colors.white54),
                  ),
                ],
              ),
            )),

          const SizedBox(height: 14),
          Center(
            child: TextButton.icon(
              icon: const Icon(Icons.analytics_outlined, size: 16),
              label: const Text('VIEW ALL FUEL ANALYTICS & LOGS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              style: TextButton.styleFrom(foregroundColor: Colors.white70),
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const CostsScreen(initialTab: 1)));
              },
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================================
  // TAB 3: EMERGENCY & SOS
  // ============================================================================
  Widget _buildSosTab(AppStateProvider state) {
    final lat = state.currentLatitude;
    final lon = state.currentLongitude;
    final String coordText = (lat != null && lon != null && lat != 0.0 && lon != 0.0)
        ? '${lat.toStringAsFixed(4)}° N, ${lon.toStringAsFixed(4)}° E'
        : 'Acquiring GPS fix...';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0x26FF3B30),
              border: Border.all(color: KtmTheme.danger, width: 2),
            ),
            child: const Icon(Icons.warning_amber_rounded, size: 54, color: KtmTheme.danger),
          ),
          const SizedBox(height: 14),
          const Text(
            'EMERGENCY SOS & ROADSIDE SAFETY',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'Current GPS Position: $coordText',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: KtmTheme.textSecondary),
          ),
          const SizedBox(height: 20),

          // SOS Countdown / Trigger
          if (state.isSosActive) ...[
            Text(
              'DISPATCHING IN ${state.sosCountdown}s',
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: KtmTheme.danger),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: () => state.cancelEmergencySos(),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
              child: const Text('I AM OKAY • CANCEL'),
            ),
          ] else ...[
            ElevatedButton.icon(
              onPressed: () => state.triggerEmergencySos(),
              icon: const Icon(Icons.sos),
              label: const Text('TRIGGER EMERGENCY SOS'),
              style: ElevatedButton.styleFrom(
                backgroundColor: KtmTheme.danger,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              ),
            ),
          ],
          const SizedBox(height: 24),
          const Divider(color: Colors.white12),
          const SizedBox(height: 16),

          // EMERGENCY DISTRESS STROBE
          KtmCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Row(
                        children: [
                          Icon(Icons.flash_on, color: Colors.amber, size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Roadside Distress Beacon',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isStrobeActive ? Colors.red : const Color(0xFF1B1E28),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      ),
                      onPressed: _toggleStrobe,
                      child: Text(_isStrobeActive ? 'STOP BEACON' : 'ACTIVATE'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Flashes high-visibility amber & red safety beacon to alert approaching traffic during nighttime roadside stops.',
                  style: TextStyle(fontSize: 11, color: Colors.white60),
                ),
                if (_isStrobeActive) ...[
                  const SizedBox(height: 12),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    height: 50,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: _strobeColor,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(color: _strobeColor.withValues(alpha: 0.6), blurRadius: 16, spreadRadius: 4),
                      ],
                    ),
                    child: const Center(
                      child: Text(
                        'DISTRESS BEACON ACTIVE',
                        style: TextStyle(fontWeight: FontWeight.w900, color: Colors.black, fontSize: 13, letterSpacing: 1),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // QUICK EMERGENCY DIAL BUTTONS
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.call, size: 16),
                  label: const Text('DIAL 112', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  onPressed: () => _makeEmergencyCall('112'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: KtmTheme.orange,
                    side: BorderSide(color: KtmTheme.orange),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.local_hospital, size: 16),
                  label: const Text('DIAL 108 AMBULANCE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                  onPressed: () => _makeEmergencyCall('108'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
