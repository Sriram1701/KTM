import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/live_diagnostic_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LiveDiagnosticEngine Tests', () {
    late LiveDiagnosticEngine engine;
    late AppStateProvider appState;

    setUp(() {
      engine = LiveDiagnosticEngine();
      appState = AppStateProvider();
    });

    test('Initial stages are properly defined and 14 stages exist', () {
      expect(engine.stages.length, 14);
      expect(engine.overallResult, OverallDiagnosticResult.notRun);
      expect(engine.stages.first.id, 'stage_adapter');
      expect(engine.stages.last.id, 'stage_stability_monitor');
    });

    test('Simulation mode: sim_success with Duke 390 passes all stages and yields overall passed', () async {
      // Set active bike to Duke 390 (index 1) for full TFT compatibility
      appState.setActiveBike(appState.bikes[1]);
      engine.setDiagnosticMode('sim_success');
      await engine.runDiagnostics(appState);

      expect(engine.overallResult, OverallDiagnosticResult.passed);
      expect(engine.stages.where((s) => s.status == DiagnosticStageStatus.passed).length, 14);
      expect(engine.stages.any((s) => s.status == DiagnosticStageStatus.failed), isFalse);

      final markdown = engine.generateMarkdownSupportReport(appState);
      expect(markdown.contains('READY TO NAVIGATE – Motorcycle Diagnostic Report'), isTrue);
      expect(markdown.contains('PASSED'), isTrue);

      final jsonReport = engine.generateStructuredSupportReport(appState);
      expect(jsonReport.contains('"overallResult": "PASSED"'), isTrue);
      expect(jsonReport.contains('ERR_'), isFalse);
    });

    test('Simulation mode: sim_missing_tft fails UUID and TFT stages', () async {
      engine.setDiagnosticMode('sim_missing_tft');
      await engine.runDiagnostics(appState);

      expect(engine.overallResult, OverallDiagnosticResult.failed);
      final uuidStage = engine.stages.firstWhere((s) => s.id == 'stage_service_uuid');
      expect(uuidStage.status, DiagnosticStageStatus.failed);
      expect(uuidStage.errorCode, 'ERR_SERVICE_UUID_MISSING');
      expect(uuidStage.resolutionType, ResolutionType.appSettings);
      expect(uuidStage.recommendedAction?.contains('Smartphone HUD'), isTrue);
    });

    test('Simulation mode: sim_disconnected fails bike detection and connection handshake', () async {
      engine.setDiagnosticMode('sim_disconnected');
      await engine.runDiagnostics(appState);

      expect(engine.overallResult, OverallDiagnosticResult.failed);
      final bikeStage = engine.stages.firstWhere((s) => s.id == 'stage_bike_detection');
      expect(bikeStage.status, DiagnosticStageStatus.failed);
      expect(bikeStage.errorCode, 'ERR_BIKE_NOT_DETECTED');
    });

    test('Bike model compatibility: Duke 390 vs Duke 160', () async {
      // Duke 390
      appState.setActiveBike(appState.bikes[1]);
      engine.setDiagnosticMode('sim_success');
      await engine.runDiagnostics(appState);

      final compStage390 = engine.stages.firstWhere((s) => s.id == 'stage_tft_compatibility');
      expect(compStage390.status, DiagnosticStageStatus.passed);
      expect(compStage390.message.contains('390'), isTrue);

      // Duke 160
      appState.setActiveBike(appState.bikes[0]);
      engine.setDiagnosticMode('sim_success');
      await engine.runDiagnostics(appState);

      final compStage160 = engine.stages.firstWhere((s) => s.id == 'stage_tft_compatibility');
      expect(compStage160.status, DiagnosticStageStatus.warning);
      expect(compStage160.message.contains('160'), isTrue);
    });
  });
}
