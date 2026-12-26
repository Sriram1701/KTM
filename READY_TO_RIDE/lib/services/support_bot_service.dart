import 'dart:async';
import 'package:flutter/foundation.dart';
import '../providers/app_state.dart';
import 'app_health_service.dart';
import 'device_compatibility_service.dart';
import 'live_diagnostic_engine.dart';

class SupportBotMessage {
  final String id;
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final List<String> quickActions; // e.g. 'Run Maps Test', 'Analyze Report', 'Send to Support'
  final String? actionPayload;
  final ResolutionType resolutionType; // appSettings, physicalInspection, none
  final String? supportTicketId;

  const SupportBotMessage({
    required this.id,
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.quickActions = const [],
    this.actionPayload,
    this.resolutionType = ResolutionType.none,
    this.supportTicketId,
  });
}

class SupportBotService extends ChangeNotifier {
  static final SupportBotService _instance = SupportBotService._internal();
  factory SupportBotService() => _instance;
  SupportBotService._internal() {
    _initChat();
  }

  static SupportBotService get instance => _instance;

  final List<SupportBotMessage> _messages = [];
  bool _isThinking = false;

  List<SupportBotMessage> get messages => List.unmodifiable(_messages);
  bool get isThinking => _isThinking;

  void _initChat() {
    _messages.clear();
    _messages.add(
      SupportBotMessage(
        id: 'msg_welcome',
        text: 'Hi Rider! 🏍️ I am your READY TO NAVIGATE Support Assistant.\n\n'
            'What issue are you experiencing today? You can describe your problem in simple words, or choose one of the quick checks below:',
        isUser: false,
        timestamp: DateTime.now(),
        quickActions: const [
          'Bluetooth Won\'t Connect',
          'Turn-by-Turn Not on TFT',
          'Google Maps Issue',
          'Voice Assistant Not Hearing',
          'Analyze Diagnostic Report',
          'Check Phone Compatibility',
        ],
      ),
    );
  }

  void resetChat() {
    _initChat();
    notifyListeners();
  }

  /// Sends a user message and generates an intelligent, verified diagnostic response
  Future<void> sendUserMessage(String query, AppStateProvider appState) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return;

    // 1. Add user message
    _messages.add(
      SupportBotMessage(
        id: 'user_${DateTime.now().millisecondsSinceEpoch}',
        text: cleanQuery,
        isUser: true,
        timestamp: DateTime.now(),
      ),
    );
    _isThinking = true;
    notifyListeners();

    await Future.delayed(const Duration(milliseconds: 350)); // Simulated thinking

    // 2. Natural Language Intent Processing
    final lower = cleanQuery.toLowerCase();
    SupportBotMessage response;

    if (lower.contains('report') && (lower.contains('analyze') || lower.contains('read') || lower.contains('check'))) {
      response = _handleAnalyzeReportIntent(appState);
    } else if (lower.contains('bluetooth') || lower.contains('connect') || lower.contains('pair') || lower.contains('ble')) {
      response = _handleBluetoothIntent(lower, appState);
    } else if (lower.contains('tft') || lower.contains('turn') || lower.contains('screen') || lower.contains('display') || lower.contains('cluster')) {
      response = _handleTftIntent(lower, appState);
    } else if (lower.contains('map') || lower.contains('gps') || lower.contains('route') || lower.contains('destination') || lower.contains('search')) {
      response = _handleMapIntent(lower, appState);
    } else if (lower.contains('voice') || lower.contains('mic') || lower.contains('speak') || lower.contains('audio') || lower.contains('odometer')) {
      response = _handleVoiceIntent(lower, appState);
    } else if (lower.contains('phone') || lower.contains('android') || lower.contains('compatible') || lower.contains('device')) {
      response = _handleDeviceCompatibilityIntent(appState);
    } else if (lower.contains('battery') || lower.contains('drain') || lower.contains('closes') || lower.contains('background')) {
      response = _handleBatteryBackgroundIntent();
    } else if (lower.contains('send report') || lower.contains('escalat') || lower.contains('engineer') || lower.contains('ticket')) {
      response = _handleEscalationIntent(appState);
    } else if (lower.contains('hi') || lower.contains('hello') || lower.contains('hey')) {
      response = SupportBotMessage(
        id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
        text: 'Ready to help! Please tell me what problem you are noticing with your bike connection, navigation, or app.',
        isUser: false,
        timestamp: DateTime.now(),
        quickActions: const ['Run App Health Check', 'Analyze Diagnostic Report', 'Export Diagnostic Report'],
      );
    } else {
      // General fallback with helpful diagnostic guidance
      response = SupportBotMessage(
        id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
        text: 'I understand you are having an issue: "$cleanQuery".\n\n'
            'To accurately identify whether this is an app setting, phone permission, or motorcycle hardware issue, I recommend running a diagnostic scan.',
        isUser: false,
        timestamp: DateTime.now(),
        quickActions: const ['Run App Health Check', 'Analyze Diagnostic Report', 'Export Diagnostic Report'],
      );
    }

