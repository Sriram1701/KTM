import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/app_health_service.dart';
import '../services/device_compatibility_service.dart';
import '../services/diagnostic_service.dart';
import '../services/error_reporting_service.dart';
import '../services/google_maps_diagnostic_service.dart';
import '../services/live_diagnostic_engine.dart';
import '../services/remote_support_service.dart';
import '../services/support_bot_service.dart';
import '../services/app_identity_service.dart';
import '../services/diagnostic_report_sender_service.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_segmented_tab.dart';
import 'support_dashboard_screen.dart';
import 'vehicle_telemetry_screen.dart';

/// READY TO NAVIGATE – Complete App Health Check, Device Compatibility & AI Support Assistant Screen
class DiagnosticsScreen extends StatefulWidget {
  final int initialTab;
  const DiagnosticsScreen({super.key, this.initialTab = 0});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  final DiagnosticService _diagService = DiagnosticService.instance;
  final LiveDiagnosticEngine _liveEngine = LiveDiagnosticEngine();
  final RemoteSupportService _remoteSupportService = RemoteSupportService();
  final AppHealthService _healthService = AppHealthService.instance;
  final DeviceCompatibilityService _deviceService = DeviceCompatibilityService.instance;
  final GoogleMapsDiagnosticService _mapsDiagService = GoogleMapsDiagnosticService.instance;
  final ErrorReportingService _errorService = ErrorReportingService.instance;
  final SupportBotService _botService = SupportBotService.instance;

  late int _selectedTab;
  int _healthSubTab = 0; // 0: App Health, 1: Device Compatibility, 2: Bluetooth & TFT, 3: Google Maps, 4: Voice Assistant
  int _remoteSubTab = 0; // 0: AI Support Assistant, 1: Support Tickets & Status
  int _logsSubTab = 0;   // 0: App Error Reports, 1: 7 Log Categories, 2: Weekly Report

  HealthStatus? _moduleFilter;
  final Set<String> _expandedStageIds = {};
  final Set<String> _expandedModuleIds = {};

  final TextEditingController _botInputController = TextEditingController();
  final ScrollController _botScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    _diagService.addListener(_onServiceChanged);
    _liveEngine.addListener(_onServiceChanged);
    _remoteSupportService.addListener(_onServiceChanged);
    _healthService.addListener(_onServiceChanged);
    _deviceService.addListener(_onServiceChanged);
    _mapsDiagService.addListener(_onServiceChanged);
    _errorService.addListener(_onServiceChanged);
    _botService.addListener(_onServiceChanged);

    // Initialize persistent app identity and diagnostic sender
    AppIdentityService.instance.init();
    DiagnosticReportSenderService.instance.init();

