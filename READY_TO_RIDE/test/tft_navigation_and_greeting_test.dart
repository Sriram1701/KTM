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

  group('ISSUE 1: Navigation Maneuver Symbol Mapping Tests', () {
    test('1. All required maneuvers map to distinct TFT symbols in AppState', () {
      expect(AppStateProvider.getManeuverSymbol('straight'), equals('↑'));
      expect(AppStateProvider.getManeuverSymbol('continue'), equals('↑'));
      expect(AppStateProvider.getManeuverSymbol('left'), equals('↰'));
      expect(AppStateProvider.getManeuverSymbol('turn_left'), equals('↰'));
      expect(AppStateProvider.getManeuverSymbol('right'), equals('↱'));
      expect(AppStateProvider.getManeuverSymbol('turn_right'), equals('↱'));
      expect(AppStateProvider.getManeuverSymbol('slightLeft'), equals('↖'));
      expect(AppStateProvider.getManeuverSymbol('slight_left'), equals('↖'));
      expect(AppStateProvider.getManeuverSymbol('slightleft'), equals('↖'));
      expect(AppStateProvider.getManeuverSymbol('slightRight'), equals('↗'));
      expect(AppStateProvider.getManeuverSymbol('slight_right'), equals('↗'));
      expect(AppStateProvider.getManeuverSymbol('slightright'), equals('↗'));
      expect(AppStateProvider.getManeuverSymbol('sharpLeft'), equals('⮤'));
      expect(AppStateProvider.getManeuverSymbol('sharp_left'), equals('⮤'));
      expect(AppStateProvider.getManeuverSymbol('sharpleft'), equals('⮤'));
      expect(AppStateProvider.getManeuverSymbol('heavyleft'), equals('⮤'));
      expect(AppStateProvider.getManeuverSymbol('sharpRight'), equals('⮥'));
      expect(AppStateProvider.getManeuverSymbol('sharp_right'), equals('⮥'));
      expect(AppStateProvider.getManeuverSymbol('sharpright'), equals('⮥'));
      expect(AppStateProvider.getManeuverSymbol('heavyright'), equals('⮥'));
      expect(AppStateProvider.getManeuverSymbol('uTurnLeft'), equals('↶'));
      expect(AppStateProvider.getManeuverSymbol('uturn_left'), equals('↶'));
      expect(AppStateProvider.getManeuverSymbol('uturnleft'), equals('↶'));
      expect(AppStateProvider.getManeuverSymbol('uTurn'), equals('↶'));
      expect(AppStateProvider.getManeuverSymbol('uTurnRight'), equals('↷'));
      expect(AppStateProvider.getManeuverSymbol('uturn_right'), equals('↷'));
      expect(AppStateProvider.getManeuverSymbol('uturnright'), equals('↷'));
      expect(AppStateProvider.getManeuverSymbol('keepLeft'), equals('⇖'));
      expect(AppStateProvider.getManeuverSymbol('keep_left'), equals('⇖'));
      expect(AppStateProvider.getManeuverSymbol('keepleft'), equals('⇖'));
      expect(AppStateProvider.getManeuverSymbol('keepRight'), equals('⇗'));
      expect(AppStateProvider.getManeuverSymbol('keep_right'), equals('⇗'));
      expect(AppStateProvider.getManeuverSymbol('keepright'), equals('⇗'));
      expect(AppStateProvider.getManeuverSymbol('roundabout'), equals('⟳'));
      expect(AppStateProvider.getManeuverSymbol('arrive'), equals('🏁'));
      expect(AppStateProvider.getManeuverSymbol('destination'), equals('🏁'));
    });

    test('2. Unknown maneuver returns safe empty symbol instead of straight arrow', () {
      expect(AppStateProvider.getManeuverSymbol('unknown_action'), equals(''));
      expect(AppStateProvider.getManeuverSymbol('gibberish_123'), equals(''));
      expect(AppStateProvider.getManeuverSymbol(''), equals(''));
    });

    test('3. RouteStep.directionToken produces distinct tokens for all maneuver types', () {
      const stepKeepLeft = RouteStep(
        location: LatLng(13.0, 80.0),
        instruction: 'Keep left',
        roadName: 'Main Rd',
        maneuverType: 'turn',
        modifier: 'keep left',
        distanceMeters: 200,
      );
      expect(stepKeepLeft.directionToken, equals('keepleft'));

      const stepKeepRight = RouteStep(
        location: LatLng(13.0, 80.0),
        instruction: 'Keep right',
        roadName: 'Main Rd',
        maneuverType: 'turn',
        modifier: 'keep right',
        distanceMeters: 200,
      );
      expect(stepKeepRight.directionToken, equals('keepright'));

      const stepUturnRight = RouteStep(
        location: LatLng(13.0, 80.0),
        instruction: 'Make a U-turn right',
        roadName: 'Main Rd',
        maneuverType: 'turn',
        modifier: 'uturn right',
        distanceMeters: 200,
      );
      expect(stepUturnRight.directionToken, equals('uturnright'));

      const stepSharpLeft = RouteStep(
        location: LatLng(13.0, 80.0),
        instruction: 'Sharp left',
        roadName: 'Main Rd',
        maneuverType: 'turn',
        modifier: 'sharp left',
        distanceMeters: 200,
      );
      expect(stepSharpLeft.directionToken, equals('sharpleft'));

      const stepSharpRight = RouteStep(
        location: LatLng(13.0, 80.0),
        instruction: 'Sharp right',
        roadName: 'Main Rd',
        maneuverType: 'turn',
        modifier: 'sharp right',
        distanceMeters: 200,
      );
      expect(stepSharpRight.directionToken, equals('sharpright'));
    });

    test('4. NavigationData parses extended maneuvers', () {
      expect(NavigationData.parseTurnDirection('Keep left at the fork', 'Bypass Rd'), equals('keepLeft'));
      expect(NavigationData.parseTurnDirection('Keep right toward Expressway', 'Expressway'), equals('keepRight'));
      expect(NavigationData.parseTurnDirection('Make a U-turn right', 'Ring Road'), equals('uTurnRight'));
      expect(NavigationData.parseTurnDirection('Make a U-turn', 'Ring Road'), equals('uTurnRight'));
      expect(NavigationData.parseTurnDirection('Sharp turn left', 'Hills Rd'), equals('sharpLeft'));
      expect(NavigationData.parseTurnDirection('Sharp turn right', 'Hills Rd'), equals('sharpRight'));
    });
  });

  group('ISSUE 2: TFT ETA and Distance Transmission Tests', () {
    test('5. In-app navigation transmits combined ETA and distance without duplicating rows', () async {
      final appState = AppStateProvider();
      navigationChannelCalls.clear();

      const testRoute = RouteInfo(
        points: [
          LatLng(13.0827, 80.2707),
          LatLng(13.0900, 80.2800),
        ],
        distanceKm: 226.4,
        durationMinutes: 196,
        summary: 'Via NH44',
        steps: [
          RouteStep(
            location: LatLng(13.0827, 80.2707),
            instruction: 'Continue on NH44',
            roadName: 'NH44',
            maneuverType: 'depart',
            modifier: 'straight',
            distanceMeters: 226400,
          ),
        ],
      );

      await appState.startNavigationSession('Bengaluru', route: testRoute);

      final bccuCall = navigationChannelCalls.firstWhere(
        (c) => c.method == 'sendBccuTurn',
      );
      expect(bccuCall.arguments['road'], equals('NH44'));
      expect(bccuCall.arguments['direction'], equals('straight'));
      expect(bccuCall.arguments['destinationEta'], equals('3h 16m'));
      expect(bccuCall.arguments['destinationDistance'], equals('226.4 km'));

      appState.dispose();
    });

    test('parseDestinationDetails parses 2 hr, 2 hrs, 2 hr 15 min, 1h 20m, 45 min, 1 hour 20 minutes without 20m->20 m', () {
      final r1 = NavigationData.parseDestinationDetails('500 m', 'Turn right', '2 hr • 120 km', '', '500 m');
      expect(r1.eta, equals('2 hr'));
      expect(r1.remainingDistance, equals('120.0 km'));

      final r2 = NavigationData.parseDestinationDetails('500 m', 'Turn right', '2 hrs • 118 km', '', '500 m');
      expect(r2.eta, equals('2 hrs'));
      expect(r2.remainingDistance, equals('118.0 km'));

      final r3 = NavigationData.parseDestinationDetails('350 m', 'Turn left', '2 hr 15 min • 124.5 km', '', '350 m');
      expect(r3.eta, equals('2 hr 15 min'));
      expect(r3.remainingDistance, equals('124.5 km'));

      final r4 = NavigationData.parseDestinationDetails('400 m', 'Continue', '1h 20m • 64.8 km', '', '400 m');
      expect(r4.eta, equals('1h 20m'));
      expect(r4.remainingDistance, equals('64.8 km'));

      final r5 = NavigationData.parseDestinationDetails('400 m', 'Continue', '1h 20m', '', '400 m');
      expect(r5.eta, equals('1h 20m'));
      expect(r5.remainingDistance, isNull);

      final r6 = NavigationData.parseDestinationDetails('200 m', 'Turn left', '45 min • 8.2 km', '', '200 m');
      expect(r6.eta, equals('45 min'));
      expect(r6.remainingDistance, equals('8.2 km'));

      final r7 = NavigationData.parseDestinationDetails('350 m', 'Turn left', '1 hour 20 minutes • 65.2 km', '', '350 m');
      expect(r7.eta, equals('1 hour 20 minutes'));
      expect(r7.remainingDistance, equals('65.2 km'));
    });

    test('parseDestinationDetails preserves destination distance when equal to next-turn distance', () {
      final r1 = NavigationData.parseDestinationDetails('350 m', 'Turn right onto 1st Cross', '1 min • 350 m', '', '350 m');
      expect(r1.eta, equals('1 min'));
      expect(r1.remainingDistance, equals('350 m'));

      final r2 = NavigationData.parseDestinationDetails('Turn right', 'In 350 m • 1 min • 350 m', '', '', '350 m');
      expect(r2.eta, equals('1 min'));
      expect(r2.remainingDistance, equals('350 m'));
    });

    test('parseDestinationDetails handles missing and malformed ETA safely', () {
      final rMissing = NavigationData.parseDestinationDetails('150 m', 'Turn right', '12.4 km', '', '150 m');
      expect(rMissing.eta, isNull);
      expect(rMissing.remainingDistance, equals('12.4 km'));

      final rMalformed = NavigationData.parseDestinationDetails('150 m', 'Calculating...', '-- • --', '', '150 m');
      expect(rMalformed.eta, isNull);
      expect(rMalformed.remainingDistance, isNull);
    });
  });

  group('ISSUE 3: Rider Name Greeting & Lifecycle Tests', () {
    test('6. Saved rider name is retrieved and passed to TFT welcome', () async {
      final appState = AppStateProvider();
      await appState.setRiderName('Sriram');

      navigationChannelCalls.clear();
      await appState.sendTftWelcomeMessage(force: true);

      final welcomeCall = navigationChannelCalls.firstWhere(
        (c) => c.method == 'sendTftWelcomeMessage',
      );
      expect(welcomeCall.arguments['riderName'], equals('Sriram'));
      expect(appState.riderDisplayName, equals('Sriram'));

      appState.dispose();
    });

    test('7. Empty rider name falls back safely to generic Rider', () async {
      final appState = AppStateProvider();
      await appState.setRiderName('');

      navigationChannelCalls.clear();
      await appState.sendTftWelcomeMessage(force: true);

      final welcomeCall = navigationChannelCalls.firstWhere(
        (c) => c.method == 'sendTftWelcomeMessage',
      );
      expect(welcomeCall.arguments['riderName'], equals('Rider'));
      expect(appState.riderDisplayName, equals('Rider'));

      appState.dispose();
    });

    test('8. Greeting is sent once per session and not repeated on GPS updates', () async {
      final appState = AppStateProvider();
      await appState.setRiderName('Sriram');

      navigationChannelCalls.clear();
      await appState.sendTftWelcomeMessage();
      expect(navigationChannelCalls.where((c) => c.method == 'sendTftWelcomeMessage').length, equals(1));

      // Simulate subsequent GPS coordinate feeds
      appState.feedGpsLocationForTesting(
        GpsPoint(
          latitude: 13.0827,
          longitude: 80.2707,
          altitude: 10.0,
          speedKmh: 40.0,
          accuracyMeters: 5.0,
          timestamp: DateTime.now(),
        ),
      );
      // Verify no extra welcome calls were triggered
      expect(navigationChannelCalls.where((c) => c.method == 'sendTftWelcomeMessage').length, equals(1));

      // Disconnect resets the session flag
      await appState.disconnectDevice();
      expect(appState.hasSentWelcomeThisSession, isFalse);

      appState.dispose();
    });
  });
}
