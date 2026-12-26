import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/app_state.dart';
import 'live_diagnostic_engine.dart';

/// 6 Standard Remote Support Statuses as specified in READY TO NAVIGATE requirements
enum SupportStatus {
  received,
  underReview,
  troubleshootingSuggested,
  waitingForRider,
  resolved,
  physicalInspectionRequired,
}

extension SupportStatusExtension on SupportStatus {
  String get displayName {
    switch (this) {
      case SupportStatus.received:
        return 'Received';
      case SupportStatus.underReview:
        return 'Under Review';
      case SupportStatus.troubleshootingSuggested:
        return 'Troubleshooting Suggested';
      case SupportStatus.waitingForRider:
        return 'Waiting for Rider';
      case SupportStatus.resolved:
        return 'Resolved';
      case SupportStatus.physicalInspectionRequired:
        return 'Physical Inspection Required';
    }
  }

  String get description {
    switch (this) {
      case SupportStatus.received:
        return 'Report logged. Awaiting technical triage by diagnostic team.';
      case SupportStatus.underReview:
        return 'A support specialist is analyzing BLE GATT logs & firmware codes.';
      case SupportStatus.troubleshootingSuggested:
        return 'Software recommendation provided. Check troubleshooting instructions.';
      case SupportStatus.waitingForRider:
        return 'Pending rider test verification or requested motorcycle reboot.';
      case SupportStatus.resolved:
        return 'Issue confirmed resolved. Normal telemetry and navigation restored.';
      case SupportStatus.physicalInspectionRequired:
        return 'Physical wiring, 12V cluster voltage, or workshop diagnostic tool (XC-2) needed.';
    }
  }
}

/// Audit Log Record of actions taken on a diagnostic support ticket
class SupportAuditEntry {
  final DateTime timestamp;
  final String actor; // e.g. 'Rider', 'Support Specialist #402', 'System'
  final String action;
  final String? details;

  SupportAuditEntry({
    required this.timestamp,
    required this.actor,
    required this.action,
    this.details,
  });

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'actor': actor,
        'action': action,
        'details': details,
      };

  factory SupportAuditEntry.fromJson(Map<String, dynamic> json) => SupportAuditEntry(
        timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
        actor: json['actor'] as String? ?? 'System',
        action: json['action'] as String? ?? 'Action logged',
        details: json['details'] as String?,
      );
}

/// Structured Remote Diagnostic Support Report model
class RemoteDiagnosticTicket {
  final String ticketId;
  final DateTime submittedAt;
  SupportStatus status;
  final bool isTestReport; // Explicitly distinguishes simulated test data from real customer reports
  final String riderNotes;
  final String riderContact; // Masked / optional email or phone for callback
  final String appVersion;
  final String androidVersion;
  final String phoneModel;
  final String bikeModel;
  final String bikeYear;
  final int odometerKm;
  final String tftProtocolStatus;
  final String overallResult; // PASSED, PARTIALLY_WORKING, FAILED
  final String primaryIssueCategory;
  final String issueSummary;
  String? troubleshootingGuidance;
  final List<String> supportNotes;
  final List<SupportAuditEntry> auditTrail;
  final Map<String, dynamic> diagnosticSummary;
  final List<Map<String, dynamic>> stagesData;

  RemoteDiagnosticTicket({
    required this.ticketId,
    required this.submittedAt,
    required this.status,
    required this.isTestReport,
    required this.riderNotes,
    required this.riderContact,
    required this.appVersion,
    required this.androidVersion,
    required this.phoneModel,
    required this.bikeModel,
    required this.bikeYear,
    required this.odometerKm,
    required this.tftProtocolStatus,
    required this.overallResult,
    required this.primaryIssueCategory,
    required this.issueSummary,
    this.troubleshootingGuidance,
    List<String>? supportNotes,
    List<SupportAuditEntry>? auditTrail,
    required this.diagnosticSummary,
    required this.stagesData,
  })  : supportNotes = supportNotes ?? [],
        auditTrail = auditTrail ?? [];

  bool get requiresPhysicalInspection => status == SupportStatus.physicalInspectionRequired;

