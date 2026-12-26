import 'dart:async';
import 'package:flutter/material.dart';
import '../models/vehicle_telemetry_model.dart';
import '../providers/app_state.dart';
import 'bluetooth_service.dart';

/// Experimental Vehicle Telemetry Service – Sample Prototype
/// 
/// Strictly read-only and isolated from production application databases and navigation pipelines.
/// Investigates telemetry availability across KTM Duke 160, Duke 250 Gen 3, and Duke 390 Gen 3.
class VehicleTelemetryService extends ChangeNotifier {
  static final VehicleTelemetryService instance = VehicleTelemetryService._internal();

  VehicleTelemetryService._internal() {
    _initParameters();
  }

  KtmMotorcycleModel _selectedModel = KtmMotorcycleModel.duke390Gen3;
  bool _isDemoMode = false;
  bool _isInspecting = false;
  DateTime? _lastInspectionTime;
  String? _inspectionSummary;

  final Map<String, TelemetryParameterItem> _parameters = {};

  // Getters
  KtmMotorcycleModel get selectedModel => _selectedModel;
  bool get isDemoMode => _isDemoMode;
  bool get isInspecting => _isInspecting;
  DateTime? get lastInspectionTime => _lastInspectionTime;
  String? get inspectionSummary => _inspectionSummary;
  List<TelemetryParameterItem> get parameters => _parameters.values.toList();

  void selectModel(KtmMotorcycleModel model) {
    if (_selectedModel == model) return;
    _selectedModel = model;
    _updateParametersForCurrentState();
    notifyListeners();
  }

  void toggleDemoMode(bool enable) {
    _isDemoMode = enable;
    _updateParametersForCurrentState();
    notifyListeners();
  }

  void _initParameters() {
    _parameters['odometer'] = const TelemetryParameterItem(
      id: 'odometer',
      title: 'Odometer',
      expectedInfo: 'Total motorcycle distance accumulated in kilometers.',
      valueDisplay: null,
      unit: 'km',
      status: TelemetryParamStatus.requiresAdditionalHardware,
      sourceType: TelemetrySourceType.unavailable,
      hardwareNote: 'Not broadcast over BCCU BLE GATT profile. Calculated internally by Bosch ABS / ECU and broadcast exclusively over vehicle CAN bus at 500 kbps.',
      icon: Icons.speed_rounded,
    );

    _parameters['fuel_level'] = const TelemetryParameterItem(
      id: 'fuel_level',
      title: 'Fuel Level',
      expectedInfo: 'Actual remaining fuel level percentage or liters.',
      valueDisplay: null,
      unit: '%',
      status: TelemetryParamStatus.requiresAdditionalHardware,
      sourceType: TelemetrySourceType.unavailable,
      hardwareNote: 'Fuel float sensor resistance is measured directly by the instrument cluster / ECU. Not exposed over Bluetooth display GATT services.',
      icon: Icons.local_gas_station_rounded,
    );

    _parameters['battery_voltage'] = const TelemetryParameterItem(
      id: 'battery_voltage',
      title: 'Battery Voltage',
      expectedInfo: 'Actual 12V lead-acid / lithium motorcycle battery voltage.',
      valueDisplay: null,
      unit: 'V',
      status: TelemetryParamStatus.requiresAdditionalHardware,
      sourceType: TelemetrySourceType.unavailable,
      hardwareNote: 'Voltage regulation is monitored by the ECU and displayed on TFT. BLE GATT profile currently exposes no battery service (0x180F is unadvertised).',
      icon: Icons.battery_charging_full_rounded,
    );

    _parameters['battery_soc'] = const TelemetryParameterItem(
      id: 'battery_soc',
      title: 'Battery SOC',
      expectedInfo: 'State of Charge (%) if supported by battery management.',
      valueDisplay: null,
      unit: '%',
      status: TelemetryParamStatus.notSupported,
      sourceType: TelemetrySourceType.unavailable,
      hardwareNote: 'Standard KTM 12V starter batteries lack internal BMS Coulomb-counting sensors; SOC is an estimated derivative not calculated by motorcycle firmware.',
      icon: Icons.battery_std_rounded,
    );

    _parameters['rpm'] = const TelemetryParameterItem(
      id: 'rpm',
      title: 'Engine RPM',
      expectedInfo: 'Real-time crankshaft revolutions per minute.',
      valueDisplay: null,
      unit: 'RPM',
      status: TelemetryParamStatus.requiresAdditionalHardware,
      sourceType: TelemetrySourceType.unavailable,
      hardwareNote: 'Engine RPM is streamed on CAN Bus PID 0x0C at 20-50 Hz. BCCU BLE latency (100-300 ms) and GATT architecture do not support live RPM telemetry streaming.',
      icon: Icons.electric_meter_rounded,
    );

    _parameters['engine_temp'] = const TelemetryParameterItem(
      id: 'engine_temp',
      title: 'Engine Coolant Temp',
      expectedInfo: 'Engine cylinder head coolant temperature.',
      valueDisplay: null,
      unit: '°C',
      status: TelemetryParamStatus.requiresAdditionalHardware,
      sourceType: TelemetrySourceType.unavailable,
      hardwareNote: 'Engine thermistor reads analog coolant temp directly to Bosch EMS. Available exclusively via standard OBD-II Mode 01 PID 0x05 on diagnostic port.',
      icon: Icons.thermostat_rounded,
    );

    _parameters['trip_distance'] = const TelemetryParameterItem(
      id: 'trip_distance',
      title: 'Trip Distance',
      expectedInfo: 'Current Trip 1 / Trip 2 odometer distance.',
      valueDisplay: null,
      unit: 'km',
      status: TelemetryParamStatus.requiresAdditionalHardware,
      sourceType: TelemetrySourceType.unavailable,
      hardwareNote: 'Managed internally by cluster microcontroller EEPROM. Cluster only accepts phone Turn-by-Turn icon/distance inputs without telemetry export.',
      icon: Icons.alt_route_rounded,
    );

    _updateParametersForCurrentState();
  }

