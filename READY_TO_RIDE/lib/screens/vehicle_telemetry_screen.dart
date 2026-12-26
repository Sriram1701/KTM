import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/vehicle_telemetry_model.dart';
import '../providers/app_state.dart';
import '../services/bluetooth_service.dart';
import '../services/vehicle_telemetry_service.dart';
import '../theme/ktm_theme.dart';

/// Isolated Experimental Vehicle Telemetry Prototype Screen
class VehicleTelemetryScreen extends StatefulWidget {
  const VehicleTelemetryScreen({super.key});

  @override
  State<VehicleTelemetryScreen> createState() => _VehicleTelemetryScreenState();
}

class _VehicleTelemetryScreenState extends State<VehicleTelemetryScreen> {
  final VehicleTelemetryService _telemetryService = VehicleTelemetryService.instance;
  final Set<String> _expandedParamNotes = {};

  @override
  void initState() {
    super.initState();
    _telemetryService.addListener(_onServiceUpdate);

    // Initial inspection on mount
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final btManager = context.read<KtmBluetoothManager>();
        final appState = context.read<AppStateProvider>();
        _telemetryService.inspectConnectedBluetooth(btManager, appState);
      }
    });
  }

  @override
  void dispose() {
    _telemetryService.removeListener(_onServiceUpdate);
    super.dispose();
  }

  void _onServiceUpdate() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final btManager = context.watch<KtmBluetoothManager>();
    final appState = context.watch<AppStateProvider>();
    final model = _telemetryService.selectedModel;
    final isDemo = _telemetryService.isDemoMode;
    final isInspecting = _telemetryService.isInspecting;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text(
          'Vehicle Telemetry – Experimental',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.8,
          ),
        ),
        backgroundColor: KtmTheme.background,
        elevation: 0,
        actions: [
          IconButton(
            icon: isInspecting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.refresh_rounded),
            tooltip: 'Inspect Bluetooth Telemetry',
            onPressed: isInspecting
                ? null
                : () => _telemetryService.inspectConnectedBluetooth(btManager, appState),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          // 1. Experimental Read-Only Safety Disclaimer
          _buildSafetyDisclaimerCard(),
          const SizedBox(height: 14),

          // 2. Target Motorcycle Model Selector
          _buildModelSelectorSection(model),
          const SizedBox(height: 14),

          // 3. Bluetooth Connection & Hardware Interface Status
          _buildBluetoothInterfaceCard(btManager),
          const SizedBox(height: 14),

          // 4. Live vs Demo Mode Toggle Control
          _buildModeToggleBanner(isDemo),
          const SizedBox(height: 16),

          // 5. Seven Telemetry Parameter Cards
          _buildTelemetrySectionHeader(),
          const SizedBox(height: 10),
          ..._telemetryService.parameters.map((param) => _buildTelemetryCard(param)),
          const SizedBox(height: 16),

          // 6. Motorcycle Model Compatibility Comparison Matrix
          _buildCompatibilityMatrixCard(),
          const SizedBox(height: 16),

          // 7. Additional Hardware & Diagnostic Port Architecture Breakdown
          _buildHardwareRequirementsCard(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSafetyDisclaimerCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0x1FFF6600),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: KtmTheme.borderOrange),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.science_rounded, color: KtmTheme.orange, size: 22),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'READ-ONLY EXPERIMENTAL PROTOTYPE',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'This prototype investigates Bluetooth GATT vehicle telemetry capabilities. It operates in strict read-only mode and cannot alter motorcycle settings, ECU firmware, or instrument cluster configurations. No production dashboard data is modified.',
                  style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModelSelectorSection(KtmMotorcycleModel currentModel) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.two_wheeler_rounded, size: 18, color: KtmTheme.orange),
              const SizedBox(width: 8),
              const Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'TARGET MOTORCYCLE MODEL PROFILE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: KtmMotorcycleModel.values.map((model) {
                final isSelected = model == currentModel;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      model.displayName,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                        color: isSelected ? Colors.white : Colors.white70,
                      ),
                    ),
                    selected: isSelected,
                    selectedColor: KtmTheme.orange,
                    backgroundColor: const Color(0xFF1E212D),
                    side: BorderSide(
                      color: isSelected ? KtmTheme.orange : Colors.white12,
                    ),
                    onSelected: (_) => _telemetryService.selectModel(model),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF0F1118),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('Cluster Hardware: ', style: TextStyle(fontSize: 11, color: Colors.white54)),
                    Expanded(
                      child: Text(
                        currentModel.clusterType,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  currentModel.bleCapabilitySummary,
                  style: const TextStyle(fontSize: 10.5, color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBluetoothInterfaceCard(KtmBluetoothManager btManager) {
    final isConnected = btManager.isConnected;
    final deviceName = btManager.connectedDeviceDisplayName;
    final summary = _telemetryService.inspectionSummary ?? 'Auditing Bluetooth connection...';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isConnected ? const Color(0x6600E676) : Colors.white12,
        ),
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
                    Icon(
                      isConnected ? Icons.bluetooth_connected_rounded : Icons.bluetooth_disabled_rounded,
                      color: isConnected ? const Color(0xFF00E676) : Colors.white60,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isConnected ? 'DEVICE CONNECTED' : 'BLUETOOTH DISCONNECTED',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: isConnected ? const Color(0xFF00E676) : Colors.white70,
                          letterSpacing: 0.6,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isConnected ? const Color(0x2600E676) : Colors.white10,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isConnected ? 'GATT INSPECTED' : 'AWAITING PAIRING',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: isConnected ? const Color(0xFF00E676) : Colors.white60,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Target Device: $deviceName',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          const SizedBox(height: 6),
          Text(
            summary,
            style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.35),
          ),
          if (_telemetryService.lastInspectionTime != null) ...[
            const SizedBox(height: 6),
            Text(
              'Last checked: ${DateFormat('HH:mm:ss').format(_telemetryService.lastInspectionTime!)}',
              style: const TextStyle(fontSize: 10, color: Colors.white38),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildModeToggleBanner(bool isDemo) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDemo ? const Color(0x26FF6600) : const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDemo ? KtmTheme.orange : Colors.white12,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      isDemo ? Icons.warning_amber_rounded : Icons.sensors_rounded,
                      color: isDemo ? KtmTheme.orange : const Color(0xFF00E676),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          isDemo ? 'DEMO SIMULATION ACTIVE' : 'LIVE BLUETOOTH MODE',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: isDemo ? KtmTheme.orange : Colors.white,
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  isDemo
                      ? 'Displaying simulated mock telemetry for UI verification. NOT live motorcycle data.'
                      : 'Displaying genuine live data. Unavailable values indicate missing hardware or CAN requirement.',
                  style: const TextStyle(fontSize: 10, color: Colors.white60),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch(
            value: isDemo,
            activeThumbColor: KtmTheme.orange,
            onChanged: (val) => _telemetryService.toggleDemoMode(val),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetrySectionHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'INVESTIGATED TELEMETRY PARAMETERS (7)',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'Tap card for details',
          style: TextStyle(fontSize: 10, color: KtmTheme.textSecondary),
        ),
      ],
    );
  }

  Widget _buildTelemetryCard(TelemetryParameterItem item) {
    final isExpanded = _expandedParamNotes.contains(item.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: item.sourceType == TelemetrySourceType.demo
              ? KtmTheme.orange.withValues(alpha: 0.4)
              : Colors.white10,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          setState(() {
            if (isExpanded) {
              _expandedParamNotes.remove(item.id);
            } else {
              _expandedParamNotes.add(item.id);
            }
          });
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Parameter Name, Source Badge, and Status Badge
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E212D),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(item.icon, color: KtmTheme.orange, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.expectedInfo,
                          style: const TextStyle(fontSize: 10.5, color: Colors.white60),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Source Badge (LIVE / DEMO / UNAVAILABLE)
                  _buildSourceBadge(item.sourceType),
                ],
              ),
              const SizedBox(height: 12),

              // Middle Row: Big Value Display + Status Tag
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        item.valueDisplay ?? '--',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: item.valueDisplay != null ? Colors.white : Colors.white30,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        item.unit,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: item.valueDisplay != null ? KtmTheme.orange : Colors.white30,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: _buildStatusPill(item.status),
                    ),
                  ),
                ],
              ),

              // Expandable Hardware & Architecture Note
              if (isExpanded) ...[
                const SizedBox(height: 12),
                const Divider(color: Colors.white10, height: 1),
                const SizedBox(height: 10),
                Text(
                  'Hardware Architecture Note:',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: KtmTheme.orange,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.hardwareNote,
                  style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.35),
                ),
                if (item.lastUpdated != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Updated: ${DateFormat('yyyy-MM-dd HH:mm:ss').format(item.lastUpdated!)}',
                    style: const TextStyle(fontSize: 10, color: Colors.white38),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSourceBadge(TelemetrySourceType source) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: source.badgeColor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: source.badgeColor.withValues(alpha: 0.4)),
      ),
      child: Text(
        source.badgeLabel,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w900,
          color: source.badgeColor,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildStatusPill(TelemetryParamStatus status) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: status.color.withValues(alpha: 0.4)),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: status.color,
        ),
      ),
    );
  }

  Widget _buildCompatibilityMatrixCard() {
    return Container(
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
            children: [
              Icon(Icons.table_chart_rounded, size: 18, color: KtmTheme.orange),
              const SizedBox(width: 8),
              const Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'MODEL COMPATIBILITY AUDIT MATRIX',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(const Color(0xFF1E212D)),
              columnSpacing: 16,
              horizontalMargin: 12,
              columns: const [
                DataColumn(label: Text('Parameter', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white))),
                DataColumn(label: Text('Duke 160', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white))),
                DataColumn(label: Text('Duke 250 Gen 3', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white))),
                DataColumn(label: Text('Duke 390 Gen 3', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white))),
              ],
              rows: const [
                DataRow(cells: [
                  DataCell(Text('Cluster Type', style: TextStyle(fontSize: 10.5, color: Colors.white70))),
                  DataCell(Text('Segment LCD', style: TextStyle(fontSize: 10.5, color: Colors.white))),
                  DataCell(Text('5" LCD (Basic)', style: TextStyle(fontSize: 10.5, color: Colors.white))),
                  DataCell(Text('5" Color TFT', style: TextStyle(fontSize: 10.5, color: Colors.white))),
                ]),
                DataRow(cells: [
                  DataCell(Text('Bluetooth Telemetry', style: TextStyle(fontSize: 10.5, color: Colors.white70))),
                  DataCell(Text('Not Supported', style: TextStyle(fontSize: 10.5, color: Colors.redAccent))),
                  DataCell(Text('Not Supported (GATT)', style: TextStyle(fontSize: 10.5, color: Colors.redAccent))),
                  DataCell(Text('Not Supported (GATT)', style: TextStyle(fontSize: 10.5, color: Colors.redAccent))),
                ]),
                DataRow(cells: [
                  DataCell(Text('Odometer', style: TextStyle(fontSize: 10.5, color: Colors.white70))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                ]),
                DataRow(cells: [
                  DataCell(Text('Fuel Level', style: TextStyle(fontSize: 10.5, color: Colors.white70))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                ]),
                DataRow(cells: [
                  DataCell(Text('Battery Voltage', style: TextStyle(fontSize: 10.5, color: Colors.white70))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                ]),
                DataRow(cells: [
                  DataCell(Text('RPM', style: TextStyle(fontSize: 10.5, color: Colors.white70))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                ]),
                DataRow(cells: [
                  DataCell(Text('Engine Temp', style: TextStyle(fontSize: 10.5, color: Colors.white70))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                  DataCell(Text('Requires HW (CAN)', style: TextStyle(fontSize: 10.5, color: Colors.orangeAccent))),
                ]),
                DataRow(cells: [
                  DataCell(Text('Additional Hardware', style: TextStyle(fontSize: 10.5, color: Colors.white70))),
                  DataCell(Text('Euro 5 OBD2 + BLE', style: TextStyle(fontSize: 10.5, color: Colors.amber))),
                  DataCell(Text('Euro 5 OBD2 + BLE', style: TextStyle(fontSize: 10.5, color: Colors.amber))),
                  DataCell(Text('Euro 5 OBD2 + BLE', style: TextStyle(fontSize: 10.5, color: Colors.amber))),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHardwareRequirementsCard() {
    return Container(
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
            children: [
              Icon(Icons.settings_input_composite_rounded, size: 18, color: KtmTheme.orange),
              const SizedBox(width: 8),
              const Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'WHY ADDITIONAL HARDWARE IS REQUIRED',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            '1. Physical Isolation of ECU Data:\n'
            'In KTM Duke motorcycles, engine telemetry (RPM, coolant temperature, raw fuel sender resistance, dynamic odometer) travels on the internal vehicle CAN Bus at 500 kbps (ISO 11898).\n\n'
            '2. BCCU BLE Architecture:\n'
            'The onboard Bluetooth module (BCCU) is specifically designed as a phone-to-dash display peripheral. Its proprietary GATT services (UUID 71ced1ac-0700-...) only accept phone navigation arrows, street text, notifications, and media controls. The motorcycle firmware does not route ECU CAN data to the smartphone BLE interface.\n\n'
            '3. Verified Diagnostic Solution:\n'
            'To read real vehicle telemetry without manual rider entry:\n'
            '• A Euro 5 (ISO 19689) 6-Pin Motorcycle Diagnostic Cable connected under the seat.\n'
            '• A standard ISO 15765-4 CAN BLE Diagnostic Scanner (such as OBDLink LX or ELM327 BLE v4.0+).\n'
            '• Standard OBD-II Mode 01 requests for RPM (0x0C), Coolant Temp (0x05), and Fuel Input (0x2F).',
            style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.4),
          ),
        ],
      ),
    );
  }
}