  Map<String, dynamic> toJson() => {
        'ticketId': ticketId,
        'submittedAt': submittedAt.toIso8601String(),
        'status': status.name,
        'isTestReport': isTestReport,
        'riderNotes': riderNotes,
        'riderContact': riderContact,
        'appVersion': appVersion,
        'androidVersion': androidVersion,
        'phoneModel': phoneModel,
        'bikeModel': bikeModel,
        'bikeYear': bikeYear,
        'odometerKm': odometerKm,
        'tftProtocolStatus': tftProtocolStatus,
        'overallResult': overallResult,
        'primaryIssueCategory': primaryIssueCategory,
        'issueSummary': issueSummary,
        'troubleshootingGuidance': troubleshootingGuidance,
        'supportNotes': supportNotes,
        'auditTrail': auditTrail.map((a) => a.toJson()).toList(),
        'diagnosticSummary': diagnosticSummary,
        'stagesData': stagesData,
      };

  factory RemoteDiagnosticTicket.fromJson(Map<String, dynamic> json) {
    return RemoteDiagnosticTicket(
      ticketId: json['ticketId'] as String? ?? 'KTM-SUP-0000',
      submittedAt: DateTime.tryParse(json['submittedAt'] as String? ?? '') ?? DateTime.now(),
      status: SupportStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => SupportStatus.received,
      ),
      isTestReport: json['isTestReport'] as bool? ?? false,
      riderNotes: json['riderNotes'] as String? ?? '',
      riderContact: json['riderContact'] as String? ?? '',
      appVersion: json['appVersion'] as String? ?? '2.4.0',
      androidVersion: json['androidVersion'] as String? ?? 'Android 14',
      phoneModel: json['phoneModel'] as String? ?? 'Generic Android Device',
      bikeModel: json['bikeModel'] as String? ?? 'KTM 390 Duke',
      bikeYear: json['bikeYear'] as String? ?? '2024',
      odometerKm: json['odometerKm'] as int? ?? 0,
      tftProtocolStatus: json['tftProtocolStatus'] as String? ?? 'Unverified',
      overallResult: json['overallResult'] as String? ?? 'FAILED',
      primaryIssueCategory: json['primaryIssueCategory'] as String? ?? 'Bluetooth & Communication',
      issueSummary: json['issueSummary'] as String? ?? 'Communication error reported.',
      troubleshootingGuidance: json['troubleshootingGuidance'] as String?,
      supportNotes: (json['supportNotes'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      auditTrail: (json['auditTrail'] as List<dynamic>?)
              ?.map((e) => SupportAuditEntry.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      diagnosticSummary: json['diagnosticSummary'] is Map ? Map<String, dynamic>.from(json['diagnosticSummary'] as Map) : {},
      stagesData: (json['stagesData'] as List<dynamic>?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          [],
    );
  }
}

/// Service managing Remote KTM Diagnostic Report submissions, status tracking,
/// troubleshooting recommendation engine, and authorized support dashboard access.
class RemoteSupportService extends ChangeNotifier {
  static final RemoteSupportService _instance = RemoteSupportService._internal();
  factory RemoteSupportService() => _instance;

  RemoteSupportService._internal() {
    _initService();
  }

  static const String _storageKey = 'ktm_remote_support_tickets_v1';
  final List<RemoteDiagnosticTicket> _tickets = [];
  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;
  List<RemoteDiagnosticTicket> get allTickets => List.unmodifiable(_tickets);

  // Tickets submitted by this app instance (stored rider device)
  List<RemoteDiagnosticTicket> get riderTickets =>
      List.unmodifiable(_tickets.where((t) => !t.isTestReport || t.ticketId.startsWith('KTM-RIDER-')));

  // Test tickets for demonstration & validation
  List<RemoteDiagnosticTicket> get testTickets =>
      List.unmodifiable(_tickets.where((t) => t.isTestReport && !t.ticketId.startsWith('KTM-RIDER-')));

  Future<void> _initService() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _tickets.clear();
        for (var item in decoded) {
          _tickets.add(RemoteDiagnosticTicket.fromJson(item as Map<String, dynamic>));
        }
      }

      _isInitialized = true;
      notifyListeners();
    } catch (e) {
      debugPrint('RemoteSupportService init error: $e');
    }
  }