    _messages.add(response);
    _isThinking = false;
    notifyListeners();
  }

  SupportBotMessage _handleAnalyzeReportIntent(AppStateProvider appState) {
    final healthReport = AppHealthService.instance.lastReport;
    final liveEngine = LiveDiagnosticEngine();

    if (healthReport == null && liveEngine.overallResult == OverallDiagnosticResult.notRun) {
      return SupportBotMessage(
        id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
        text: 'No diagnostic report has been run yet. Please run the **Complete App Health Check** or **Bluetooth & TFT Diagnostic** first, and I will analyze the exact results for you!',
        isUser: false,
        timestamp: DateTime.now(),
        quickActions: const ['Run App Health Check', 'Run Bluetooth Test'],
      );
    }

    // Synthesize findings
    final failedModules = healthReport?.modules.where((m) => m.status == HealthStatus.failed).toList() ?? [];
    final warningModules = healthReport?.modules.where((m) => m.status == HealthStatus.warning).toList() ?? [];

    final buffer = StringBuffer();
    buffer.writeln('📋 **Diagnostic Report Analysis (Authorized by You):**\n');

    if (healthReport != null) {
      buffer.writeln('• **Overall App Health:** ${healthReport.overallRating.name.toUpperCase()}');
      buffer.writeln('• **Tests Passed:** ${healthReport.passedCount} / ${healthReport.modules.length}');
    }

    if (liveEngine.overallResult != OverallDiagnosticResult.notRun) {
      buffer.writeln('• **Motorcycle Bluetooth & TFT:** ${liveEngine.overallResult.name.toUpperCase()}');
    }

    if (failedModules.isEmpty && warningModules.isEmpty) {
      buffer.writeln('\n✅ **All major app modules and connectivity checks passed!** Your application is running normally.');
      return SupportBotMessage(
        id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
        text: buffer.toString(),
        isUser: false,
        timestamp: DateTime.now(),
        quickActions: const ['Start Navigation', 'Check Phone Compatibility'],
      );
    }

    if (failedModules.isNotEmpty) {
      buffer.writeln('\n⚠️ **Failed Modules Detected:**');
      for (final f in failedModules) {
        buffer.writeln('• **${f.name}:** ${f.headline}');
        buffer.writeln('  *Action:* ${f.suggestedAction}');
      }
    }

    if (warningModules.isNotEmpty) {
      buffer.writeln('\n🟡 **Warnings to Check:**');
      for (final w in warningModules.take(3)) {
        buffer.writeln('• **${w.name}:** ${w.suggestedAction}');
      }
    }

    return SupportBotMessage(
      id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
      text: buffer.toString(),
      isUser: false,
      timestamp: DateTime.now(),
      quickActions: const ['Export Diagnostic Report', 'Run App Health Check'],
    );
  }

  SupportBotMessage _handleBluetoothIntent(String lower, AppStateProvider appState) {
    if (appState.isBluetoothConnected) {
      final bikeName = appState.activeBike.deviceName.isNotEmpty
          ? appState.activeBike.deviceName
          : appState.activeBike.model;
      return SupportBotMessage(
        id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
        text: 'Your phone is currently **connected** to **$bikeName**! 🟢\n\n'
            'If you are experiencing intermittent disconnections while riding:\n'
            '1. Ensure phone battery optimization is disabled so Android doesn\'t kill BLE in your pocket.\n'
            '2. Keep phone mounted on your handlebar or front jacket pocket to maintain strong signal.\n'
            '3. Check your 12V motorcycle battery health.',
        isUser: false,
        timestamp: DateTime.now(),
        quickActions: const ['Check Phone Compatibility', 'Run Bluetooth Test'],
      );
    }

    return SupportBotMessage(
      id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
      text: 'Here is how to resolve Bluetooth pairing and connection issues:\n\n'
          '1. **Turn Bike Ignition ON:** Ensure the motorcycle TFT is powered and in pairing mode (Settings -> Bluetooth -> Pairing).\n'
          '2. **Permissions:** On Android 12+, ensure **"Nearby devices"** permission is granted.\n'
          '3. **Remove Old Bonds:** If you previously paired your phone, remove "KTM BT LE" from Android Bluetooth settings and pair fresh inside READY TO NAVIGATE.\n'
          '4. **Location Access:** Android requires Location services ON to scan for nearby BLE peripherals.',
      isUser: false,
      timestamp: DateTime.now(),
      quickActions: const ['Run Bluetooth Test', 'Check Permissions', 'Analyze Diagnostic Report'],
      resolutionType: ResolutionType.appSettings,
    );
  }

  SupportBotMessage _handleTftIntent(String lower, AppStateProvider appState) {
    final bike = appState.activeBike.model;
    if (bike.contains('160') || bike.contains('250')) {
      return SupportBotMessage(
        id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
        text: '📌 **Cluster Compatibility Notice for $bike:**\n\n'
            'The **KTM Duke 160 / 250 Adventure** comes equipped with an **LCD digital display** rather than the full-color TFT unit.\n\n'
            '• The LCD cluster does not have hardware support for turn-by-turn navigation arrows or road names.\n'
            '• **READY TO NAVIGATE provides Smartphone HUD Mode:** Mount your phone on your handlebar; the app displays an ultra-clear, high-contrast motorcycle HUD with large arrows, speed, and upcoming turns!',
        isUser: false,
        timestamp: DateTime.now(),
        quickActions: const ['Switch Bike Model', 'Start Map Navigation'],
        resolutionType: ResolutionType.physicalInspection,
      );
    }

    return SupportBotMessage(
      id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
      text: 'For **KTM 390 Duke (Gen 2/3 TFT)**, turn-by-turn navigation works both from in-app navigation and the external Google Maps app:\n\n'
          '1. **In-App Navigation:** Enter destination on the Google Maps screen, tap "START NAVIGATION", and turns sync directly to your TFT.\n'
          '2. **External Google Maps:** Requires **Notification Access** enabled in Android Settings -> Device & App Notifications.\n'
          '3. **TFT String Limit:** Motorcycle clusters support max 16 characters per street name line; READY TO NAVIGATE automatically formats and pads these packets.',
      isUser: false,
      timestamp: DateTime.now(),
      quickActions: const ['Run Bluetooth Test', 'Start Map Navigation'],
    );
  }

  SupportBotMessage _handleMapIntent(String lower, AppStateProvider appState) {
    return SupportBotMessage(
      id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
      text: '🗺️ **Google Maps Diagnostics & Solutions:**\n\n'
          '• **Blank Map:** Ensure internet connectivity is active and Google Play Services are up to date.\n'
          '• **Location Not Updating:** Set location permission to "Allow while using the app" with "High Accuracy / Precise".\n'
          '• **Search Not Working:** Check the Google Maps Diagnostics tab to test place search reachability.\n'
          '• **Saved Places:** Your saved places are persisted locally in secure storage.',
      isUser: false,
      timestamp: DateTime.now(),
      quickActions: const ['Run Maps Diagnostic', 'Saved Places', 'Analyze Diagnostic Report'],
      resolutionType: ResolutionType.appSettings,
    );
  }

  SupportBotMessage _handleVoiceIntent(String lower, AppStateProvider appState) {
    final lang = appState.isTamilVoice ? 'Tamil' : 'English';
    return SupportBotMessage(
      id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
      text: '🎙️ **READY TO NAVIGATE Voice Assistant Troubleshooting:**\n\n'
          '• **Microphone Permission:** Check that RECORD_AUDIO permission is granted.\n'
          '• **Language Setting:** Preferred language is set under Profile & Settings -> Voice Assistant ($lang). Both speech recognition and spoken confirmations use this language.\n'
          '• **Odometer Voice Update:** Say "Update my odometer to [reading] kilometers", confirm with "Yes", and the odometer will update safely.',
      isUser: false,
      timestamp: DateTime.now(),
      quickActions: const ['Check Permissions', 'Run App Health Check'],
      resolutionType: ResolutionType.appSettings,
    );
  }

  SupportBotMessage _handleDeviceCompatibilityIntent(AppStateProvider appState) {
    final comp = DeviceCompatibilityService.instance.lastResult;
    final model = comp?.specs.deviceModel ?? 'Your Phone';
    final os = comp?.specs.osVersion ?? 'Android';

    return SupportBotMessage(
      id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
      text: '📱 **Device Compatibility Summary:**\n\n'
          '• **Device:** $model\n'
          '• **OS:** $os\n'
          '• **Bluetooth Hardware:** ${comp?.specs.hasBluetoothHardware == true ? 'Supported (BLE 4.2+)' : 'Checking...'}\n'
          '• **Background Restrictions:** ${comp?.specs.isBatteryOptimizationIgnored == true ? 'Optimized' : 'Restricted (Disable battery optimization)'}\n\n'
          'READY TO NAVIGATE supports Android 8.0 through Android 15.',
      isUser: false,
      timestamp: DateTime.now(),
      quickActions: const ['Check Phone Compatibility', 'Run App Health Check'],
    );
  }

  SupportBotMessage _handleBatteryBackgroundIntent() {
    return SupportBotMessage(
      id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
      text: '🔋 **Preventing Background App Kill (MIUI / OneUI / ColorOS):**\n\n'
          'Modern Android phones aggressively kill background Bluetooth apps to save battery. To ensure your ride recording and TFT turns don\'t stop when you lock your screen:\n\n'
          '1. Go to **Android Settings -> Apps -> READY TO NAVIGATE**.\n'
          '2. Tap **Battery** -> Select **"Unrestricted"**.\n'
          '3. Tap **Autostart** (on Xiaomi/Redmi) -> Enable Autostart.\n'
          '4. In phone Recent Apps overview, lock the app with the padlock icon.',
      isUser: false,
      timestamp: DateTime.now(),
      quickActions: const ['Check Phone Compatibility', 'Analyze Diagnostic Report'],
      resolutionType: ResolutionType.appSettings,
    );
  }

  SupportBotMessage _handleEscalationIntent(AppStateProvider appState) {
    return SupportBotMessage(
      id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
      text: '🤝 **Export Diagnostic Report / Remote Support:**\n\n'
          'If your issue cannot be resolved through software settings, you can export your complete diagnostic report or triage it with support specialists.\n\n'
          '• We collect only technical logs (BLE handles, error codes, phone model, app version).\n'
          '• **Never collected:** passwords, location history, private chats, or contacts.\n'
          '• You will receive a unique reference tracking number upon submission.',
      isUser: false,
      timestamp: DateTime.now(),
      quickActions: const ['Export Diagnostic Report', 'View Support Status'],
    );
  }
}