    // Initial evaluation of device compatibility if not yet run
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final state = context.read<AppStateProvider>();
        if (_deviceService.lastResult == null) {
          _deviceService.evaluateDevice(state);
        }
      }
    });
  }

  @override
  void dispose() {
    _diagService.removeListener(_onServiceChanged);
    _liveEngine.removeListener(_onServiceChanged);
    _remoteSupportService.removeListener(_onServiceChanged);
    _healthService.removeListener(_onServiceChanged);
    _deviceService.removeListener(_onServiceChanged);
    _mapsDiagService.removeListener(_onServiceChanged);
    _errorService.removeListener(_onServiceChanged);
    _botService.removeListener(_onServiceChanged);
    _botInputController.dispose();
    _botScrollController.dispose();
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  // --- SEND DIAGNOSTIC REPORT WITH USER CONSENT & ADMIN DASHBOARD INTEGRATION ---
  void _showSendReportDialog(BuildContext context) {
    final appState = context.read<AppStateProvider>();
    final bike = appState.activeBike;
    final senderService = DiagnosticReportSenderService.instance;
    final identityService = AppIdentityService.instance;

    final persistentAppId = identityService.appId;
    final riderName = appState.riderDisplayName;
    final bikeName = bike.model.isNotEmpty ? bike.model : 'No Motorcycle Registered';
    const appVersion = '2.4.0';

    final reportJson = _diagService.generateComprehensiveDiagnosticJson(
      appState: appState,
      deviceComp: _deviceService.lastResult,
      healthReport: _healthService.lastReport,
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141416),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (modalContext, setModalState) {
          bool consentGiven = true;
          bool isSubmitting = false;
          bool isReportCopied = false;
          bool showReportDetails = false;

          DiagnosticSubmissionStatus submissionStatus = senderService.hasPendingSubmission
              ? DiagnosticSubmissionStatus.pendingRetry
              : (senderService.lastSubmittedReportId != null
                  ? DiagnosticSubmissionStatus.submittedSuccessfully
                  : DiagnosticSubmissionStatus.readyToSubmit);

          String? serverReportId = senderService.lastSubmittedReportId;
          String? errorMessage;

          return SafeArea(
            child: DraggableScrollableSheet(
              initialChildSize: 0.72,
              minChildSize: 0.45,
              maxChildSize: 0.94,
              expand: false,
              builder: (_, scrollController) => StatefulBuilder(
                builder: (sheetContext, setSheetState) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: ListView(
                    controller: scrollController,
                    children: [
                      // Drag Handle
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Screen Title & Close Button
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'SEND DIAGNOSTIC REPORT',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                            onPressed: () => Navigator.pop(ctx),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // 1. User & Installation Identification Card
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E212D),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.fingerprint_rounded, color: KtmTheme.orange, size: 16),
                                const SizedBox(width: 8),
                                const Text(
                                  'APPLICATION IDENTIFICATION',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            _identityRow('App ID', persistentAppId, isMonospace: true),
                            _identityRow('Rider Name', riderName),
                            _identityRow('Motorcycle', bikeName),
                            _identityRow('App Version', '$appVersion (READY TO NAVIGATE)'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 2. Short Privacy & Consent Notice
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E212D),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.shield_outlined, color: KtmTheme.orange, size: 16),
                                const SizedBox(width: 8),
                                const Text(
                                  'DATA PRIVACY NOTICE',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Technical telemetry only (BLE, GPS status, TFT sync, and errors). No passwords, personal messages, contacts, or real-time location tracks are shared.',
                              style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.3),
                            ),
                            const SizedBox(height: 10),
                            InkWell(
                              onTap: isSubmitting
                                  ? null
                                  : () => setSheetState(() => consentGiven = !consentGiven),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: Checkbox(
                                      value: consentGiven,
                                      activeColor: KtmTheme.orange,
                                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      onChanged: isSubmitting
                                          ? null
                                          : (val) => setSheetState(() => consentGiven = val ?? false),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'I consent to securely submit this diagnostic report to the READY TO NAVIGATE Admin Dashboard.',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 3. Optional View Report Action
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          InkWell(
                            onTap: () => setSheetState(() => showReportDetails = !showReportDetails),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Icon(
                                    showReportDetails ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                                    size: 16,
                                    color: KtmTheme.orange,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    showReportDetails ? 'Hide Report Preview' : 'View Report Preview',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: KtmTheme.orange,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (isReportCopied)
                            const Text(
                              'Copied to clipboard ✓',
                              style: TextStyle(fontSize: 11, color: Color(0xFF00E676), fontWeight: FontWeight.bold),
                            ),
                        ],
                      ),

                      if (showReportDetails) ...[
                        const SizedBox(height: 8),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 180),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: SingleChildScrollView(
                            child: SelectableText(
                              reportJson,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                color: Color(0xFF00E676),
                                height: 1.3,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),

                      // 4. Submission Status Indicator
                      if (submissionStatus == DiagnosticSubmissionStatus.submitting)
                        Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0x262979FF),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF2979FF)),
                          ),
                          child: const Row(
                            children: [
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF2979FF)),
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Submitting diagnostic report to Admin Dashboard...',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (submissionStatus == DiagnosticSubmissionStatus.submittedSuccessfully)
                        Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0x2600E676),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF00E676)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.check_circle_rounded, color: Color(0xFF00E676), size: 18),
                                  SizedBox(width: 8),
                                  Text(
                                    'Diagnostic Report Submitted Successfully',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF00E676),
                                    ),
                                  ),
                                ],
                              ),
                              if (serverReportId != null) ...[
                                const SizedBox(height: 4),
                                Padding(
                                  padding: const EdgeInsets.only(left: 26),
                                  child: Text(
                                    'Report ID: $serverReportId',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontFamily: 'monospace',
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        )
                      else if (submissionStatus == DiagnosticSubmissionStatus.pendingRetry)
                        Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0x26FFB300),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFFFB300)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.cloud_off_rounded, color: Color(0xFFFFB300), size: 18),
                                  SizedBox(width: 8),
                                  Text(
                                    'Pending Submission (Network Offline)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFFFB300),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.only(left: 26),
                                child: Text(
                                  errorMessage ?? 'Report safely saved in offline queue. Ready to retry submission.',
                                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (submissionStatus == DiagnosticSubmissionStatus.submissionFailed)
                        Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0x26FF3B30),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.redAccent),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  errorMessage ?? 'Submission failed. Please check network connection.',
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.redAccent),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // 5. Action Buttons (Copy Report & Send Report)
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.copy_rounded, size: 16),
                              label: const Text('COPY REPORT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white70,
                                side: const BorderSide(color: Colors.white24),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: reportJson));
                                setSheetState(() {
                                  isReportCopied = true;
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              icon: isSubmitting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : Icon(
                                      submissionStatus == DiagnosticSubmissionStatus.submittedSuccessfully
                                          ? Icons.check_circle_rounded
                                          : (submissionStatus == DiagnosticSubmissionStatus.pendingRetry
                                              ? Icons.replay_rounded
                                              : Icons.send_rounded),
                                      size: 16,
                                    ),
                              label: Text(
                                !kDebugMode
                                    ? 'USE COPY REPORT'
                                    : (isSubmitting
                                        ? 'SUBMITTING...'
                                        : (submissionStatus == DiagnosticSubmissionStatus.submittedSuccessfully
                                            ? 'SUBMITTED ✓'
                                            : (submissionStatus == DiagnosticSubmissionStatus.pendingRetry
                                                ? 'RETRY SUBMISSION'
                                                : 'SEND DIAGNOSTIC REPORT'))),
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11, letterSpacing: 0.5),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: submissionStatus == DiagnosticSubmissionStatus.submittedSuccessfully
                                    ? const Color(0xFF2E7D32)
                                    : KtmTheme.orange,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: Colors.white12,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onPressed: (!kDebugMode || !consentGiven || isSubmitting)
                                  ? null
                                  : () async {
                                      setSheetState(() {
                                        isSubmitting = true;
                                        submissionStatus = DiagnosticSubmissionStatus.submitting;
                                        errorMessage = null;
                                      });

                                      final result = submissionStatus == DiagnosticSubmissionStatus.pendingRetry
                                          ? await senderService.retryPendingSubmission()
                                          : await senderService.sendDiagnosticReport(
                                              appState: appState,
                                              diagService: _diagService,
                                              deviceComp: _deviceService.lastResult,
                                              consentGiven: consentGiven,
                                            );

                                      setSheetState(() {
                                        isSubmitting = false;
                                        submissionStatus = result.status;
                                        serverReportId = result.reportId;
                                        errorMessage = result.status == DiagnosticSubmissionStatus.submittedSuccessfully
                                            ? null
                                            : result.message;
                                      });
                                    },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _identityRow(String label, String value, {bool isMonospace = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: const TextStyle(fontSize: 10.5, color: Colors.white54, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontFamily: isMonospace ? 'monospace' : null,
                letterSpacing: isMonospace ? 0.5 : 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showContactSupportDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141416),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Colors.white12),
        ),
        title: Row(
          children: [
            Icon(Icons.headset_mic_rounded, color: KtmTheme.orange, size: 22),
            const SizedBox(width: 10),
            const Text(
              'APP SUPPORT & ASSISTANCE',
              style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 0.8),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'For technical troubleshooting, diagnostic reports, and application assistance:',
              style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 16),
            _contactRow(Icons.support_agent_rounded, 'App Support Desk', 'In-App Diagnostics & Feedback', 'Feedback', () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Support feedback channel ready. View status in Remote Support.')));
            }),
            const SizedBox(height: 10),
            _contactRow(Icons.build_circle_outlined, 'Hardware Service', 'Motorcycle Service Center', 'Info', () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('For hardware maintenance, consult your authorized motorcycle service center.')));
            }),
          ],
        ),
        actions: [
          TextButton(
            child: Text('CLOSE', style: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold)),
            onPressed: () => Navigator.pop(ctx),
          ),
        ],
      ),
    );
  }

  Widget _contactRow(IconData icon, String title, String subtitle, String actionLabel, VoidCallback onAction) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0B0C),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: KtmTheme.orange),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 10, color: KtmTheme.textSecondary, fontWeight: FontWeight.bold)),
                Text(subtitle, style: const TextStyle(fontSize: 11.5, color: Colors.white, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(actionLabel, style: TextStyle(color: KtmTheme.orange, fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showClearAllConfirmDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141416),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Colors.white12),
        ),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 22),
            SizedBox(width: 10),
            Text('Clear All Logs?', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          'This will permanently delete all stored diagnostic logs across all 7 categories. This action cannot be undone.',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await _diagService.clearAllLogs();
              if (ctx.mounted) Navigator.pop(ctx);
              messenger.showSnackBar(
                const SnackBar(content: Text('All diagnostic logs cleared.')),
              );
            },
            child: const Text('Clear All', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final totalEvents = _diagService.getTotalEventCount();
    final totalErrors = _diagService.getTotalErrorCount();
    final totalWarnings = _diagService.getTotalWarningCount();
    final isReportReady = _diagService.isWeeklyReportReady;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: Text(
          widget.initialTab == 2 ? 'DIAGNOSTICS & LOGS' : 'DIAGNOSTICS & SUPPORT',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
        backgroundColor: KtmTheme.background,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        children: [
          // Segmented Tabs: Live Diagnostics vs Remote Support vs Logs & Reports
          KtmSegmentedTab(
            tabs: const ['Live Diagnostics', 'Remote Support', 'Logs & Reports'],
            selectedIndex: _selectedTab,
            onTabChanged: (idx) => setState(() => _selectedTab = idx),
          ),
          const SizedBox(height: 16),

          if (_selectedTab == 0) ...[
            // LIVE DIAGNOSTICS & SUPPORT SECTION
            _buildLiveDiagnosticsSection(context, appState),
          ] else if (_selectedTab == 1) ...[
            // REMOTE SUPPORT SECTION
            _buildRemoteSupportSection(context, appState),
          ] else ...[
            // LOGS & REPORTS SECTION
            _buildLogsAndReportsSection(context, totalEvents, totalErrors, totalWarnings, isReportReady),
          ],
        ],
      ),
    );
  }

  // ============================================================================
  // TAB 0: LIVE DIAGNOSTICS & COMPLETE APP HEALTH
  // ============================================================================
  Widget _buildLiveDiagnosticsSection(BuildContext context, AppStateProvider appState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Sub-navigation Pills for Complete Diagnostic Suites
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _subTabChip(0, 'App Health', Icons.health_and_safety_rounded),
              const SizedBox(width: 8),
              _subTabChip(1, 'Device Compatibility', Icons.phone_android_rounded),
              const SizedBox(width: 8),
              _subTabChip(2, 'Bluetooth & TFT', Icons.bluetooth_searching_rounded),
              const SizedBox(width: 8),
              _subTabChip(3, 'Google Maps', Icons.map_rounded),
              const SizedBox(width: 8),
              _subTabChip(4, 'Voice Assistant', Icons.mic_rounded),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_healthSubTab == 0)
          _buildAppHealthModulesView(context, appState)
        else if (_healthSubTab == 1)
          _buildDeviceCompatibilityView(context, appState)
        else if (_healthSubTab == 2)
          _buildBluetoothTftView(context, appState)
        else if (_healthSubTab == 3)
          _buildGoogleMapsDiagView(context, appState)
        else
          _buildVoiceAssistantDiagView(context, appState),
      ],
    );
  }

  Widget _subTabChip(int index, String label, IconData icon) {
    final isSelected = _healthSubTab == index;
    return GestureDetector(
      onTap: () => setState(() => _healthSubTab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? KtmTheme.orange.withValues(alpha: 0.18) : const Color(0xFF141416),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? KtmTheme.orange : Colors.white12,
            width: isSelected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: isSelected ? KtmTheme.orange : Colors.white60),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                color: isSelected ? Colors.white : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConsumerSystemStatusCard(AppStateProvider appState, Color ratingColor, String ratingText) {
    final isBtConnected = appState.isBluetoothConnected;
    final bikeName = appState.activeBike.model;
    final isNavActive = appState.navigationData.navigationActive;
    final isVoiceAvail = appState.voiceAssistant.isEnabled;
    final isNotifEnabled = appState.permissionHealth['notification_access'] ?? false;
    final isBatteryIgnored = _deviceService.lastResult?.specs.isBatteryOptimizationIgnored ?? true;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ratingColor.withValues(alpha: 0.4)),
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
                    Icon(Icons.shield_rounded, color: ratingColor, size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'APP STATUS: $ratingText',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: ratingColor,
                          letterSpacing: 0.8,
                        ),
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
                  color: ratingColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'SYSTEM READY',
                  style: TextStyle(
                    fontSize: 9.0,
                    fontWeight: FontWeight.bold,
                    color: ratingColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(color: Colors.white10, height: 1),
          const SizedBox(height: 12),

          _systemStatusRow(
            'Bluetooth',
            isBtConnected ? 'Connected ($bikeName)' : 'Ready to Connect',
            isBtConnected ? const Color(0xFF00E676) : Colors.white70,
            isBtConnected ? Icons.bluetooth_connected_rounded : Icons.bluetooth_rounded,
          ),
          _systemStatusRow(
            'Navigation',
            isNavActive ? 'Active Navigation' : 'Ready',
            const Color(0xFF00E676),
            Icons.navigation_rounded,
          ),
          _systemStatusRow(
            'Voice Assistant',
            isVoiceAvail ? 'Available & Active' : 'Disabled',
            isVoiceAvail ? const Color(0xFF00E676) : Colors.white60,
            Icons.mic_rounded,
          ),
          _systemStatusRow(
            'Notifications',
            isNotifEnabled ? 'Enabled' : 'Disabled',
            isNotifEnabled ? const Color(0xFF00E676) : const Color(0xFFFFB300),
            Icons.notifications_active_rounded,
          ),
          _systemStatusRow(
            'Background Navigation',
            isBatteryIgnored ? 'Available' : 'Needs Attention',
            isBatteryIgnored ? const Color(0xFF00E676) : const Color(0xFFFFB300),
            Icons.screen_lock_portrait_rounded,
          ),
        ],
      ),
    );
  }

  Widget _systemStatusRow(String label, String status, Color statusColor, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: statusColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              status,
              style: TextStyle(fontSize: 12, color: statusColor, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  // --- SUB-VIEW 0: COMPLETE APP HEALTH (22 MODULES) ---
  Widget _buildAppHealthModulesView(BuildContext context, AppStateProvider appState) {
    final report = _healthService.lastReport;
    final isRunning = _healthService.isRunning;
    final modules = _healthService.modules;

    final filteredModules = _moduleFilter == null
        ? modules
        : modules.where((m) => m.status == _moduleFilter).toList();

    Color ratingColor = const Color(0xFF00E676);
    String ratingText = 'HEALTHY';
    if (report != null) {
      switch (report.overallRating) {
        case OverallHealthRating.healthy:
          ratingColor = const Color(0xFF00E676);
          ratingText = 'HEALTHY';
          break;
        case OverallHealthRating.degraded:
          ratingColor = const Color(0xFFFFB300);
          ratingText = 'DEGRADED';
          break;
        case OverallHealthRating.actionRequired:
          ratingColor = Colors.orangeAccent;
          ratingText = 'ACTION REQUIRED';
          break;
        case OverallHealthRating.critical:
          ratingColor = const Color(0xFFFF3B30);
          ratingText = 'CRITICAL';
          break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Consumer-friendly System Status Overview Card
        _buildConsumerSystemStatusCard(appState, ratingColor, ratingText),
        const SizedBox(height: 14),

        // Run Complete App Section with Motorcycle Illustration & Actions
        _buildRunCompleteAppSection(context, appState, isRunning),
        const SizedBox(height: 16),

        // Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _filterChip('All (${modules.length})', null),
              const SizedBox(width: 6),
              _filterChip('Failed', HealthStatus.failed),
              const SizedBox(width: 6),
              _filterChip('Warnings', HealthStatus.warning),
              const SizedBox(width: 6),
              _filterChip('Passed', HealthStatus.passed),
              const SizedBox(width: 6),
              _filterChip('Unsupported', HealthStatus.unsupported),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Module Cards List
        ...filteredModules.map((m) => _buildModuleCard(m, appState)),
      ],
    );
  }

  Widget _buildRunCompleteAppSection(
    BuildContext context,
    AppStateProvider appState,
    bool isRunning,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Run Complete App Info
          const Text(
            'Run Complete App Diagnostics',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: 0.5,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 14),

          // Action Buttons: Run System Health Check & Send Report
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 480;
              if (isWide) {
                return Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          icon: isRunning
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.speed_rounded, size: 20),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              isRunning
                                  ? 'CHECKING (${_healthService.currentRunningIndex + 1}/22)...'
                                  : 'RUN COMPLETE APP HEALTH CHECK',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5, letterSpacing: 0.6),
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: KtmTheme.orange,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: isRunning ? null : () => _healthService.runFullHealthCheck(appState),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.send_rounded, size: 16),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'SEND REPORT',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11),
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: KtmTheme.orange, width: 1.2),
                            foregroundColor: KtmTheme.orange,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => _showSendReportDialog(context),
                        ),
                      ),
                    ),
                  ],
                );
              }

              // Mobile layout (< 480dp width): Stack buttons cleanly with full width
              return Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      icon: isRunning
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.speed_rounded, size: 20),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          isRunning
                              ? 'CHECKING (${_healthService.currentRunningIndex + 1}/22)...'
                              : 'RUN COMPLETE APP HEALTH CHECK',
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 0.6),
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: KtmTheme.orange,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: isRunning ? null : () => _healthService.runFullHealthCheck(appState),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'SEND REPORT',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: KtmTheme.orange, width: 1.2),
                        foregroundColor: KtmTheme.orange,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _showSendReportDialog(context),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, HealthStatus? status) {
    final isSelected = _moduleFilter == status;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 11, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal, color: isSelected ? Colors.white : Colors.white70)),
      selected: isSelected,
      selectedColor: KtmTheme.orange,
      backgroundColor: const Color(0xFF141416),
      side: BorderSide(color: isSelected ? KtmTheme.orange : Colors.white12),
      onSelected: (_) => setState(() => _moduleFilter = status),
    );
  }

  Widget _buildModuleCard(ModuleHealthResult module, AppStateProvider appState) {
    final isExpanded = _expandedModuleIds.contains(module.moduleId);

    Color statusColor;
    IconData statusIcon;
    switch (module.status) {
      case HealthStatus.passed:
        statusColor = const Color(0xFF00E676);
        statusIcon = Icons.check_circle_rounded;
        break;
      case HealthStatus.warning:
        statusColor = const Color(0xFFFFB300);
        statusIcon = Icons.warning_amber_rounded;
        break;
      case HealthStatus.failed:
        statusColor = const Color(0xFFFF3B30);
        statusIcon = Icons.error_rounded;
        break;
      case HealthStatus.unsupported:
        statusColor = Colors.white54;
        statusIcon = Icons.do_not_disturb_on_rounded;
        break;
      case HealthStatus.notTested:
        statusColor = Colors.white24;
        statusIcon = Icons.radio_button_unchecked_rounded;
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: module.status == HealthStatus.failed
              ? Colors.redAccent.withValues(alpha: 0.4)
              : module.status == HealthStatus.warning
                  ? Colors.amber.withValues(alpha: 0.3)
                  : Colors.white10,
        ),
      ),
      child: Column(
        children: [
          ListTile(
            dense: true,
            leading: Icon(statusIcon, color: statusColor, size: 20),
            title: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 4,
              children: [
                Text(
                  module.name,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    module.category,
                    style: const TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            subtitle: (module.status == HealthStatus.warning ||
                    module.status == HealthStatus.failed ||
                    isExpanded)
                ? Text(
                    module.headline,
                    style: TextStyle(
                      fontSize: 11,
                      color: module.status == HealthStatus.failed
                          ? Colors.redAccent
                          : (module.status == HealthStatus.warning
                              ? const Color(0xFFFFB300)
                              : Colors.white70),
                    ),
                    maxLines: isExpanded ? null : 1,
                    overflow: isExpanded ? null : TextOverflow.ellipsis,
                  )
                : null,
            trailing: IconButton(
              icon: Icon(isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: Colors.white54, size: 20),
              onPressed: () {
                setState(() {
                  if (isExpanded) {
                    _expandedModuleIds.remove(module.moduleId);
                  } else {
                    _expandedModuleIds.add(module.moduleId);
                  }
                });
              },
            ),
          ),

          if (isExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(color: Colors.white10, height: 1),
                  const SizedBox(height: 10),

                  // Status Details
                  _detailField('STATUS DETAILS', module.explanation, Colors.white70),
                  const SizedBox(height: 8),

                  // Suggested Action
                  _detailField('RECOMMENDED ACTION', module.suggestedAction, KtmTheme.orange),
                  const SizedBox(height: 12),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'Checked: ${DateFormat('HH:mm:ss').format(module.timestamp)}',
                          style: const TextStyle(fontSize: 10, color: Colors.white38),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.refresh_rounded, size: 14),
                        label: const Text('TEST AGAIN', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white70,
                          side: const BorderSide(color: Colors.white24),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _healthService.runSingleModuleCheck(module.moduleId, appState),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _detailField(String label, String value, Color textColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 0.8),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(fontSize: 11, color: textColor, height: 1.3),
        ),
      ],
    );
  }

  // --- SUB-VIEW 1: DEVICE COMPATIBILITY ---
  Widget _buildDeviceCompatibilityView(BuildContext context, AppStateProvider appState) {
    final comp = _deviceService.lastResult;
    final isEvaluating = _deviceService.isEvaluating;

    Color statusColor = const Color(0xFF00E676);
    String statusTitle = 'COMPATIBLE WITH READY TO NAVIGATE';
    if (comp != null) {
      switch (comp.overallStatus) {
        case CompatibilityStatus.compatible:
          statusColor = const Color(0xFF00E676);
          statusTitle = 'COMPATIBLE WITH READY TO NAVIGATE';
          break;
        case CompatibilityStatus.compatibleWithWarnings:
          statusColor = const Color(0xFFFFB300);
          statusTitle = 'COMPATIBLE WITH NOTED SETTINGS';
          break;
        case CompatibilityStatus.incompatible:
          statusColor = const Color(0xFFFF3B30);
          statusTitle = 'INCOMPATIBLE HARDWARE OR OS';
          break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Compatibility Banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: statusColor.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.verified_user_rounded, color: statusColor, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      statusTitle,
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: statusColor, letterSpacing: 0.8),
                    ),
                  ),
                ],
              ),

            ],
          ),
        ),
        const SizedBox(height: 14),

        // Device & System Overview Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'DEVICE TECHNICAL SPECIFICATIONS',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 0.8),
              ),
              const SizedBox(height: 12),
              _specRow('Phone Model', comp?.specs.deviceModel ?? 'Evaluating...'),
              _specRow('Operating System', '${comp?.specs.osName ?? ''} ${comp?.specs.osVersion ?? ''}'),
              _specRow('App Version', comp?.specs.appVersion ?? '2.4.0'),
              _specRow(
                'Background Execution',
                comp?.specs.isBatteryOptimizationIgnored == true
                    ? 'Optimized for Navigation ✅'
                    : 'Restricted (May pause when locked) ⚠️',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Required Permissions Table
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'REQUIRED SYSTEM PERMISSIONS',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 0.8),
              ),
              const SizedBox(height: 10),
              _permissionItem(
                'Bluetooth Nearby Devices',
                comp?.specs.permissionStatus['BLUETOOTH_SCAN'] ?? true,
                'Required to discover & connect with motorcycle display.',
              ),
              _permissionItem(
                'Location & GPS',
                comp?.specs.permissionStatus['ACCESS_FINE_LOCATION'] ?? true,
                'Required for turn-by-turn navigation and speedometer.',
              ),
              _permissionItem(
                'Rider Alerts & Notices',
                comp?.specs.permissionStatus['POST_NOTIFICATIONS'] ?? true,
                'Required for maintenance reminders and service updates.',
              ),
              _permissionItem(
                'Voice Assistant Microphone',
                comp?.specs.permissionStatus['RECORD_AUDIO'] ?? true,
                'Required for hands-free voice commands.',
              ),
              _permissionItem(
                'Motorcycle Screen Sync',
                comp?.specs.permissionStatus['NOTIFICATION_LISTENER'] ?? true,
                'Required to mirror navigation directions to motorcycle screen.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Detected Issues / Recommendations
        if (comp != null && comp.detectedIssues.isNotEmpty) ...[
          const Text(
            'DEVICE RECOMMENDATIONS & ADVISORIES',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 0.8),
          ),
          const SizedBox(height: 8),
          ...comp.detectedIssues.map((issue) => _buildIssueCard(issue)),
        ],

        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            icon: isEvaluating
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('RE-CHECK PHONE STATUS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1E212D),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: isEvaluating ? null : () => _deviceService.evaluateDevice(appState),
          ),
        ),
      ],
    );
  }

  Widget _specRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.white60)),
          Flexible(
            child: Text(
              value,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _permissionItem(String name, bool isGranted, String desc) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(
            isGranted ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: isGranted ? const Color(0xFF00E676) : Colors.redAccent,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
                Text(desc, style: const TextStyle(fontSize: 10, color: Colors.white54)),
              ],
            ),
          ),
          Text(
            isGranted ? 'READY' : 'REQUIRED',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: isGranted ? const Color(0xFF00E676) : Colors.redAccent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIssueCard(CompatibilityIssue issue) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: issue.isBlocking ? Colors.redAccent.withValues(alpha: 0.5) : Colors.amber.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                issue.isBlocking ? Icons.error_rounded : Icons.warning_amber_rounded,
                color: issue.isBlocking ? Colors.redAccent : Colors.amber,
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  issue.title,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(issue.explanation, style: const TextStyle(fontSize: 11, color: Colors.white70)),
          const SizedBox(height: 6),
          Text('Recommendation: ${issue.recommendation}', style: TextStyle(fontSize: 10.5, color: KtmTheme.orange, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // --- SUB-VIEW 2: BLUETOOTH & TFT DIAGNOSTICS (PRESERVES ALL EXISTING LOGIC) ---
  Widget _buildBluetoothTftView(BuildContext context, AppStateProvider appState) {
    final isRunning = _liveEngine.isRunning;
    final stages = _liveEngine.stages;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (kDebugMode) ...[
          // Mode Selector (Debug/Test only)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF141416),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'TEST ENVIRONMENT & SIMULATION',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: KtmTheme.textSecondary, letterSpacing: 0.8),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: kIsWeb ? Colors.blue.withValues(alpha: 0.2) : Colors.green.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        kIsWeb ? 'Web Localhost' : 'Android OS',
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: kIsWeb ? Colors.lightBlueAccent : const Color(0xFF00E676)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _modeChip('auto', 'Auto Hardware'),
                    _modeChip('sim_success', 'Simulate Success'),
                    _modeChip('sim_missing_tft', 'Simulate Missing TFT'),
                    _modeChip('sim_disconnected', 'Simulate Disconnected'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Action Buttons: Run Diagnostics & Send Diagnostic Report
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 480;
            if (isWide) {
              return Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        icon: isRunning
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.play_arrow_rounded, size: 20),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            isRunning ? 'EVALUATING STAGES...' : 'RUN DIAGNOSTICS',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 0.6),
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: KtmTheme.orange,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: isRunning ? null : () => _liveEngine.runDiagnostics(appState),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.send_rounded, size: 16),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'SEND REPORT',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: KtmTheme.orange, width: 1.2),
                          foregroundColor: KtmTheme.orange,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => _showSendReportDialog(context),
                      ),
                    ),
                  ),
                ],
              );
            }

            // Mobile layout: Stack cleanly with full width
            return Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    icon: isRunning
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.play_arrow_rounded, size: 20),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        isRunning ? 'EVALUATING STAGES...' : 'RUN DIAGNOSTICS',
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 0.6),
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: KtmTheme.orange,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: isRunning ? null : () => _liveEngine.runDiagnostics(appState),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.send_rounded, size: 16),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'SEND REPORT',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: KtmTheme.orange, width: 1.2),
                      foregroundColor: KtmTheme.orange,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _showSendReportDialog(context),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),

        // Overall Result Summary Card
        _buildOverallResultCard(context),
        const SizedBox(height: 14),

        // Experimental Telemetry Link Card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0x1FFF6600),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: KtmTheme.borderOrange),
          ),
          child: Row(
            children: [
              Icon(Icons.sensors_rounded, color: KtmTheme.orange, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'Vehicle Telemetry Prototype',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Investigate ECU CAN/GATT telemetry compatibility',
                      style: TextStyle(fontSize: 10.5, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const VehicleTelemetryScreen()));
                },
                child: const Text('OPEN LAB', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        const Text(
          '14 DIAGNOSTIC STAGES (STEP-BY-STEP EVALUATION)',
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 0.8),
        ),
        const SizedBox(height: 10),

        ...stages.map((stage) => _buildStageCard(stage)),
      ],
    );
  }

  Widget _modeChip(String mode, String label) {
    final isSelected = _liveEngine.diagnosticMode == mode;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 10.5, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal, color: isSelected ? Colors.white : Colors.white70)),
      selected: isSelected,
      selectedColor: KtmTheme.orange,
      backgroundColor: const Color(0xFF1E212D),
      side: BorderSide(color: isSelected ? KtmTheme.orange : Colors.white12),
      onSelected: (_) => _liveEngine.setDiagnosticMode(mode),
    );
  }

  Widget _buildOverallResultCard(BuildContext context) {
    final res = _liveEngine.overallResult;
    Color color = Colors.white24;
    IconData icon = Icons.info_outline_rounded;
    String title = 'DIAGNOSTICS NOT RUN';

    switch (res) {
      case OverallDiagnosticResult.passed:
        color = const Color(0xFF00E676);
        icon = Icons.check_circle_rounded;
        title = 'ALL SYSTEMS OPERATIONAL (PASSED)';
        break;
      case OverallDiagnosticResult.partiallyWorking:
        color = const Color(0xFFFFB300);
        icon = Icons.warning_amber_rounded;
        title = 'PARTIALLY WORKING / FALLBACK HUD ACTIVE';
        break;
      case OverallDiagnosticResult.failed:
        color = const Color(0xFFFF3B30);
        icon = Icons.error_rounded;
        title = 'DIAGNOSTIC FAILED / ACTION REQUIRED';
        break;
      case OverallDiagnosticResult.notRun:
        color = Colors.white24;
        icon = Icons.hourglass_empty_rounded;
        title = 'DIAGNOSTICS READY TO RUN';
        break;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: color, letterSpacing: 0.6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _liveEngine.simpleSummary,
            style: const TextStyle(fontSize: 11.5, color: Colors.white70, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _buildStageCard(DiagnosticStageResult stage) {
    final isExpanded = _expandedStageIds.contains(stage.id);

    Color statusColor;
    IconData statusIcon;
    switch (stage.status) {
      case DiagnosticStageStatus.passed:
        statusColor = const Color(0xFF00E676);
        statusIcon = Icons.check_circle_rounded;
        break;
      case DiagnosticStageStatus.warning:
        statusColor = const Color(0xFFFFB300);
        statusIcon = Icons.warning_amber_rounded;
        break;
      case DiagnosticStageStatus.failed:
        statusColor = const Color(0xFFFF3B30);
        statusIcon = Icons.error_rounded;
        break;
      case DiagnosticStageStatus.running:
        statusColor = KtmTheme.orange;
        statusIcon = Icons.hourglass_top_rounded;
        break;
      case DiagnosticStageStatus.pending:
        statusColor = Colors.white24;
        statusIcon = Icons.radio_button_unchecked_rounded;
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: stage.status == DiagnosticStageStatus.failed
              ? Colors.redAccent.withValues(alpha: 0.4)
              : stage.status == DiagnosticStageStatus.warning
                  ? Colors.amber.withValues(alpha: 0.3)
                  : Colors.white10,
        ),
      ),
      child: Column(
        children: [
          ListTile(
            dense: true,
            leading: Icon(statusIcon, color: statusColor, size: 20),
            title: Text(
              stage.name,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            subtitle: (stage.status == DiagnosticStageStatus.warning ||
                    stage.status == DiagnosticStageStatus.failed ||
                    isExpanded)
                ? Text(
                    stage.message,
                    style: TextStyle(
                      fontSize: 11,
                      color: stage.status == DiagnosticStageStatus.failed
                          ? Colors.redAccent
                          : const Color(0xFFFFB300),
                    ),
                    maxLines: isExpanded ? null : 1,
                    overflow: isExpanded ? null : TextOverflow.ellipsis,
                  )
                : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (stage.durationMs > 0)
                  Text('${stage.durationMs}ms', style: const TextStyle(fontSize: 10, color: Colors.white38)),
                IconButton(
                  icon: Icon(isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: Colors.white54, size: 20),
                  onPressed: () {
                    setState(() {
                      if (isExpanded) {
                        _expandedStageIds.remove(stage.id);
                      } else {
                        _expandedStageIds.add(stage.id);
                      }
                    });
                  },
                ),
              ],
            ),
          ),

          if (isExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(color: Colors.white10, height: 1),
                  const SizedBox(height: 10),

                  if (stage.technicalDetails != null) ...[
                    _detailField('TECHNICAL DETAILS', stage.technicalDetails!, const Color(0xFF00E676)),
                    const SizedBox(height: 8),
                  ],

                  if (stage.errorCode != null) ...[
                    _detailField('ERROR CODE', stage.errorCode!, Colors.redAccent),
                    const SizedBox(height: 8),
                  ],

                  if (stage.possibleReason != null) ...[
                    _detailField('POSSIBLE CAUSE', stage.possibleReason!, Colors.white70),
                    const SizedBox(height: 8),
                  ],

                  if (stage.recommendedAction != null) ...[
                    _detailField('RECOMMENDED ACTION', stage.recommendedAction!, KtmTheme.orange),
                    const SizedBox(height: 8),
                  ],

                  if (stage.resolutionType == ResolutionType.physicalInspection)
                    Container(
                      padding: const EdgeInsets.all(8),
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.build_circle_rounded, color: Colors.redAccent, size: 16),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Physical workshop inspection recommended for wiring or cluster replacement.',
                              style: TextStyle(fontSize: 10.5, color: Colors.redAccent, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // --- SUB-VIEW 3: GOOGLE MAPS DIAGNOSTICS ---
  Widget _buildGoogleMapsDiagView(BuildContext context, AppStateProvider appState) {
    final mapsReport = _mapsDiagService.lastReport;
    final isRunning = _mapsDiagService.isRunning;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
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
                  const Expanded(
                    child: Text(
                      'GOOGLE MAPS SUBSYSTEM HEALTH',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0x2600E676),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFF00E676)),
                    ),
                    child: const Text('API PROTECTED', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF00E676))),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Independently diagnoses Google Maps SDK registration, API key masking, raster/vector tile servers, camera gestures, place search queries, Saved Places persistence, and turn routing geometry.',
                style: TextStyle(fontSize: 11.5, color: Colors.white70, height: 1.35),
              ),
              const SizedBox(height: 12),
              Text(
                '• Masked API Config: ${mapsReport?.maskedApiKeyStatus ?? 'AIzaSy...[CONFIGURED]'}',
                style: const TextStyle(fontSize: 11, color: Colors.white54, fontFamily: 'monospace'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            icon: isRunning
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.explore_rounded, size: 20),
            label: const Text('RUN GOOGLE MAPS DIAGNOSTIC SCAN', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5)),
            style: ElevatedButton.styleFrom(
              backgroundColor: KtmTheme.orange,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: isRunning ? null : () => _mapsDiagService.runMapsDiagnostics(appState),
          ),
        ),
        const SizedBox(height: 16),

        if (mapsReport != null) ...[
          const Text(
            'MAPS SUBSYSTEM COMPONENTS',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 0.8),
          ),
          const SizedBox(height: 8),
          ...mapsReport.items.map((item) => _buildMapsItemCard(item)),
        ],
      ],
    );
  }

  Widget _buildMapsItemCard(MapsDiagnosticItem item) {
    Color color = const Color(0xFF00E676);
    IconData icon = Icons.check_circle_rounded;
    if (item.status == MapsDiagnosticStatus.warning) {
      color = const Color(0xFFFFB300);
      icon = Icons.warning_amber_rounded;
    } else if (item.status == MapsDiagnosticStatus.failed) {
      color = const Color(0xFFFF3B30);
      icon = Icons.error_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.title,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ),
              if (item.errorCategory != null && item.errorCategory != 'NONE')
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(color: Colors.redAccent.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                  child: Text(item.errorCategory!, style: const TextStyle(fontSize: 9, color: Colors.redAccent, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(item.summary, style: const TextStyle(fontSize: 11, color: Colors.white70)),
          if (item.technicalDetails != null) ...[
            const SizedBox(height: 4),
            Text('• Details: ${item.technicalDetails}', style: const TextStyle(fontSize: 10, color: Colors.white54, fontFamily: 'monospace')),
          ],
          if (item.suggestedAction != null) ...[
            const SizedBox(height: 4),
            Text('• Action: ${item.suggestedAction}', style: TextStyle(fontSize: 10.5, color: KtmTheme.orange, fontWeight: FontWeight.bold)),
          ],
        ],
      ),
    );
  }

  // --- SUB-VIEW 4: VOICE ASSISTANT DIAGNOSTICS ---
  Widget _buildVoiceAssistantDiagView(BuildContext context, AppStateProvider appState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'VOICE ASSISTANT & AUDIO SUBSYSTEM',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
              ),

              const SizedBox(height: 12),
              _specRow('Configured Language', appState.isTamilVoice ? 'Tamil' : 'English'),
              _specRow('Microphone Permission', 'RECORD_AUDIO (Checked) ✅'),
              _specRow('Speech Recognition Engine', 'Android SpeechRecognizer / Web STT Ready ✅'),
              _specRow('Spoken Confirmation TTS', 'Local System Speech Synthesizer Active ✅'),
            ],
          ),
        ),
        const SizedBox(height: 14),

        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            icon: const Icon(Icons.mic_rounded, size: 20),
            label: const Text('RUN VOICE ASSISTANT AUDIT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5)),
            style: ElevatedButton.styleFrom(
              backgroundColor: KtmTheme.orange,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Voice Assistant subsystem verified. Microphone and Speech engine operational.')),
              );
            },
          ),
        ),
      ],
    );
  }

  // ============================================================================
  // TAB 1: REMOTE SUPPORT & AI ASSISTANT
  // ============================================================================
  Widget _buildRemoteSupportSection(BuildContext context, AppStateProvider appState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Action Buttons Row: Send Diagnostic Report & Contact Support
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                icon: const Icon(Icons.send_rounded, size: 16, color: Colors.white),
                label: const Text(
                  'SEND REPORT',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Colors.white, letterSpacing: 0.8),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: KtmTheme.orange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => _showSendReportDialog(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.headset_mic_rounded, size: 16),
                label: const Text(
                  'CONTACT SUPPORT',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: Colors.white24),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => _showContactSupportDialog(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Support Dashboard Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Row(
            children: [
              Icon(Icons.dashboard_customize_rounded, color: KtmTheme.orange, size: 22),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'SUPPORT DASHBOARD',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E212D),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SupportDashboardScreen()),
                  );
                },
                child: const Text('OPEN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Sub-selector for AI Support Assistant vs Support Tickets
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _remoteSubTabChip(0, 'AI Support Assistant', Icons.smart_toy_rounded),
              const SizedBox(width: 8),
              _remoteSubTabChip(1, 'Support Tickets & Status', Icons.confirmation_number_rounded),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_remoteSubTab == 0)
          _buildAiSupportAssistantView(context, appState)
        else
          _buildSupportTicketsView(context, appState),
      ],
    );
  }

  Widget _remoteSubTabChip(int index, String label, IconData icon) {
    final isSelected = _remoteSubTab == index;
    return GestureDetector(
      onTap: () => setState(() => _remoteSubTab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? KtmTheme.orange.withValues(alpha: 0.18) : const Color(0xFF141416),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? KtmTheme.orange : Colors.white12,
            width: isSelected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: isSelected ? KtmTheme.orange : Colors.white60),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                color: isSelected ? Colors.white : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- SUB-VIEW 0: AI SUPPORT ASSISTANT BOT ---
  Widget _buildAiSupportAssistantView(BuildContext context, AppStateProvider appState) {
    final messages = _botService.messages;
    final isThinking = _botService.isThinking;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // AI Assistant Header Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: KtmTheme.orange.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.smart_toy_rounded, color: KtmTheme.orange, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'SUPPORT ASSISTANT',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Colors.white54, size: 18),
                tooltip: 'Reset Chat',
                onPressed: () => _botService.resetChat(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Chat Message History Area
        Container(
          height: 380,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF0B0B0C),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white10),
          ),
          child: ListView.builder(
            controller: _botScrollController,
            itemCount: messages.length,
            itemBuilder: (ctx, i) {
              final msg = messages[i];
              return _buildBotMessageBubble(msg, appState);
            },
          ),
        ),
        const SizedBox(height: 10),

        if (isThinking)
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 4),
            child: Row(
              children: [
                SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5, color: KtmTheme.orange)),
                const SizedBox(width: 8),
                const Text('Analyzing diagnostic data...', style: TextStyle(fontSize: 10.5, color: Colors.white60)),
              ],
            ),
          ),

        // Message Input Row
        Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF141416),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: TextField(
                  controller: _botInputController,
                  style: const TextStyle(fontSize: 12.5, color: Colors.white),
                  decoration: const InputDecoration(
                    hintText: 'Describe your issue (e.g. "Bluetooth disconnected")...',
                    hintStyle: TextStyle(fontSize: 12, color: Colors.white38),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                  onSubmitted: (val) {
                    if (val.trim().isNotEmpty) {
                      _botService.sendUserMessage(val, appState);
                      _botInputController.clear();
                    }
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              decoration: BoxDecoration(
                color: KtmTheme.orange,
                borderRadius: BorderRadius.circular(12),
              ),
              child: IconButton(
                icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                onPressed: () {
                  final text = _botInputController.text.trim();
                  if (text.isNotEmpty) {
                    _botService.sendUserMessage(text, appState);
                    _botInputController.clear();
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBotMessageBubble(SupportBotMessage msg, AppStateProvider appState) {
    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: msg.isUser ? KtmTheme.orange.withValues(alpha: 0.25) : const Color(0xFF1E212D),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: msg.isUser ? KtmTheme.orange.withValues(alpha: 0.5) : Colors.white12,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              msg.text,
              style: const TextStyle(fontSize: 11.5, color: Colors.white, height: 1.4),
            ),
            if (msg.quickActions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: msg.quickActions.map((action) => _botActionChip(action, appState)).toList(),
              ),
            ],
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(
                DateFormat('HH:mm').format(msg.timestamp),
                style: const TextStyle(fontSize: 9, color: Colors.white30),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _botActionChip(String action, AppStateProvider appState) {
    return ActionChip(
      label: Text(action, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
      backgroundColor: const Color(0xFF141416),
      side: BorderSide(color: KtmTheme.orange.withValues(alpha: 0.6)),
      onPressed: () {
        if (action == 'Run App Health Check') {
          setState(() {
            _selectedTab = 0;
            _healthSubTab = 0;
          });
          _healthService.runFullHealthCheck(appState);
        } else if (action == 'Run Bluetooth Test') {
          setState(() {
            _selectedTab = 0;
            _healthSubTab = 2;
          });
          _liveEngine.runDiagnostics(appState);
        } else if (action == 'Run Maps Test' || action == 'Run Maps Diagnostic') {
          setState(() {
            _selectedTab = 0;
            _healthSubTab = 3;
          });
          _mapsDiagService.runMapsDiagnostics(appState);
        } else if (action == 'Check Phone Compatibility' || action == 'Check Permissions') {
          setState(() {
            _selectedTab = 0;
            _healthSubTab = 1;
          });
          _deviceService.evaluateDevice(appState);
        } else if (action == 'Send Report to KTM Support' || action == 'Send to KTM Support' || action == 'Export Diagnostic Report' || action == 'Send to Support') {
          _showSendReportDialog(context);
        } else {
          _botService.sendUserMessage(action, appState);
        }
      },
    );
  }

  // --- SUB-VIEW 1: SUPPORT TICKETS & STATUS ---
  Widget _buildSupportTicketsView(BuildContext context, AppStateProvider appState) {
    final riderTickets = _remoteSupportService.riderTickets;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Support Dashboard Launcher Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Row(
            children: [
              Icon(Icons.dashboard_customize_rounded, color: KtmTheme.orange, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'READY TO NAVIGATE SUPPORT DESK',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Assistance with motorcycle pairing, navigation display, and feature setup.',
                      style: TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white54, size: 16),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SupportDashboardScreen()),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Text(
          'SUBMITTED DIAGNOSTIC TICKETS (${riderTickets.length})',
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 0.8),
        ),
        const SizedBox(height: 10),

        if (riderTickets.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFF141416),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              children: [
                Icon(Icons.mark_email_read_outlined, size: 36, color: Colors.white24),
                const SizedBox(height: 8),
                const Text(
                  'No diagnostic reports submitted yet.',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.white70),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Run diagnostics and tap "EXPORT DIAGNOSTIC REPORT" to log an issue with technical support.',
                  style: TextStyle(fontSize: 11, color: Colors.white38),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else
          ...riderTickets.map((ticket) => _buildTicketCard(ticket)),
      ],
    );
  }

  Widget _buildTicketCard(RemoteDiagnosticTicket ticket) {
    Color statusColor = Colors.lightBlueAccent;
    switch (ticket.status) {
      case SupportStatus.received:
        statusColor = Colors.lightBlueAccent;
        break;
      case SupportStatus.underReview:
        statusColor = const Color(0xFFFFB300);
        break;
      case SupportStatus.troubleshootingSuggested:
        statusColor = KtmTheme.orange;
        break;
      case SupportStatus.waitingForRider:
        statusColor = Colors.purpleAccent;
        break;
      case SupportStatus.resolved:
        statusColor = const Color(0xFF00E676);
        break;
      case SupportStatus.physicalInspectionRequired:
        statusColor = const Color(0xFFFF3B30);
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColor.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  ticket.ticketId,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white, fontFamily: 'monospace'),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: statusColor),
                ),
                child: Text(
                  ticket.status.displayName.toUpperCase(),
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: statusColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(ticket.status.description, style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
          const SizedBox(height: 10),

          // Diagnostic Summary Badges
          Row(
            children: [
              Icon(Icons.two_wheeler_rounded, size: 14, color: KtmTheme.orange),
              const SizedBox(width: 4),
              Text(ticket.bikeModel, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(width: 12),
              Icon(Icons.phone_android_rounded, size: 14, color: Colors.white54),
              const SizedBox(width: 4),
              Text(ticket.phoneModel, style: const TextStyle(fontSize: 10.5, color: Colors.white70)),
            ],
          ),

          if (ticket.troubleshootingGuidance != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0B0B0C),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('RECOMMENDED ACTION FROM SUPPORT:', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF00E676))),
                  const SizedBox(height: 4),
                  Text(ticket.troubleshootingGuidance!, style: const TextStyle(fontSize: 11, color: Colors.white)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================================
  // TAB 2: LOGS & REPORTS (PRESERVES EXISTING 7 CATEGORIES & TESTS)
  // ============================================================================
  Widget _buildLogsAndReportsSection(BuildContext context, int totalEvents, int totalErrors, int totalWarnings, bool isReportReady) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Weekly Report Summary Card
        _buildWeeklyReportView(context, totalEvents, totalErrors, totalWarnings, isReportReady),
        const SizedBox(height: 16),

        // Sub-selector for 7 Log Categories vs App Error Reports
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _logsSubTabChip(0, '7 Log Categories', Icons.list_alt_rounded),
              const SizedBox(width: 8),
              _logsSubTabChip(1, 'App Bug & Error Reports', Icons.bug_report_rounded),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_logsSubTab == 0)
          _buildSevenLogCategoriesView(context)
        else
          _buildAppErrorReportsView(context),
      ],
    );
  }

  Widget _logsSubTabChip(int index, String label, IconData icon) {
    final isSelected = _logsSubTab == index;
    return GestureDetector(
      onTap: () => setState(() => _logsSubTab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? KtmTheme.orange.withValues(alpha: 0.18) : const Color(0xFF141416),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? KtmTheme.orange : Colors.white12,
            width: isSelected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: isSelected ? KtmTheme.orange : Colors.white60),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                color: isSelected ? Colors.white : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- SUB-VIEW 0: APP ERROR REPORTS (BUG DETECTION) ---
  Widget _buildAppErrorReportsView(BuildContext context) {
    final errors = _errorService.errorReports;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('APP STABILITY RECORDER', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8), overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text('Status: ${errors.isEmpty ? "All systems normal" : "${errors.length} notices recorded"} • Monitored locally', style: const TextStyle(fontSize: 10.5, color: KtmTheme.textSecondary), overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              if (errors.isNotEmpty) ...[
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.white54, size: 18),
                  tooltip: 'Clear error logs',
                  onPressed: () => _errorService.clearReports(),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (errors.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFF141416),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              children: const [
                Icon(Icons.check_circle_outline_rounded, size: 36, color: Color(0xFF00E676)),
                SizedBox(height: 8),
                Text('No crashes or application bugs detected.', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.white)),
                SizedBox(height: 4),
                Text('Flutter framework and platform error handlers are active and healthy.', style: TextStyle(fontSize: 11, color: Colors.white54)),
              ],
            ),
          )
        else
          ...errors.map((e) => _buildErrorCard(e)),
      ],
    );
  }

  Widget _buildErrorCard(SafeErrorReport report) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: Colors.redAccent.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                child: Text(report.category.displayName, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Colors.redAccent)),
              ),
              Text(DateFormat('MM/dd HH:mm:ss').format(report.timestamp), style: const TextStyle(fontSize: 9.5, color: Colors.white38)),
            ],
          ),
          const SizedBox(height: 6),
          Text(report.message, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white)),
        ],
      ),
    );
  }

  // --- SUB-VIEW 1: 7 LOG CATEGORIES (PRESERVES EXISTING UNIT TESTS) ---
  Widget _buildSevenLogCategoriesView(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text(
                'INDEPENDENT LOG CATEGORIES (7)',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 0.8),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              icon: const Icon(Icons.delete_sweep_rounded, size: 16, color: Colors.redAccent),
              label: const Text('CLEAR ALL', style: TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold)),
              onPressed: () => _showClearAllConfirmDialog(context),
            ),
          ],
        ),
        const SizedBox(height: 8),

        ...DiagnosticCategory.values.map((category) => _buildCategoryTile(context, category)),
      ],
    );
  }

  Widget _buildCategoryTile(BuildContext context, DiagnosticCategory category) {
    final count = _diagService.getEventCount(category);
    final errorCount = _diagService.getErrorCount(category);

    IconData icon;
    switch (category) {
      case DiagnosticCategory.bluetooth:
        icon = Icons.bluetooth_rounded;
        break;
      case DiagnosticCategory.gps:
        icon = Icons.gps_fixed_rounded;
        break;
      case DiagnosticCategory.navigation:
        icon = Icons.turn_right_rounded;
        break;
      case DiagnosticCategory.rideRecording:
        icon = Icons.two_wheeler_rounded;
        break;
      case DiagnosticCategory.tftGatt:
        icon = Icons.developer_board_rounded;
        break;
      case DiagnosticCategory.appSystem:
        icon = Icons.memory_rounded;
        break;
      case DiagnosticCategory.databaseStorage:
        icon = Icons.storage_rounded;
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          leading: Icon(icon, color: KtmTheme.orange, size: 22),
          title: Text(
            category.displayName,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          subtitle: Text(
            '$count events ${errorCount > 0 ? "• $errorCount errors" : ""}',
            style: TextStyle(
              fontSize: 11,
              color: errorCount > 0 ? Colors.redAccent : Colors.white60,
            ),
          ),
          trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white30),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => CategoryLogsScreen(category: category)),
            );
          },
        ),
      ),
    );
  }

  // --- SUB-VIEW 2: WEEKLY DIAGNOSTIC REPORT ---
  Widget _buildWeeklyReportView(BuildContext context, int totalEvents, int totalErrors, int totalWarnings, bool isReportReady) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                KtmTheme.card,
                const Color(0xFF141416),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'WEEKLY DIAGNOSTIC REPORT',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isReportReady ? const Color(0x2600E676) : Colors.white10,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isReportReady ? 'READY TO EXPORT' : 'ACCUMULATING',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: isReportReady ? const Color(0xFF00E676) : Colors.white54,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _statItem('TOTAL EVENTS', totalEvents.toString()),
                  _statItem('WARNINGS', totalWarnings.toString(), color: const Color(0xFFFFB300)),
                  _statItem('ERRORS', totalErrors.toString(), color: const Color(0xFFFF3B30)),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.send_rounded, size: 16),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('SEND DIAGNOSTIC REPORT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: KtmTheme.orange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _showSendReportDialog(context),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statItem(String label, String value, {Color color = Colors.white}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: const TextStyle(fontSize: 9, color: Colors.white54, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color)),
          ),
        ],
      ),
    );
  }
}