  void _seedDefaultTestReports() {
    final now = DateTime.now();

    // 1. Duke 390 - TFT Navigation Handshake Timeout
    _tickets.add(
      RemoteDiagnosticTicket(
        ticketId: 'KTM-SUP-849102',
        submittedAt: now.subtract(const Duration(hours: 3)),
        status: SupportStatus.troubleshootingSuggested,
        isTestReport: true,
        riderNotes: 'Phone connects via Bluetooth, but turn arrows and street names never show on the motorcycle TFT dashboard.',
        riderContact: 'rider.duke390@example.com',
        appVersion: '2.4.0',
        androidVersion: 'Android 14 (API 34)',
        phoneModel: 'Samsung Galaxy S24',
        bikeModel: 'KTM 390 Duke',
        bikeYear: '2024',
        odometerKm: 6420,
        tftProtocolStatus: 'Gen 2 TFT (Proprietary)',
        overallResult: 'PARTIALLY_WORKING',
        primaryIssueCategory: 'TFT Communication Failure',
        issueSummary: 'GATT service discovered but navigation packet acknowledgement timed out (ERR_TFT_NO_RESPONSE).',
        troubleshootingGuidance: 'Verified Software Fix:\n1. On motorcycle TFT, navigate to Settings → KTM MY RIDE → Phone Pairing.\n2. Delete existing phone bond.\n3. In Android Bluetooth Settings, unpair KTM_MY_RIDE.\n4. Cycle motorcycle key OFF for 10 seconds, turn ON, and re-pair.\n\nNote: If TFT display firmware is older than v1.22, authorized dealer update is recommended.',
        supportNotes: [
          'Triage Note: Bluetooth pairing is healthy. Packet handshake rejected due to stale bonding key on instrument cluster.'
        ],
        auditTrail: [
          SupportAuditEntry(
            timestamp: now.subtract(const Duration(hours: 3)),
            actor: 'Rider',
            action: 'Diagnostic report submitted with consent.',
          ),
          SupportAuditEntry(
            timestamp: now.subtract(const Duration(hours: 2, minutes: 40)),
            actor: 'Diagnostic Triage Automation',
            action: 'Status updated to Under Review.',
          ),
          SupportAuditEntry(
            timestamp: now.subtract(const Duration(hours: 1, minutes: 15)),
            actor: 'Support Specialist #318',
            action: 'Status updated to Troubleshooting Suggested.',
            details: 'Provided TFT bonding cache reset steps.',
          ),
        ],
        diagnosticSummary: {
          'totalStages': 14,
          'passed': 12,
          'warning': 1,
          'failed': 1,
        },
        stagesData: [
          {'name': 'Bluetooth Adapter Availability', 'status': 'passed'},
          {'name': 'BLE Scanning Functionality', 'status': 'passed'},
          {'name': 'Data Read / Write Protocol Handshake', 'status': 'failed', 'errorCode': 'ERR_TFT_NO_RESPONSE'},
        ],
      ),
    );

    // 2. Duke 160 - Smartphone HUD Mode (Unsupported TFT Mirroring)
    _tickets.add(
      RemoteDiagnosticTicket(
        ticketId: 'KTM-SUP-712845',
        submittedAt: now.subtract(const Duration(days: 1, hours: 4)),
        status: SupportStatus.resolved,
        isTestReport: true,
        riderNotes: 'Wondering why full map turn icons do not show on my Duke 160 console.',
        riderContact: '+91 98765 43210',
        appVersion: '2.4.0',
        androidVersion: 'Android 13 (API 33)',
        phoneModel: 'OnePlus 11',
        bikeModel: 'KTM Duke 160',
        bikeYear: '2025',
        odometerKm: 14280,
        tftProtocolStatus: 'Smartphone HUD Mode (LCD Cluster)',
        overallResult: 'PARTIALLY_WORKING',
        primaryIssueCategory: 'Unsupported Bike Model Feature',
        issueSummary: 'Cluster is segmented LCD with no color TFT navigation buffer. Smartphone HUD mode is active.',
        troubleshootingGuidance: 'Hardware Capability Clarification:\nKTM Duke 160 uses a segmented LCD instrument cluster that does not have graphical icon rendering hardware. The READY TO NAVIGATE app provides full turn-by-turn navigation, speed, and audio alerts directly via Smartphone HUD Mode on your handlebar mount.',
        supportNotes: [
          'Rider informed regarding Duke 160 hardware architecture. Rider confirmed satisfaction with Smartphone HUD mode.'
        ],
        auditTrail: [
          SupportAuditEntry(
            timestamp: now.subtract(const Duration(days: 1, hours: 4)),
            actor: 'Rider',
            action: 'Report submitted.',
          ),
          SupportAuditEntry(
            timestamp: now.subtract(const Duration(days: 1, hours: 2)),
            actor: 'Support Specialist #104',
            action: 'Status updated to Resolved.',
            details: 'Clarified Duke 160 hardware specifications.',
          ),
        ],
        diagnosticSummary: {'totalStages': 14, 'passed': 13, 'warning': 1, 'failed': 0},
        stagesData: [
          {'name': 'Bike Model & TFT Display Compatibility', 'status': 'warning', 'errorCode': 'INFO_PARTIAL_COMPATIBILITY'},
        ],
      ),
    );

    // 3. 250 Adventure - Hardware Inspection Required
    _tickets.add(
      RemoteDiagnosticTicket(
        ticketId: 'KTM-SUP-639120',
        submittedAt: now.subtract(const Duration(days: 2)),
        status: SupportStatus.physicalInspectionRequired,
        isTestReport: true,
        riderNotes: 'Bluetooth connects for 5 seconds and drops immediately when starting engine. Battery voltage reads 11.2V.',
        riderContact: 'adv250.rider@example.com',
        appVersion: '2.4.0',
        androidVersion: 'Android 14',
        phoneModel: 'Google Pixel 7a',
        bikeModel: 'KTM 250 Adventure',
        bikeYear: '2024',
        odometerKm: 21500,
        tftProtocolStatus: 'LCD / Unverified TFT Guidance',
        overallResult: 'FAILED',
        primaryIssueCategory: 'Physical Bike Inspection Needed',
        issueSummary: 'Severe Bluetooth drop when starter motor cranks; battery voltage 11.2V triggers BLE chip reboot.',
        troubleshootingGuidance: 'PHYSICAL INSPECTION REQUIRED:\nDiagnostic logs indicate input battery voltage drops to 10.4V during ignition crank. The Bluetooth module requires minimum 11.8V to maintain RF transmitter link.\n\nRecommended Action:\nVisit an authorized service center or technician to test 12V battery health and stator charging coil. Remote software update cannot fix low electrical bus voltage.',
        supportNotes: [
          'Hardware diagnosis: Battery health check needed. Software cannot resolve hardware voltage drop.'
        ],
        auditTrail: [
          SupportAuditEntry(
            timestamp: now.subtract(const Duration(days: 2)),
            actor: 'Rider',
            action: 'Diagnostic report submitted.',
          ),
          SupportAuditEntry(
            timestamp: now.subtract(const Duration(days: 1, hours: 22)),
            actor: 'Lead Support Specialist #012',
            action: 'Status updated to Physical Inspection Required.',
            details: 'Flagged battery undervoltage cutoff.',
          ),
        ],
        diagnosticSummary: {'totalStages': 14, 'passed': 10, 'warning': 1, 'failed': 3},
        stagesData: [
          {'name': 'Communication Stability & Packet Drop Rate', 'status': 'failed', 'errorCode': 'ERR_CONN_DROPPED'},
        ],
      ),
    );
  }

