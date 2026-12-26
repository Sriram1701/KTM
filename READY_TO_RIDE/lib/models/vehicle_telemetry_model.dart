import 'package:flutter/material.dart';
import '../theme/ktm_theme.dart';

/// Supported KTM motorcycle models for telemetry investigation
enum KtmMotorcycleModel {
  duke160,
  duke250Gen3,
  duke390Gen3,
}

extension KtmMotorcycleModelExtension on KtmMotorcycleModel {
  String get displayName {
    switch (this) {
      case KtmMotorcycleModel.duke160:
        return 'KTM Duke 160';
      case KtmMotorcycleModel.duke250Gen3:
        return 'KTM Duke 250 (Gen 3)';
      case KtmMotorcycleModel.duke390Gen3:
        return 'KTM Duke 390 (Gen 3)';
    }
  }

  String get clusterType {
    switch (this) {
      case KtmMotorcycleModel.duke160:
        return 'Monochrome Segmented LCD (No BCCU)';
      case KtmMotorcycleModel.duke250Gen3:
        return '5" Bonded LCD + Basic BCCU Module';
      case KtmMotorcycleModel.duke390Gen3:
        return '5" Bonded Color TFT + Gen-3 BCCU Module';
    }
  }

  String get bleCapabilitySummary {
    switch (this) {
      case KtmMotorcycleModel.duke160:
        return 'No native Bluetooth connectivity module installed on the instrument cluster.';
      case KtmMotorcycleModel.duke250Gen3:
        return 'Native BLE connectivity for TBT navigation display and incoming calls. Telemetry not exposed on GATT.';
      case KtmMotorcycleModel.duke390Gen3:
        return 'Native BLE connectivity for full TBT navigation, music, calls, and VIN handshake. ECU telemetry locked on internal CAN bus.';
    }
  }

  String get hardwareInterfaceRequired {
    switch (this) {
      case KtmMotorcycleModel.duke160:
      case KtmMotorcycleModel.duke250Gen3:
      case KtmMotorcycleModel.duke390Gen3:
        return 'Euro 5 (ISO 19689) 6-Pin Diagnostic Port + ISO 15765-4 CAN 11/500 BLE Interface';
    }
  }
}

/// Telemetry parameter support verification status
enum TelemetryParamStatus {
  supported,
  notYetVerified,
  requiresAdditionalHardware,
  notSupported,
}

extension TelemetryParamStatusExtension on TelemetryParamStatus {
  String get label {
    switch (this) {
      case TelemetryParamStatus.supported:
        return 'Supported';
      case TelemetryParamStatus.notYetVerified:
        return 'Not Yet Verified';
      case TelemetryParamStatus.requiresAdditionalHardware:
        return 'Requires Additional Hardware';
      case TelemetryParamStatus.notSupported:
        return 'Not Supported';
    }
  }

  Color get color {
    switch (this) {
      case TelemetryParamStatus.supported:
        return const Color(0xFF00E676);
      case TelemetryParamStatus.notYetVerified:
        return const Color(0xFFFFB300);
      case TelemetryParamStatus.requiresAdditionalHardware:
        return KtmTheme.orange;
      case TelemetryParamStatus.notSupported:
        return const Color(0xFFFF3B30);
    }
  }
}

/// Data source segregation to guarantee strict distinction between live and simulated readings
enum TelemetrySourceType {
  live,
  demo,
  unavailable,
}

extension TelemetrySourceTypeExtension on TelemetrySourceType {
  String get badgeLabel {
    switch (this) {
      case TelemetrySourceType.live:
        return 'LIVE DATA';
      case TelemetrySourceType.demo:
        return 'DEMO DATA';
      case TelemetrySourceType.unavailable:
        return 'UNAVAILABLE';
    }
  }

  Color get badgeColor {
    switch (this) {
      case TelemetrySourceType.live:
        return const Color(0xFF00E676);
      case TelemetrySourceType.demo:
        return KtmTheme.orange;
      case TelemetrySourceType.unavailable:
        return Colors.white38;
    }
  }
}

/// Represents an individual vehicle telemetry parameter card
class TelemetryParameterItem {
  final String id;
  final String title;
  final String expectedInfo;
  final String? valueDisplay;
  final String unit;
  final TelemetryParamStatus status;
  final TelemetrySourceType sourceType;
  final String hardwareNote;
  final DateTime? lastUpdated;
  final IconData icon;

  const TelemetryParameterItem({
    required this.id,
    required this.title,
    required this.expectedInfo,
    this.valueDisplay,
    required this.unit,
    required this.status,
    required this.sourceType,
    required this.hardwareNote,
    this.lastUpdated,
    required this.icon,
  });

  TelemetryParameterItem copyWith({
    String? valueDisplay,
    TelemetryParamStatus? status,
    TelemetrySourceType? sourceType,
    DateTime? lastUpdated,
  }) {
    return TelemetryParameterItem(
      id: id,
      title: title,
      expectedInfo: expectedInfo,
      valueDisplay: valueDisplay ?? this.valueDisplay,
      unit: unit,
      status: status ?? this.status,
      sourceType: sourceType ?? this.sourceType,
      hardwareNote: hardwareNote,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      icon: icon,
    );
  }
}