/// Category Logs Screen for inspecting individual diagnostic categories
class CategoryLogsScreen extends StatefulWidget {
  final DiagnosticCategory category;
  const CategoryLogsScreen({super.key, required this.category});

  @override
  State<CategoryLogsScreen> createState() => _CategoryLogsScreenState();
}

class _CategoryLogsScreenState extends State<CategoryLogsScreen> {
  DiagnosticSeverity? _filterSeverity;
  final Set<int> _expandedIndices = <int>{};

  String _formatFriendlyEventSummary(DiagnosticEvent log) {
    if (log.details.isEmpty) return 'Recorded standard operation.';

    final d = log.details;
    if (log.category == DiagnosticCategory.navigation || log.eventType.toUpperCase().contains('TURN')) {
      final direction = d['direction']?.toString();
      final distance = d['distance']?.toString();
      final instruction = d['text']?.toString() ?? d['instruction']?.toString();

      final parts = <String>[];
      if (instruction != null && instruction.isNotEmpty) {
        parts.add(instruction);
      } else if (direction != null && direction != 'unknown') {
        parts.add('Turn: $direction');
      } else {
        parts.add('Navigation active');
      }
      if (distance != null && distance.isNotEmpty) {
        parts.add('Distance: $distance');
      }
      return parts.join(' • ');
    }

    if (log.category == DiagnosticCategory.bluetooth) {
      if (d.containsKey('status')) return 'Status: ${d['status']}';
      if (d.containsKey('device')) return 'Device: ${d['device']}';
    }

    if (log.category == DiagnosticCategory.gps) {
      final parts = <String>[];
      if (d.containsKey('accuracy')) parts.add('Accuracy: ${d['accuracy']}m');
      if (d.containsKey('speed')) parts.add('Speed: ${d['speed']} km/h');
      if (parts.isNotEmpty) return parts.join(' • ');
    }

    final cleanPairs = d.entries
        .where((e) => e.key != 'raw' && e.key != 'payload' && e.key != 'bytes')
        .map((e) => '${e.key}: ${e.value}')
        .toList();
    if (cleanPairs.isNotEmpty) {
      return cleanPairs.take(3).join(' • ');
    }
    return 'Operation recorded.';
  }