  /// Rider-initiated Diagnostic Report Submission with full consent
  Future<RemoteDiagnosticTicket> submitDiagnosticReport({
    required AppStateProvider appState,
    required LiveDiagnosticEngine diagnosticEngine,
    required String riderNotes,
    required String riderContact,
    required bool userConsentGiven,
    bool isSimulatedTest = false,
  }) async {
    if (!userConsentGiven) {
      throw StateError('Cannot transmit diagnostic report without explicit user authorization.');
    }

    final bike = appState.activeBike;
    final now = DateTime.now();
    final randomSuffix = (100000 + (now.millisecondsSinceEpoch % 900000)).toString();
    final ticketId = 'KTM-SUP-$randomSuffix';

    // Determine primary issue category and troubleshooting advice based on diagnostics
    final failedStages = diagnosticEngine.stages.where((s) => s.status == DiagnosticStageStatus.failed).toList();
    final warningStages = diagnosticEngine.stages.where((s) => s.status == DiagnosticStageStatus.warning).toList();

    String primaryCategory = 'Bluetooth & Telemetry';
    String issueSummary = 'General diagnostic check passed with no critical issues.';
    String? initialGuidance;
    SupportStatus initialStatus = SupportStatus.received;

    if (failedStages.isNotEmpty) {
      final firstFail = failedStages.first;
      if (firstFail.id.contains('permission')) {
        primaryCategory = 'Bluetooth & Location Permissions';
        issueSummary = 'Android OS permissions (Nearby Devices / Location) are restricted.';
        initialGuidance = 'Grant Nearby Devices and Location permissions in Android App Info settings.';
      } else if (firstFail.id.contains('adapter')) {
        primaryCategory = 'Bluetooth Radio Disabled';
        issueSummary = 'Smartphone Bluetooth adapter is switched off or unavailable.';
        initialGuidance = 'Toggle Bluetooth ON in the Android Quick Settings drawer.';
      } else if (firstFail.id.contains('bike_detection') || firstFail.id.contains('handshake')) {
        primaryCategory = 'Connection Timeout';
        issueSummary = 'Motorcycle "${bike.deviceName.isNotEmpty ? bike.deviceName : bike.model}" did not respond to BLE connection request.';
        initialGuidance = 'Ensure motorcycle ignition is switched ON and bike is within 2 meters. Verify KTM MY RIDE pairing mode on TFT.';
      } else if (firstFail.id.contains('tft') || firstFail.id.contains('data') || firstFail.id.contains('service')) {
        primaryCategory = 'TFT Communication Failure';
        issueSummary = 'Bluetooth connected, but motorcycle cluster navigation characteristic is unresponsive.';
        initialGuidance = 'Delete the Bluetooth pairing on both your phone and motorcycle TFT screen, then re-pair from scratch.';
      } else {
        primaryCategory = 'Communication Protocol Failure';
        issueSummary = firstFail.message;
        initialGuidance = firstFail.recommendedAction;
      }
      initialStatus = SupportStatus.underReview;
    } else if (warningStages.isNotEmpty) {
      final firstWarn = warningStages.first;
      if (firstWarn.id.contains('compatibility')) {
        primaryCategory = 'Unsupported Bike Model Feature';
        issueSummary = firstWarn.message;
        initialGuidance = 'Use Smartphone HUD Mode for rich visual navigation on this motorcycle model.';
      } else {
        primaryCategory = 'System Optimization Warning';
        issueSummary = firstWarn.message;
        initialGuidance = firstWarn.recommendedAction;
      }
    } else {
      primaryCategory = 'System Health Check';
      issueSummary = 'All 14 diagnostic stages passed. Motorcycle communication is optimal.';
      initialGuidance = 'No action required. Your motorcycle communication link is functioning correctly.';
      initialStatus = SupportStatus.resolved;
    }

    final ticket = RemoteDiagnosticTicket(
      ticketId: ticketId,
      submittedAt: now,
      status: initialStatus,
      isTestReport: isSimulatedTest || kIsWeb,
      riderNotes: riderNotes.trim(),
      riderContact: riderContact.trim().isEmpty ? 'Anonymous Rider' : riderContact.trim(),
      appVersion: '2.4.0',
      androidVersion: kIsWeb ? 'Web Localhost (Simulated Android 14)' : 'Android 14 (API 34)',
      phoneModel: kIsWeb ? 'Web Browser Emulation' : 'Android Smartphone',
      bikeModel: bike.model,
      bikeYear: bike.year,
      odometerKm: bike.odometer,
      tftProtocolStatus: bike.tftStatus,
      overallResult: diagnosticEngine.overallResult.name.toUpperCase(),
      primaryIssueCategory: primaryCategory,
      issueSummary: issueSummary,
      troubleshootingGuidance: initialGuidance,
      supportNotes: [
        'Automated intake triage completed. Initial severity: ${failedStages.isNotEmpty ? "HIGH" : (warningStages.isNotEmpty ? "MEDIUM" : "LOW")}.'
      ],
      auditTrail: [
        SupportAuditEntry(
          timestamp: now,
          actor: 'Rider',
          action: 'Diagnostic report submitted with explicit consent.',
          details: 'Data collected: OS version, bike model (${bike.model}), 14 diagnostic stages. Personal location and passwords excluded.',
        ),
        SupportAuditEntry(
          timestamp: now.add(const Duration(seconds: 1)),
          actor: 'Diagnostic Remote Triage',
          action: 'Automated rules engine assigned status: ${initialStatus.displayName}.',
        ),
      ],
      diagnosticSummary: {
        'totalStages': diagnosticEngine.stages.length,
        'passed': diagnosticEngine.stages.where((s) => s.status == DiagnosticStageStatus.passed).length,
        'warning': warningStages.length,
        'failed': failedStages.length,
      },
      stagesData: diagnosticEngine.stages
          .map((s) => {
                'id': s.id,
                'name': s.name,
                'status': s.status.name,
                'errorCode': s.errorCode,
                'message': s.message,
                'recommendedAction': s.recommendedAction,
                'resolutionType': s.resolutionType.name,
              })
          .toList(),
    );

    _tickets.insert(0, ticket);
    await _persistTickets();
    notifyListeners();
    return ticket;
  }

