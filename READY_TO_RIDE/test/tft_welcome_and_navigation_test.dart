import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/models/navigation_data.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/routing_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<MethodCall> navigationChannelCalls = [];

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/navigation'),
      (MethodCall methodCall) async {
        navigationChannelCalls.add(methodCall);
        if (methodCall.method == 'getBccuState') {
          return {'state': 'DISCONNECTED', 'deviceAddress': '', 'deviceName': ''};
        }
        if (methodCall.method == 'queryActiveNavigation') {
          return {'navigationActive': false};
        }
        return true;
      },
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/bluetooth'),
      (MethodCall methodCall) async {
        return null;
      },
    );
  });

  setUp(() {
    navigationChannelCalls.clear();
    SharedPreferences.setMockInitialValues({});
  });

  group('TFT Welcome Message Tests', () {
    test('1. Personalized welcome message uses saved rider name', () async {
      final appState = AppStateProvider();
      await appState.setRiderName('Sriram');

      navigationChannelCalls.clear();
      await appState.sendTftWelcomeMessage(force: true);

      final welcomeCall = navigationChannelCalls.firstWhere(
        (c) => c.method == 'sendTftWelcomeMessage',
      );
      expect(welcomeCall.arguments['riderName'], equals('Sriram'));
      expect(appState.hasSentWelcomeThisSession, isTrue);

      appState.dispose();
    });

    test('2. Fallback rider name when empty profile name', () async {
      final appState = AppStateProvider();
      await appState.setRiderName('');

      navigationChannelCalls.clear();
      await appState.sendTftWelcomeMessage(force: true);

      final welcomeCall = navigationChannelCalls.firstWhere(
        (c) => c.method == 'sendTftWelcomeMessage',
      );
      expect(welcomeCall.arguments['riderName'], equals('Rider'));
      expect(appState.hasSentWelcomeThisSession, isTrue);

      appState.dispose();
    });

    test('3. Welcome message sent only once per session (no spam on reconnect/notifications)', () async {
      final appState = AppStateProvider();
      await appState.setRiderName('Sriram');

      navigationChannelCalls.clear();
      // First call sends
      await appState.sendTftWelcomeMessage();
      expect(navigationChannelCalls.where((c) => c.method == 'sendTftWelcomeMessage').length, equals(1));

      // Second call in same session is suppressed
      await appState.sendTftWelcomeMessage();
      expect(navigationChannelCalls.where((c) => c.method == 'sendTftWelcomeMessage').length, equals(1));

      // Disconnect resets session
      await appState.disconnectDevice();
      expect(appState.hasSentWelcomeThisSession, isFalse);

      // Reconnect in new session allows sending greeting again
      await appState.sendTftWelcomeMessage();
      expect(navigationChannelCalls.where((c) => c.method == 'sendTftWelcomeMessage').length, equals(2));

      appState.dispose();
    });
  });

  group('RouteStep & Maneuver Parsing Tests', () {
    test('4. RouteStep direction tokens normalize correctly', () {
      const stepLeft = RouteStep(
        location: LatLng(13.0, 80.0),
        instruction: 'Turn left',
        roadName: 'Main Rd',
        maneuverType: 'turn',
        modifier: 'left',
        distanceMeters: 250,
      );
      expect(stepLeft.directionToken, equals('left'));
      expect(stepLeft.formattedDistance, equals('250 m'));

      const stepSlightRight = RouteStep(
        location: LatLng(13.0, 80.0),
        instruction: 'Keep slight right',
        roadName: 'Highway',
        maneuverType: 'turn',
        modifier: 'slight right',
        distanceMeters: 1400,
      );
      expect(stepSlightRight.directionToken, equals('slightright'));
      expect(stepSlightRight.formattedDistance, equals('1.4 km'));

      const stepUturn = RouteStep(
        location: LatLng(13.0, 80.0),
        instruction: 'Make a U-turn',
        roadName: 'Ring Rd',
        maneuverType: 'turn',
        modifier: 'uturn',
        distanceMeters: 100,
      );
      expect(stepUturn.directionToken, equals('uturn'));

      const stepRoundabout = RouteStep(
        location: LatLng(13.0, 80.0),
        instruction: 'Enter roundabout',
        roadName: 'Junction',
        maneuverType: 'roundabout',
        modifier: 'straight',
        distanceMeters: 500,
      );
      expect(stepRoundabout.directionToken, equals('roundabout'));

      const stepArrive = RouteStep(
        location: LatLng(13.0, 80.0),
        instruction: 'Arrive at destination',
        roadName: 'Hotel',
        maneuverType: 'arrive',
        modifier: 'straight',
        distanceMeters: 0,
      );
      expect(stepArrive.directionToken, equals('arrive'));
    });

    test('5. RouteStep.buildInstruction formats natural language instructions', () {
      expect(
        RouteStep.buildInstruction(type: 'turn', modifier: 'left', roadName: 'Anna Salai'),
        equals('Turn left onto Anna Salai'),
      );
      expect(
        RouteStep.buildInstruction(type: 'turn', modifier: 'slight right', roadName: 'GST Road'),
        equals('Keep slight right onto GST Road'),
      );
      expect(
        RouteStep.buildInstruction(type: 'depart', modifier: 'straight', roadName: 'Mount Road'),
        equals('Head out on Mount Road'),
      );
      expect(
        RouteStep.buildInstruction(type: 'arrive', modifier: 'straight', roadName: ''),
        equals('Arrive at destination'),
      );
    });
  });

  group('Turn-by-Turn GPS to TFT Pipeline Tests', () {
    test('6. In-app navigation session transmits initial maneuver to TFT', () async {
      final appState = AppStateProvider();
      navigationChannelCalls.clear();

      const testRoute = RouteInfo(
        points: [
          LatLng(13.0827, 80.2707),
          LatLng(13.0850, 80.2720),
          LatLng(13.0900, 80.2800),
        ],
        distanceKm: 2.5,
        durationMinutes: 6,
        summary: 'Via Anna Salai',
        steps: [
          RouteStep(
            location: LatLng(13.0827, 80.2707),
            instruction: 'Head out on Anna Salai',
            roadName: 'Anna Salai',
            maneuverType: 'depart',
            modifier: 'straight',
            distanceMeters: 500,
          ),
          RouteStep(
            location: LatLng(13.0850, 80.2720),
            instruction: 'Turn right onto EVR Periyar Salai',
            roadName: 'EVR Periyar Salai',
            maneuverType: 'turn',
            modifier: 'right',
            distanceMeters: 2000,
          ),
          RouteStep(
            location: LatLng(13.0900, 80.2800),
            instruction: 'Arrive at Central Station',
            roadName: 'Central Station',
            maneuverType: 'arrive',
            modifier: 'straight',
            distanceMeters: 0,
          ),
        ],
      );

      await appState.startNavigationSession('Central Station', route: testRoute);

      expect(appState.isMapNavigationActive, isTrue);
      expect(appState.activeRouteSteps.length, equals(3));
      expect(appState.currentStepIndex, equals(0));
      expect(appState.currentRouteStep?.instruction, equals('Head out on Anna Salai'));

      // Verify updateTftMediaNavigation was called
      final mediaCall = navigationChannelCalls.firstWhere(
        (c) => c.method == 'updateTftMediaNavigation',
      );
      expect(mediaCall.arguments['title'], contains('Head out on Anna Salai'));
      expect(mediaCall.arguments['subtitle'], equals('Anna Salai'));

      // Verify sendBccuTurn was called with encrypted packet payload parameters
      final bccuCall = navigationChannelCalls.firstWhere(
        (c) => c.method == 'sendBccuTurn',
      );
      expect(bccuCall.arguments['instruction'], equals('Head out on Anna Salai'));
      expect(bccuCall.arguments['road'], equals('Anna Salai'));
      expect(bccuCall.arguments['direction'], equals('straight'));
      expect(bccuCall.arguments['destinationEta'], equals('6 min'));
      expect(bccuCall.arguments['destinationDistance'], equals('2.5 km'));

      appState.dispose();
    });

    test('7. GPS movement advances maneuver and updates TFT dynamically', () async {
      final appState = AppStateProvider();

      const testRoute = RouteInfo(
        points: [
          LatLng(13.0827, 80.2707),
          LatLng(13.0850, 80.2720),
          LatLng(13.0900, 80.2800),
        ],
        distanceKm: 2.5,
        durationMinutes: 6,
        summary: 'Via Anna Salai',
        steps: [
          RouteStep(
            location: LatLng(13.0827, 80.2707),
            instruction: 'Head out on Anna Salai',
            roadName: 'Anna Salai',
            maneuverType: 'depart',
            modifier: 'straight',
            distanceMeters: 500,
          ),
          RouteStep(
            location: LatLng(13.0850, 80.2720),
            instruction: 'Turn right onto EVR Periyar Salai',
            roadName: 'EVR Periyar Salai',
            maneuverType: 'turn',
            modifier: 'right',
            distanceMeters: 2000,
          ),
        ],
      );

      await appState.startNavigationSession('Central Station', route: testRoute);
      expect(appState.currentStepIndex, equals(0));

      navigationChannelCalls.clear();

      // Rider arrives near step 0 waypoint (within 20 meters)
      appState.feedGpsLocationForTesting(
        GpsPoint(
          latitude: 13.08271,
          longitude: 80.27071,
          altitude: 10.0,
          speedKmh: 35.0,
          accuracyMeters: 4.0,
          timestamp: DateTime.now(),
        ),
      );

      // Maneuver index advances to 1
      expect(appState.currentStepIndex, equals(1));
      expect(appState.currentRouteStep?.instruction, equals('Turn right onto EVR Periyar Salai'));

      // New turn instruction dispatched to TFT
      final newBccuCall = navigationChannelCalls.lastWhere(
        (c) => c.method == 'sendBccuTurn',
      );
      expect(newBccuCall.arguments['instruction'], equals('Turn right onto EVR Periyar Salai'));
      expect(newBccuCall.arguments['direction'], equals('right'));

      appState.dispose();
    });

    test('8. Stopping navigation clears TFT display', () async {
      final appState = AppStateProvider();
      await appState.startNavigationSession('Somewhere');

      navigationChannelCalls.clear();
      await appState.stopNavigationSession();

      expect(appState.isMapNavigationActive, isFalse);
      expect(appState.activeRoute, isNull);
      expect(appState.activeRouteSteps.isEmpty, isTrue);

      expect(navigationChannelCalls.any((c) => c.method == 'clearTftMediaNavigation'), isTrue);
      expect(navigationChannelCalls.any((c) => c.method == 'clearBccuTurn'), isTrue);

      appState.dispose();
    });
  });

  group('Phase 5 Functional Fixes: Welcome Guard & Google Maps Turn Arrows', () {
    test('9. Welcome notice does not overwrite active navigation and resumes after stop', () async {
      final appState = AppStateProvider();
      await appState.setRiderName('Sriram');
      await appState.startNavigationSession('Marina Beach');

      navigationChannelCalls.clear();
      await appState.sendTftWelcomeMessage(force: true);

      // Must NOT dispatch welcome while navigation is active
      expect(navigationChannelCalls.where((c) => c.method == 'sendTftWelcomeMessage').isEmpty, isTrue);
      expect(appState.hasSentWelcomeThisSession, isFalse);

      // Once navigation ends, welcome can be sent
      await appState.stopNavigationSession();
      await appState.sendTftWelcomeMessage();
      final welcomeCall = navigationChannelCalls.firstWhere((c) => c.method == 'sendTftWelcomeMessage');
      expect(welcomeCall.arguments['riderName'], equals('Sriram'));

      appState.dispose();
    });

    test('10. Google Maps notification parses bigText, slight/roundabout, and native turnDirection', () {
      final bigTextNav = NavigationData.fromGoogleMapsNotification({
        'navigationActive': true,
        'title': '350 m',
        'text': 'Anna Salai',
        'bigText': 'Turn slightly left onto Anna Salai',
      });
      expect(bigTextNav.turnDirection, equals('slightLeft'));

      final roundaboutNav = NavigationData.fromGoogleMapsNotification({
        'navigationActive': true,
        'title': '200 m',
        'text': 'Take the 2nd exit onto Ring Rd',
      });
      expect(roundaboutNav.turnDirection, equals('roundabout'));

      final nativeDirNav = NavigationData.fromGoogleMapsNotification({
        'navigationActive': true,
        'title': '150 m',
        'text': 'MG Road',
        'turnDirection': 'sharpRight',
      });
      expect(nativeDirNav.turnDirection, equals('sharpRight'));
    });
  });
}