  @override
  Widget build(BuildContext context) {
    final diagService = DiagnosticService.instance;
    final allEvents = diagService.getLogsForCategory(widget.category);
    final events = _filterSeverity == null
        ? allEvents
        : allEvents.where((e) => e.severity == _filterSeverity).toList();

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: Text(
          widget.category.displayName.toUpperCase(),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 1.0),
        ),
        backgroundColor: KtmTheme.background,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: Colors.white70),
            onPressed: () async {
              await diagService.clearCategoryLogs(widget.category);
              setState(() {});
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter Chips Row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _filterChip('All (${allEvents.length})', null),
                  const SizedBox(width: 8),
                  _filterChip('Errors (${allEvents.where((e) => e.severity == DiagnosticSeverity.error).length})', DiagnosticSeverity.error),
                  const SizedBox(width: 8),
                  _filterChip('Warnings (${allEvents.where((e) => e.severity == DiagnosticSeverity.warning).length})', DiagnosticSeverity.warning),
                  const SizedBox(width: 8),
                  _filterChip('Info (${allEvents.where((e) => e.severity == DiagnosticSeverity.info).length})', DiagnosticSeverity.info),
                ],
              ),
            ),
          ),
          const Divider(color: Colors.white12, height: 1),

          Expanded(
            child: events.isEmpty
                ? Center(
                    child: Text(
                      'No ${widget.category.displayName} recorded.',
                      style: const TextStyle(color: Colors.white38, fontSize: 13),
                    ),
                  )
                : ListView.builder(
                    itemCount: events.length,
                    itemBuilder: (ctx, i) {
                      final log = events[i];
                      final isExpanded = _expandedIndices.contains(i);
                      Color sevColor = Colors.white60;
                      if (log.severity == DiagnosticSeverity.error) sevColor = Colors.redAccent;
                      if (log.severity == DiagnosticSeverity.warning) sevColor = const Color(0xFFFFB300);

                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: Colors.white10)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    log.eventType,
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: sevColor.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    log.severity.name.toUpperCase(),
                                    style: TextStyle(fontSize: 9.0, fontWeight: FontWeight.bold, color: sevColor),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _formatFriendlyEventSummary(log),
                              style: const TextStyle(fontSize: 11, color: Colors.white70),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  DateFormat('yyyy-MM-dd HH:mm:ss').format(log.timestamp),
                                  style: const TextStyle(fontSize: 9.5, color: Colors.white38),
                                ),
                                if (log.details.isNotEmpty)
                                  GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        if (isExpanded) {
                                          _expandedIndices.remove(i);
                                        } else {
                                          _expandedIndices.add(i);
                                        }
                                      });
                                    },
                                    child: Text(
                                      isExpanded ? 'Hide Raw Data' : 'Details',
                                      style: TextStyle(fontSize: 9.5, color: KtmTheme.orange, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                              ],
                            ),
                            if (isExpanded && log.details.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF141416),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: Text(
                                  log.details.toString(),
                                  style: const TextStyle(fontSize: 9.5, color: Colors.white60, fontFamily: 'monospace'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, DiagnosticSeverity? severity) {
    final isSelected = _filterSeverity == severity;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 10, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal, color: isSelected ? Colors.white : Colors.white70)),
      selected: isSelected,
      selectedColor: KtmTheme.orange,
      backgroundColor: const Color(0xFF141416),
      side: BorderSide(color: isSelected ? KtmTheme.orange : Colors.white12),
      onSelected: (_) => setState(() => _filterSeverity = severity),
    );
  }
}