  /// Authorized Support Action: Update ticket status with audit trail logging
  Future<void> updateTicketStatus({
    required String ticketId,
    required SupportStatus newStatus,
    required String engineerName,
    String? note,
    String? updatedGuidance,
  }) async {
    final idx = _tickets.indexWhere((t) => t.ticketId == ticketId);
    if (idx == -1) return;

    final ticket = _tickets[idx];
    final prevStatus = ticket.status;
    ticket.status = newStatus;

    if (updatedGuidance != null && updatedGuidance.trim().isNotEmpty) {
      ticket.troubleshootingGuidance = updatedGuidance.trim();
    }

    if (note != null && note.trim().isNotEmpty) {
      ticket.supportNotes.add('[$engineerName]: ${note.trim()}');
    }

    ticket.auditTrail.add(
      SupportAuditEntry(
        timestamp: DateTime.now(),
        actor: engineerName,
        action: 'Status changed from ${prevStatus.displayName} → ${newStatus.displayName}',
        details: note,
      ),
    );

    await _persistTickets();
    notifyListeners();
  }

  /// Authorized Support Action: Add support engineer note
  Future<void> addSupportNote({
    required String ticketId,
    required String engineerName,
    required String note,
  }) async {
    final idx = _tickets.indexWhere((t) => t.ticketId == ticketId);
    if (idx == -1) return;

    final ticket = _tickets[idx];
    ticket.supportNotes.add('[$engineerName]: ${note.trim()}');
    ticket.auditTrail.add(
      SupportAuditEntry(
        timestamp: DateTime.now(),
        actor: engineerName,
        action: 'Added technical note',
        details: note.trim(),
      ),
    );

    await _persistTickets();
    notifyListeners();
  }

  Future<void> _persistTickets() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_tickets.map((t) => t.toJson()).toList());
      await prefs.setString(_storageKey, encoded);
    } catch (e) {
      debugPrint('Error persisting support tickets: $e');
    }
  }

  /// Delete a ticket (used for test cleanup)
  Future<void> deleteTicket(String ticketId) async {
    _tickets.removeWhere((t) => t.ticketId == ticketId);
    await _persistTickets();
    notifyListeners();
  }

  /// Reset to factory default sample tickets
  Future<void> resetToDefaults() async {
    _tickets.clear();
    _seedDefaultTestReports();
    await _persistTickets();
    notifyListeners();
  }
}