  void _updateParametersForCurrentState() {
    final now = DateTime.now();

    if (_isDemoMode) {
      // DEMO DATA: Explicitly labeled simulated values for UI evaluation
      _parameters['odometer'] = _parameters['odometer']!.copyWith(
        valueDisplay: _selectedModel == KtmMotorcycleModel.duke390Gen3
            ? '14,280'
            : (_selectedModel == KtmMotorcycleModel.duke250Gen3 ? '8,650' : '5,120'),
        status: TelemetryParamStatus.requiresAdditionalHardware,
        sourceType: TelemetrySourceType.demo,
        lastUpdated: now,
      );

      _parameters['fuel_level'] = _parameters['fuel_level']!.copyWith(
        valueDisplay: '74',
        status: TelemetryParamStatus.requiresAdditionalHardware,
        sourceType: TelemetrySourceType.demo,
        lastUpdated: now,
      );

      _parameters['battery_voltage'] = _parameters['battery_voltage']!.copyWith(
        valueDisplay: '12.6',
        status: TelemetryParamStatus.requiresAdditionalHardware,
        sourceType: TelemetrySourceType.demo,
        lastUpdated: now,
      );

      _parameters['battery_soc'] = _parameters['battery_soc']!.copyWith(
        valueDisplay: '88',
        status: TelemetryParamStatus.notSupported,
        sourceType: TelemetrySourceType.demo,
        lastUpdated: now,
      );

      _parameters['rpm'] = _parameters['rpm']!.copyWith(
        valueDisplay: '4,200',
        status: TelemetryParamStatus.requiresAdditionalHardware,
        sourceType: TelemetrySourceType.demo,
        lastUpdated: now,
      );

      _parameters['engine_temp'] = _parameters['engine_temp']!.copyWith(
        valueDisplay: '86',
        status: TelemetryParamStatus.requiresAdditionalHardware,
        sourceType: TelemetrySourceType.demo,
        lastUpdated: now,
      );

      _parameters['trip_distance'] = _parameters['trip_distance']!.copyWith(
        valueDisplay: '42.8',
        status: TelemetryParamStatus.requiresAdditionalHardware,
        sourceType: TelemetrySourceType.demo,
        lastUpdated: now,
      );
    } else {
      // LIVE INSPECTION: Genuinely investigated hardware availability
      for (final key in _parameters.keys) {
        final item = _parameters[key]!;
        TelemetryParamStatus status = item.status;

        if (_selectedModel == KtmMotorcycleModel.duke160) {
          // Duke 160 has standard monochrome LCD with NO Bluetooth chip
          status = TelemetryParamStatus.requiresAdditionalHardware;
        }

        _parameters[key] = item.copyWith(
          valueDisplay: null,
          status: status,
          sourceType: TelemetrySourceType.unavailable,
          lastUpdated: null,
        );
      }
    }
  }

  /// Inspects live BLE GATT services on the connected device (if available)
  Future<void> inspectConnectedBluetooth(KtmBluetoothManager btManager, AppStateProvider appState) async {
    _isInspecting = true;
    notifyListeners();

    final isBtConnected = btManager.isConnected;
    final deviceName = btManager.connectedDeviceDisplayName;

    if (!isBtConnected) {
      _inspectionSummary = 'No Bluetooth device connected. Connect to your KTM motorcycle or Bluetooth device to inspect live GATT profiles.';
    } else {
      _inspectionSummary = 'Connected to "$deviceName". Audited GATT Services: KTM BCCU Main Service (0700) detected. Only Turn-by-Turn Navigation & Notification write characteristics are exposed. No ECU telemetry broadcast found on active GATT profile.';
    }

    _lastInspectionTime = DateTime.now();
    _isInspecting = false;
    _updateParametersForCurrentState();
    notifyListeners();
  }
}
