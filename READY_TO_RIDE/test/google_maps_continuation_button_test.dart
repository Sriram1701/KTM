// ignore_for_file: depend_on_referenced_packages

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class MockUrlLauncherPlatform extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  String? launchedUrl;
  LaunchOptions? lastOptions;
  bool canLaunchResult = true;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => canLaunchResult;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launchedUrl = url;
    lastOptions = options;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockUrlLauncherPlatform mockLauncher;

  setUp(() {
    mockLauncher = MockUrlLauncherPlatform();
    UrlLauncherPlatform.instance = mockLauncher;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/navigation'),
      (call) async => null,
    );
  });

  Widget createTestWidget({AppStateProvider? customState}) {
    return ChangeNotifierProvider<AppStateProvider>(
      create: (_) => customState ?? AppStateProvider(),
      child: const MaterialApp(
        home: NavigationScreen(),
      ),
    );
  }

  group('Google Maps Continuation Button Tests', () {
    testWidgets('1. Button renders with exact label "Continue in Google Maps" and map icon', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Continue in Google Maps'), findsOneWidget);
      expect(find.byIcon(Icons.map_rounded), findsOneWidget);
      expect(find.byIcon(Icons.open_in_new_rounded), findsOneWidget);
    });

    testWidgets('2. "Saved Places" button remains intact and unaffected', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Saved Places'), findsOneWidget);
      expect(find.byIcon(Icons.bookmark_border_rounded), findsOneWidget);
    });

    testWidgets('3. Tapping button without destination opens Google Maps directly', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pump(const Duration(milliseconds: 300));

      final button = find.text('Continue in Google Maps');
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.text('Please search or select a destination first to continue in Google Maps.'),
        findsNothing,
      );
      expect(mockLauncher.launchedUrl, isNotNull);
      expect(
        mockLauncher.launchedUrl,
        anyOf(startsWith('geo:'), equals('https://www.google.com/maps')),
      );
    });

    testWidgets('4. Tapping button with typed search query opens Google Maps intent', (tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pump(const Duration(milliseconds: 300));

      // Enter search query
      final textField = find.byType(TextField);
      await tester.enterText(textField, 'Chennai Central');
      await tester.pump(const Duration(milliseconds: 300));

      // Tap continuation button
      final button = find.text('Continue in Google Maps');
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 300));

      expect(mockLauncher.launchedUrl, contains('Chennai%20Central'));
    });

    testWidgets('5. Active navigation session uses destination and current GPS origin', (tester) async {
      final state = AppStateProvider();
      state.updateUserLocation(13.0827, 80.2707); // Chennai
      await state.startNavigationSession('Mahabalipuram');

      await tester.pumpWidget(createTestWidget(customState: state));
      await tester.pump(const Duration(milliseconds: 300));

      final button = find.text('Continue in Google Maps');
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 300));

      expect(mockLauncher.launchedUrl, isNotNull);
      expect(mockLauncher.launchedUrl, contains('Mahabalipuram'));
    });

    testWidgets('6. Falls back to web URL when native intent is unavailable', (tester) async {
      mockLauncher.canLaunchResult = false; // Native unavailable

      final state = AppStateProvider();
      state.updateUserLocation(13.0827, 80.2707);
      await state.startNavigationSession('Pondicherry');

      await tester.pumpWidget(createTestWidget(customState: state));
      await tester.pump(const Duration(milliseconds: 300));

      final button = find.text('Continue in Google Maps');
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 300));

      // Should attempt web fallback
      expect(mockLauncher.launchedUrl, contains('google.com/maps/dir'));
      expect(mockLauncher.launchedUrl, contains('Pondicherry'));
      expect(mockLauncher.launchedUrl, contains('origin=13.0827,80.2707'));
    });
  });
}
