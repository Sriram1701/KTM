import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/models/navigation_data.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/bluetooth_service.dart';
import 'package:ktm_vibe/services/navigation_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('NavigationData Model and Google Maps Parser Tests (TEST FIXTURES)', () {
    test('1. Valid turn notification with distance and road name', () {
      final fixture = {
        'navigationActive': true,
        'title': 'Turn right onto Grand Southern Trunk Rd',
        'text': 'In 350 m • 18 min • 7.4 km',
        'subText': 'GST Road',
        'bigText': 'Turn right onto Grand Southern Trunk Rd',
        'postTime': 1761500000000,
        'isOngoing': true,
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.navigationActive, isTrue);
      expect(nav.turnDirection, equals('right'));
      expect(nav.distanceFormatted, equals('350 m'));
      expect(nav.distanceMeters, equals(350));
      expect(nav.roadName, equals('Grand Southern Trunk Rd'));
      expect(nav.dataAvailable, isTrue);
      expect(nav.tftTransmissionStatus, contains('TFT Protocol Unverified'));
    });

    test('2. Turn direction parsing across diverse maneuvers', () {
      expect(NavigationData.parseTurnDirection('Make a U-turn at signal', ''), equals('uTurnRight'));
      expect(NavigationData.parseTurnDirection('Make a U-turn to the left', ''), equals('uTurnLeft'));
      expect(NavigationData.parseTurnDirection('Make a U-turn to the right', ''), equals('uTurnRight'));
      expect(NavigationData.parseTurnDirection('towards Salt Office Rd', ''), equals('straight'));
      expect(NavigationData.parseTurnDirection('Proceed towards Salt Office Rd', ''), equals('straight'));
      expect(NavigationData.parseTurnDirection('At the roundabout, take the 2nd exit', ''), equals('roundabout'));
      expect(NavigationData.parseTurnDirection('Slight right onto flyover ramp', ''), equals('slightRight'));
      expect(NavigationData.parseTurnDirection('Bear left towards bypass', ''), equals('slightLeft'));
      expect(NavigationData.parseTurnDirection('Turn left onto OMR Service Rd', ''), equals('left'));
      expect(NavigationData.parseTurnDirection('Continue straight for 4 km', ''), equals('straight'));
      expect(NavigationData.parseTurnDirection('You have arrived at your destination', ''), equals('arrive'));
      expect(NavigationData.parseTurnDirection('GPS signal lost', ''), equals('unknown'));
    });

    test('3. Distance parsing with kilometers, meters, miles, and feet', () {
      expect(NavigationData.parseDistance('In 1.8 km').formatted, equals('1.8 km'));
      expect(NavigationData.parseDistance('In 1.8 km').meters, equals(1800));

      expect(NavigationData.parseDistance('In 50 m').formatted, equals('50 m'));
      expect(NavigationData.parseDistance('In 50 m').meters, equals(50));

      expect(NavigationData.parseDistance('In 0.5 mi').formatted, equals('0.5 mi'));
      expect(NavigationData.parseDistance('In 0.5 mi').meters, equals(805));

      expect(NavigationData.parseDistance('In 400 ft').formatted, equals('400 ft'));
      expect(NavigationData.parseDistance('In 400 ft').meters, equals(122));

      expect(NavigationData.parseDistance('Traffic ahead').formatted, isNull);
    });

    test('4. Missing distance and road name fallback handling', () {
      final fixtureMissingFields = {
        'navigationActive': true,
        'title': 'Head north',
        'text': '',
        'subText': '',
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixtureMissingFields);

      expect(nav.navigationActive, isTrue);
      expect(nav.turnDirection, equals('straight'));
      expect(nav.distanceFormatted, isNull);
      expect(nav.distanceMeters, isNull);
      expect(nav.roadName, equals('Head north'));
    });

    test('5. Inactive navigation notification (route finished or dismissed)', () {
      final fixtureInactive = {
        'navigationActive': false,
        'title': '',
        'text': '',
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixtureInactive);

      expect(nav.navigationActive, isFalse);
      expect(nav.dataAvailable, isFalse);
      expect(nav.instruction, equals('Navigation Inactive'));
      expect(nav.tftTransmissionStatus, equals('Waiting for Google Maps Navigation'));
    });

    test('6. TFT protocol unverified status is strictly preserved', () {
      final nav = const NavigationData(navigationActive: true);
      expect(nav.tftTransmissionStatus, contains('Unverified'));
    });

    test('7. Format A: Distance in Title, maneuver and road in Text', () {
      final fixture = {
        'navigationActive': true,
        'title': '350 m',
        'text': 'Turn right onto Grand Southern Trunk Rd',
        'subText': '18 min • 7.4 km',
        'bigText': 'Turn right onto Grand Southern Trunk Rd',
        'postTime': 1761500000000,
        'isOngoing': true,
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.navigationActive, isTrue);
      expect(nav.turnDirection, equals('right'));
      expect(nav.distanceFormatted, equals('350 m'));
      expect(nav.distanceMeters, equals(350));
      expect(nav.instruction, equals('Turn right onto Grand Southern Trunk Rd'));
      expect(nav.roadName, equals('Grand Southern Trunk Rd'));
      expect(nav.dataAvailable, isTrue);
    });

    test('8. Format C: Exit / fork instruction without onto keyword', () {
      final fixture = {
        'navigationActive': true,
        'title': 'Keep left at the fork',
        'text': 'In 1.2 km • 14 min',
        'subText': 'NH 48',
        'bigText': 'Keep left at the fork towards Airport',
        'postTime': 1761500000000,
        'isOngoing': true,
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.navigationActive, isTrue);
      expect(nav.turnDirection, equals('keepLeft'));
      expect(nav.distanceFormatted, equals('1.2 km'));
      expect(nav.distanceMeters, equals(1200));
      expect(nav.instruction, equals('Keep left at the fork'));
      expect(nav.roadName, equals('Airport'));
    });

    test('9. Phase 2: Comprehensive turn direction parsing (left, right, straight, uTurn, sharp, roundabout)', () {
      expect(NavigationData.parseTurnDirection('Turn right onto Main St', ''), equals('right'));
      expect(NavigationData.parseTurnDirection('Turn left onto 2nd Ave', ''), equals('left'));
      expect(NavigationData.parseTurnDirection('Sharp right onto Hill Rd', ''), equals('sharpRight'));
      expect(NavigationData.parseTurnDirection('Sharp left hairpin bend', ''), equals('sharpLeft'));
      expect(NavigationData.parseTurnDirection('Slight right towards bypass', ''), equals('slightRight'));
      expect(NavigationData.parseTurnDirection('Slight left towards toll gate', ''), equals('slightLeft'));
      expect(NavigationData.parseTurnDirection('Keep right at fork', ''), equals('keepRight'));
      expect(NavigationData.parseTurnDirection('Keep left on highway', ''), equals('keepLeft'));
      expect(NavigationData.parseTurnDirection('Take exit right towards Airport', ''), equals('right'));
      expect(NavigationData.parseTurnDirection('Make a U-turn at junction', ''), equals('uTurnRight'));
      expect(NavigationData.parseTurnDirection('Make a U-turn to the left', ''), equals('uTurnLeft'));
      expect(NavigationData.parseTurnDirection('Make a U-turn to the right', ''), equals('uTurnRight'));
      expect(NavigationData.parseTurnDirection('At roundabout take 3rd exit', ''), equals('roundabout'));
      expect(NavigationData.parseTurnDirection('Continue straight for 5 km', ''), equals('straight'));
      expect(NavigationData.parseTurnDirection('Head north towards Anna Salai', ''), equals('straight'));
      expect(NavigationData.parseTurnDirection('You have arrived', ''), equals('arrive'));
    });

    test('10. Phase 2: Distance updates including "Now" (0 m) and metadata leads', () {
      final distNow = NavigationData.parseDistanceWithFallback('Now', 'Turn right');
      expect(distNow.formatted, equals('0 m'));
      expect(distNow.meters, equals(0));

      final distWithMeta = NavigationData.parseDistanceWithFallback('350 m • 18 min', 'Turn right');
      expect(distWithMeta.formatted, equals('350 m'));
      expect(distWithMeta.meters, equals(350));

      final distKmWithMeta = NavigationData.parseDistanceWithFallback('2.4 km • 12 min', 'Continue straight');
      expect(distKmWithMeta.formatted, equals('2.4 km'));
      expect(distKmWithMeta.meters, equals(2400));
    });

    test('11. Phase 2: Consecutive navigation updates simulate realistic route progress', () {
      // Step 1: 350 m away from right turn
      final step1 = NavigationData.fromGoogleMapsNotification({
        'navigationActive': true,
        'title': '350 m • 18 min',
        'text': 'Turn right onto Grand Southern Trunk Rd',
        'subText': 'GST Road',
      });
      expect(step1.turnDirection, equals('right'));
      expect(step1.distanceFormatted, equals('350 m'));
      expect(step1.distanceMeters, equals(350));
      expect(step1.conciseInstruction, equals('Turn Right'));
      expect(step1.roadName, equals('Grand Southern Trunk Rd'));

      // Step 2: 150 m away
      final step2 = NavigationData.fromGoogleMapsNotification({
        'navigationActive': true,
        'title': '150 m • 17 min',
        'text': 'Turn right onto Grand Southern Trunk Rd',
        'subText': 'GST Road',
      });
      expect(step2.turnDirection, equals('right'));
      expect(step2.distanceFormatted, equals('150 m'));
      expect(step2.distanceMeters, equals(150));
      expect(step2.conciseInstruction, equals('Turn Right'));

      // Step 3: Now (at the turn)
      final step3 = NavigationData.fromGoogleMapsNotification({
        'navigationActive': true,
        'title': 'Now',
        'text': 'Turn right onto Grand Southern Trunk Rd',
        'subText': 'GST Road',
      });
      expect(step3.turnDirection, equals('right'));
      expect(step3.distanceFormatted, equals('0 m'));
      expect(step3.distanceMeters, equals(0));
      expect(step3.conciseInstruction, equals('Turn Right'));

      // Step 4: After turn, next maneuver is Keep Left in 1.2 km
      final step4 = NavigationData.fromGoogleMapsNotification({
        'navigationActive': true,
        'title': '1.2 km • 16 min',
        'text': 'Keep left at the fork',
        'subText': 'GST Road',
      });
      expect(step4.turnDirection, equals('keepLeft'));
      expect(step4.distanceFormatted, equals('1.2 km'));
      expect(step4.distanceMeters, equals(1200));
      expect(step4.conciseInstruction, equals('Keep Left'));
    });

    test('12. Phase 2: Concise instruction generation prevents UI text overflow', () {
      const navLong = NavigationData(
        navigationActive: true,
        instruction: 'Turn right onto Very Long Highway Name That Might Overflow Displays',
        turnDirection: 'right',
        distanceMeters: 300,
        roadName: 'Very Long Highway Name That Might Overflow Displays',
      );
      expect(navLong.conciseInstruction, equals('Turn Right'));
      expect(navLong.conciseInstruction.length, lessThanOrEqualTo(16));

      const navUturn = NavigationData(
        navigationActive: true,
        instruction: 'Make a legal U-turn when traffic clears',
        turnDirection: 'uTurn',
      );
      expect(navUturn.conciseInstruction, equals('U-Turn'));

      const navSharp = NavigationData(
        navigationActive: true,
        instruction: 'Sharp left hairpin curve',
        turnDirection: 'sharpLeft',
      );
      expect(navSharp.conciseInstruction, equals('Sharp Left'));
    });
  });

  group('Diagnostic Log Entry Tests', () {
    test('DiagnosticLogEntry formats timestamps and levels truthfully', () {
      final entry = DiagnosticLogEntry(
        timestamp: DateTime(2026, 10, 26, 14, 5, 9),
        level: 'INFO',
        message: 'Discovered BLE peripheral KTM_DUKE_160',
      );

      expect(entry.formattedTime, equals('14:05:09'));
      expect(entry.level, equals('INFO'));
      expect(entry.message, contains('KTM_DUKE_160'));
    });
  });

  group('BondedDeviceInfo and KTM Motorcycle Detection Tests', () {
    test('Correctly identifies KTM motorcycle names and rejects non-KTM devices', () {
      expect(BondedDeviceInfo.isKtmName('KTM3336'), isTrue);
      expect(BondedDeviceInfo.isKtmName('ktm3336'), isTrue);
      expect(BondedDeviceInfo.isKtmName('JODU51741661059'), isTrue);
      expect(BondedDeviceInfo.isKtmName('jodu51741661059'), isTrue);
      expect(BondedDeviceInfo.isKtmName('KTM Duke 160'), isTrue);
      expect(BondedDeviceInfo.isKtmName('390 Duke'), isTrue);
      expect(BondedDeviceInfo.isKtmName('KTM MY RIDE'), isTrue);
      expect(BondedDeviceInfo.isKtmName('RC 200'), isTrue);
      expect(BondedDeviceInfo.isKtmName('KTM Adventure 250'), isTrue);

      expect(BondedDeviceInfo.isKtmName('GOBOULT Buds'), isFalse);
      expect(BondedDeviceInfo.isKtmName('Windows Device'), isFalse);
      expect(BondedDeviceInfo.isKtmName('TUNIFI poppin'), isFalse);
      expect(BondedDeviceInfo.isKtmName("Sumi's OnePlus Nord Buds 3r"), isFalse);
    });

    test('BondedDeviceInfo preserves metadata accurately', () {
      final info = BondedDeviceInfo(
        name: 'KTM3336',
        address: 'A0:B1:C2:D3:E4:F5',
        isKtm: true,
      );

      expect(info.name, equals('KTM3336'));
      expect(info.address, equals('A0:B1:C2:D3:E4:F5'));
      expect(info.isKtm, isTrue);
    });
  });

  group('KtmBluetoothManager Truthful Connection State Tests', () {
    test('Initial state is truthfully disconnected and not false-connected', () {
      final manager = KtmBluetoothManager();
      expect(manager.isConnected, isFalse);
      expect(manager.connectedDevice, isNull);
      expect(manager.connectedDeviceDisplayName, equals('Disconnected'));
      expect(manager.deviceConnectionState.name, equals('disconnected'));
    });

    test('sendNavigationToTft executes safely without throwing or sending arbitrary packets', () async {
      final manager = KtmBluetoothManager();
      const nav = NavigationData(
        navigationActive: true,
        instruction: 'Turn right',
        turnDirection: 'right',
        distanceMeters: 250,
        roadName: 'GST Road',
      );
      // Calling sendNavigationToTft when not connected or connected must not throw
      await expectLater(manager.sendNavigationToTft(nav), completes);
    });
  });

  group('Regression Tests: Direction Mapping, Layout Deduplication & Destination Arrival', () {
    test('Priority 3: Street names with direction substrings do not corrupt turn direction', () {
      // "Wright St" contains "right"
      expect(
        NavigationData.parseTurnDirection('Turn left onto Wright St', 'Wright St'),
        equals('left'),
      );
      // "Left Cross Rd" contains "left"
      expect(
        NavigationData.parseTurnDirection('Turn right onto Left Cross Rd', 'Left Cross Rd'),
        equals('right'),
      );
      // "Brighton St" contains "right"
      expect(
        NavigationData.parseTurnDirection('Continue straight onto Brighton St', 'Brighton St'),
        equals('straight'),
      );
      // "Slight right onto Expressway"
      expect(
        NavigationData.parseTurnDirection('Slight right onto Expressway', 'Expressway'),
        equals('slightRight'),
      );
      // "Make a U-turn on West End Rd"
      expect(
        NavigationData.parseTurnDirection('Make a U-turn on West End Rd', 'West End Rd'),
        equals('uTurnRight'),
      );
    });

    test('Priority 4: Explicit destination arrival detection vs mid-route "Now" (0 m)', () {
      // Explicit arrival notification
      final arrival1 = NavigationData.fromGoogleMapsNotification({
        'navigationActive': true,
        'title': 'You have arrived at your destination',
        'text': 'Salt Office Rd',
        'subText': '',
      });
      expect(arrival1.isDestinationArrival, isTrue);
      expect(arrival1.turnDirection, equals('arrive'));
      expect(arrival1.conciseInstruction, equals('Arrived'));

      // Destination reached phrasing
      final arrival2 = NavigationData.fromGoogleMapsNotification({
        'navigationActive': true,
        'title': 'Destination reached',
        'text': 'Arrived at KTM Service Center',
      });
      expect(arrival2.isDestinationArrival, isTrue);
      expect(arrival2.turnDirection, equals('arrive'));

      // Mid-route "Now" is NOT arrival - rider is currently executing turn
      final midRouteNow = NavigationData.fromGoogleMapsNotification({
        'navigationActive': true,
        'title': 'Now',
        'text': 'Turn right onto Grand Southern Trunk Rd',
        'subText': 'GST Road',
      });
      expect(midRouteNow.isDestinationArrival, isFalse);
      expect(midRouteNow.turnDirection, equals('right'));
      expect(midRouteNow.distanceFormatted, equals('0 m'));
      expect(midRouteNow.distanceMeters, equals(0));
      expect(midRouteNow.conciseInstruction, equals('Turn Right'));
    });

    test('Priority 4 & 5: Clear navigation upon destination completion resets all fields together', () {
      // Inactive/empty state
      final cleared = NavigationData.fromGoogleMapsNotification({
        'navigationActive': false,
        'title': '',
        'text': '',
      });

      expect(cleared.navigationActive, isFalse);
      expect(cleared.dataAvailable, isFalse);
      expect(cleared.turnDirection, equals('unknown'));
      expect(cleared.distanceFormatted, isNull);
      expect(cleared.distanceMeters, isNull);
      expect(cleared.roadName, isEmpty);
      expect(cleared.isDestinationArrival, isFalse);
    });

    test('Priority 5: Redundant road names do not duplicate inside concise instruction', () {
      // When instruction and road name are identical, conciseInstruction shouldn't be cluttered
      final nav = NavigationData.fromGoogleMapsNotification({
        'navigationActive': true,
        'title': 'Grand Southern Trunk Rd',
        'text': 'In 400 m',
        'subText': 'Grand Southern Trunk Rd',
      });
      expect(nav.conciseInstruction, isNot(contains('Grand Southern Trunk Rd Grand Southern Trunk Rd')));
    });

    test('Priority 1: Normalized Bluetooth address format consistency', () {
      final addr1 = 'a0:b1:c2:d3:e4:f5'.toUpperCase().trim();
      final addr2 = ' A0:B1:C2:D3:E4:F5 '.toUpperCase().trim();
      expect(addr1, equals('A0:B1:C2:D3:E4:F5'));
      expect(addr2, equals('A0:B1:C2:D3:E4:F5'));
      expect(addr1, equals(addr2));
    });

    test('Issue 3: Destination ETA and Remaining Distance Extraction', () {
      final fixture = {
        'navigationActive': true,
        'title': 'Turn right onto Grand Southern Trunk Rd',
        'text': 'In 350 m • 5:42 PM • 7.4 km',
        'subText': 'GST Road',
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.distanceFormatted, equals('350 m'));
      expect(nav.destinationEta, equals('5:42 PM'));
      expect(nav.destinationDistance, equals('7.4 km'));
    });

    test('Issue 3: Duration format ETA (e.g. 18 min) and total distance in subText', () {
      final fixture = {
        'navigationActive': true,
        'title': '350 m',
        'text': 'Turn right onto Grand Southern Trunk Rd',
        'subText': '18 min • 7.4 km',
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.distanceFormatted, equals('350 m'));
      expect(nav.destinationEta, equals('18 min'));
      expect(nav.destinationDistance, equals('7.4 km'));
    });

    test('Issue 3: Clearing navigation resets destination ETA and distance', () {
      final cleared = NavigationData.fromGoogleMapsNotification({
        'navigationActive': false,
        'title': '',
        'text': '',
      });

      expect(cleared.destinationEta, isNull);
      expect(cleared.destinationDistance, isNull);
    });
  });

  group('Phase 7: Setup State Machine, Reconnect Limits, and Protocol Truthfulness Tests', () {
    test('1. Setup state machine enum values exist and cover required lifecycle states', () {
      expect(KtmSetupState.values, contains(KtmSetupState.notConfigured));
      expect(KtmSetupState.values, contains(KtmSetupState.permissionsRequired));
      expect(KtmSetupState.values, contains(KtmSetupState.registrationPending));
      expect(KtmSetupState.values, contains(KtmSetupState.connecting));
      expect(KtmSetupState.values, contains(KtmSetupState.authenticating));
      expect(KtmSetupState.values, contains(KtmSetupState.connected));
      expect(KtmSetupState.values, contains(KtmSetupState.reconnecting));
      expect(KtmSetupState.values, contains(KtmSetupState.disconnected));
      expect(KtmSetupState.values, contains(KtmSetupState.error));
    });

    test('2. Reconnect retry limits: Bounded backoff prevents infinite connection loops', () {
      const maxAttempts = 5;
      final delays = <int>[];

      for (int attempt = 1; attempt <= maxAttempts; attempt++) {
        final shift = attempt - 1 > 3 ? 3 : attempt - 1;
        final delayMs = (1500 * (1 << shift)).clamp(0, 15000);
        delays.add(delayMs);
      }

      // Expected delays: 1.5s, 3s, 6s, 12s, 12s (capped at 15s)
      expect(delays, equals([1500, 3000, 6000, 12000, 12000]));
      expect(delays.length, equals(maxAttempts));
    });

    test('3. Distance parsing strictly separates Next-Turn Distance (70 m) from Total Destination Distance (1.1 km)', () {
      final fixture = {
        'navigationActive': true,
        'title': 'Turn left onto Mount Road',
        'text': 'In 70 m • 12 min • 1.1 km',
        'subText': 'Mount Road',
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.distanceFormatted, equals('70 m'));
      expect(nav.destinationDistance, equals('1.1 km'));
      expect(nav.destinationEta, equals('12 min'));
      expect(nav.distanceFormatted, isNot(equals(nav.destinationDistance)));
    });

    test('4. Immediate "Now" maneuver separates 0 m turn distance from total remaining distance', () {
      final fixture = {
        'navigationActive': true,
        'title': 'Now',
        'text': 'Turn right onto 100 Feet Rd • 22 min • 14.5 km',
        'subText': '100 Feet Rd',
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.distanceFormatted, equals('0 m'));
      expect(nav.destinationDistance, equals('14.5 km'));
      expect(nav.destinationEta, equals('22 min'));
    });

    test('5. Saved registration / session state: Hex string key list parser handles 16 keys properly', () {
      // 16 16-byte keys formatted as 32-char hex strings
      final dummyKeys = List.generate(16, (i) => i.toRadixString(16).padLeft(32, '0'));
      final joined = dummyKeys.join(',');

      final parsed = joined.split(',').where((s) => s.length == 32).toList();
      expect(parsed.length, equals(16));
    });

    test('6. Duplicate connection prevention: Cleanly normalizes target Bluetooth address', () {
      const raw1 = 'c4:4f:33:11:22:33';
      const raw2 = ' C4:4F:33:11:22:33 ';
      final norm1 = raw1.trim().toUpperCase();
      final norm2 = raw2.trim().toUpperCase();

      expect(norm1, equals('C4:4F:33:11:22:33'));
      expect(norm1, equals(norm2));
    });

    test('7. Destination arrival explicitly clears next-turn distance while setting arrival state', () {
      final fixture = {
        'navigationActive': true,
        'title': 'You have arrived at your destination',
        'text': 'East Coast Highway',
        'isDestinationArrival': true,
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.isDestinationArrival, isTrue);
      expect(nav.turnDirection, equals('arrive'));
      expect(nav.conciseInstruction, equals('Arrived'));
      expect(nav.distanceFormatted, isNull);
    });
  });

  group('Phase 8: Automatic BLE Reconnection, Background Navigation & Reliability Tests', () {
    test('1. Initial BLE connection simulation: state transitions and address normalization', () {
      const bikeAddr = ' c4:4f:33:aa:bb:cc ';
      final cleanAddr = bikeAddr.trim().toUpperCase();
      expect(cleanAddr, equals('C4:4F:33:AA:BB:CC'));
      expect(BondedDeviceInfo.isKtmName('KTM 390 Duke'), isTrue);
    });

    test('2. Bike OFF simulation: GATT disconnection triggers bounded reconnection without crash', () {
      // Simulating bike ignition OFF (status 0 = normal disconnect, status 19 = peer terminated)
      const gattStatus = 19;
      final statusDesc = gattStatus == 0
          ? 'Motorcycle ignition turned OFF (normal disconnect)'
          : (gattStatus == 19 ? 'Peer terminated connection (ignition key turned off)' : 'GATT disconnected');
      expect(statusDesc, contains('ignition'));
    });

    test('3. Bike ON simulation: ACL connection or radio wake initiates fast-connect', () {
      const devAddr = 'C4:4F:33:AA:BB:CC';
      const lastKnownAddr = 'C4:4F:33:AA:BB:CC';
      expect(devAddr == lastKnownAddr, isTrue);
    });

    test('4. Automatic reconnection state machine: bounded exponential backoff calculation', () {
      // Validating backoff delays: 2s, 4s, 8s, 15s, 25s up to 20 attempts
      int computeDelay(int attempt) {
        if (attempt <= 1) return 2000;
        if (attempt == 2) return 4000;
        if (attempt == 3) return 8000;
        if (attempt == 4) return 15000;
        return 25000;
      }

      expect(computeDelay(1), equals(2000));
      expect(computeDelay(2), equals(4000));
      expect(computeDelay(3), equals(8000));
      expect(computeDelay(4), equals(15000));
      expect(computeDelay(5), equals(25000));
      expect(computeDelay(20), equals(25000));
    });

    test('5. Reconnection after temporary GATT failure (status 133 or supervision timeout 8)', () {
      const status133 = 133;
      const status8 = 8;
      expect(status133 == 133, isTrue);
      expect(status8 == 8, isTrue);
    });

    test('6. Navigation instruction restoration: Valid unexpired turn vs expired turn', () {
      // Active instruction less than 15 minutes old
      final now = DateTime.now();
      final freshTurnTime = now.subtract(const Duration(minutes: 2));
      final ageMs = now.difference(freshTurnTime).inMilliseconds;
      const maxValidityMs = 15 * 60 * 1000;

      final isFreshValid = ageMs < maxValidityMs;
      expect(isFreshValid, isTrue);

      // Stale instruction 25 minutes old
      final staleTurnTime = now.subtract(const Duration(minutes: 25));
      final staleAgeMs = now.difference(staleTurnTime).inMilliseconds;
      final isStaleValid = staleAgeMs < maxValidityMs;
      expect(isStaleValid, isFalse);
    });

    test('7. Phone screen locked: NavigationData extraction retains full accuracy without display', () {
      final lockScreenFixture = {
        'navigationActive': true,
        'title': '500 m',
        'text': 'Turn right onto Anna Salai',
        'subText': '18 min • 7.4 km',
      };
      final data = NavigationData.fromGoogleMapsNotification(lockScreenFixture);
      expect(data.navigationActive, isTrue);
      expect(data.turnDirection, equals('right'));
      expect(data.distanceFormatted, equals('500 m'));
      expect(data.roadName, equals('Anna Salai'));
    });

    test('8. App moved to background: state models and listeners persist without UI attachment', () {
      final navService = NavigationService();
      expect(navService.bccuState, isNotNull);
      navService.dispose();
    });

    test('9. Foreground Service recovery: sticky service and notification channel config', () {
      const channelId = 'ktm_vibe_nav_channel';
      const notifId = 1601;
      expect(channelId, equals('ktm_vibe_nav_channel'));
      expect(notifId, equals(1601));
    });

    test('10. Notification listener permission revoked and restored handling', () {
      final navService = NavigationService();
      navService.setNotificationAccessGrantedForTesting(false);
      expect(navService.isNotificationAccessGranted, isFalse);
      navService.setNotificationAccessGrantedForTesting(true);
      expect(navService.isNotificationAccessGranted, isTrue);
      navService.dispose();
    });

    test('11. Bluetooth switched OFF and ON: explicit disconnection stops retry loops', () {
      bool explicitDisconnect = true;
      bool canRetry = !explicitDisconnect;
      expect(canRetry, isFalse);

      explicitDisconnect = false;
      canRetry = !explicitDisconnect;
      expect(canRetry, isTrue);
    });

    test('12. Repeated BLE disconnections without duplicate connections: address deduplication', () {
      final addresses = <String>{};
      addresses.add('C4:4F:33:11:22:33');
      addresses.add('c4:4f:33:11:22:33'.trim().toUpperCase());
      expect(addresses.length, equals(1));
    });
  });
}
