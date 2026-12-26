import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/models/navigation_data.dart';

void main() {
  group('READY TO NAVIGATE – Phase 7 Test 5A: TFT Navigation Parsing Correction Tests', () {
    test('1. Straight Direction: "towards [Road]" parses as straight and extracts road name', () {
      final fixture = {
        'navigationActive': true,
        'title': 'towards Salt Office Rd',
        'text': '18 min • 7.4 km • 5:42 PM',
        'subText': '',
        'bigText': '',
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.navigationActive, isTrue);
      expect(nav.turnDirection, equals('straight'));
      expect(nav.instruction, equals('Continue'));
      expect(nav.conciseInstruction, equals('Continue'));
      expect(nav.roadName, equals('Salt Office Rd'));
      expect(nav.distanceFormatted, isNull);
      expect(nav.destinationDistance, equals('7.4 km'));
      expect(nav.destinationEta, equals('5:42 PM'));
    });

    test('2. Straight Direction: "Proceed towards [Road]" parses as straight and extracts road name', () {
      final fixture = {
        'navigationActive': true,
        'title': 'Proceed towards Anna Salai',
        'text': '12 min • 4.5 km',
        'subText': '',
        'bigText': '',
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.turnDirection, equals('straight'));
      expect(nav.instruction, equals('Continue'));
      expect(nav.conciseInstruction, equals('Continue'));
      expect(nav.roadName, equals('Anna Salai'));
      expect(nav.distanceFormatted, isNull);
      expect(nav.destinationDistance, equals('4.5 km'));
      expect(nav.destinationEta, equals('12 min'));
    });

    test('3. U-Turn Direction: Unspecified U-turn defaults to uTurnRight for Indian riding context', () {
      expect(NavigationData.parseTurnDirection('Make a U-turn', ''), equals('uTurnRight'));
      expect(NavigationData.parseTurnDirection('Make a U-turn at signal', ''), equals('uTurnRight'));
      expect(NavigationData.parseTurnDirection('Make a U-turn onto OMR', ''), equals('uTurnRight'));
      expect(NavigationData.parseTurnDirection('U-turn ahead', ''), equals('uTurnRight'));
    });

    test('4. U-Turn Direction: Explicit left and right U-turns are strictly honored', () {
      expect(NavigationData.parseTurnDirection('Make a U-turn to the left', ''), equals('uTurnLeft'));
      expect(NavigationData.parseTurnDirection('U-turn left at median opening', ''), equals('uTurnLeft'));
      expect(NavigationData.parseTurnDirection('Make a U-turn to the right', ''), equals('uTurnRight'));
      expect(NavigationData.parseTurnDirection('U-turn right at roundabout', ''), equals('uTurnRight'));
    });

    test('5. Example A: Full turn notification cleanly separates Next-Turn (350 m) from Remaining (7.4 km)', () {
      final fixture = {
        'navigationActive': true,
        'title': 'Turn right onto Anna Salai',
        'text': 'In 350 m • 18 min • 7.4 km • 5:42 PM',
        'subText': 'Anna Salai',
        'bigText': '',
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.turnDirection, equals('right'));
      expect(nav.conciseInstruction, equals('Turn Right'));
      expect(nav.roadName, equals('Anna Salai'));
      expect(nav.distanceFormatted, equals('350 m'));
      expect(nav.distanceMeters, equals(350));
      expect(nav.destinationDistance, equals('7.4 km'));
      expect(nav.destinationEta, equals('5:42 PM'));
    });

    test('6. Example B: Straight segment preserves 7.4 km and does not invent next-turn distance', () {
      final fixture = {
        'navigationActive': true,
        'title': 'towards Salt Office Rd',
        'text': '18 min • 7.4 km • 5:42 PM',
        'subText': '',
        'bigText': '',
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.turnDirection, equals('straight'));
      expect(nav.roadName, equals('Salt Office Rd'));
      // Next turn distance must be null / empty so 0705 is not falsely asserted
      expect(nav.distanceFormatted, isNull);
      expect(nav.distanceMeters, isNull);
      // Route summary distance is cleanly preserved
      expect(nav.destinationDistance, equals('7.4 km'));
      expect(nav.destinationEta, equals('5:42 PM'));
    });

    test('7. Regressions: Standard maneuvers remain accurate and untruncated', () {
      expect(NavigationData.parseTurnDirection('Turn left onto 100 Feet Rd', ''), equals('left'));
      expect(NavigationData.parseTurnDirection('Turn right onto GST Rd', ''), equals('right'));
      expect(NavigationData.parseTurnDirection('Slight left towards bypass', ''), equals('slightLeft'));
      expect(NavigationData.parseTurnDirection('Slight right onto expressway', ''), equals('slightRight'));
      expect(NavigationData.parseTurnDirection('Sharp left hairpin bend', ''), equals('sharpLeft'));
      expect(NavigationData.parseTurnDirection('Sharp right mountain road', ''), equals('sharpRight'));
      expect(NavigationData.parseTurnDirection('Keep left on highway', ''), equals('keepLeft'));
      expect(NavigationData.parseTurnDirection('Keep right at fork', ''), equals('keepRight'));
      expect(NavigationData.parseTurnDirection('Continue straight for 10 km', ''), equals('straight'));
      expect(NavigationData.parseTurnDirection('You have arrived at your destination', ''), equals('arrive'));
    });

    test('8. Immediate "Now" maneuver maps to 0 m while preserving destination metadata', () {
      final fixture = {
        'navigationActive': true,
        'title': 'Now',
        'text': 'Turn left onto Mount Road • 15 min • 6.2 km',
        'subText': '',
        'bigText': '',
      };

      final nav = NavigationData.fromGoogleMapsNotification(fixture);

      expect(nav.turnDirection, equals('left'));
      expect(nav.distanceFormatted, equals('0 m'));
      expect(nav.distanceMeters, equals(0));
      expect(nav.roadName, equals('Mount Road'));
      expect(nav.destinationDistance, equals('6.2 km'));
    });
  });
}
