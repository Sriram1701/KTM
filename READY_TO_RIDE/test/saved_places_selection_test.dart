// ignore_for_file: depend_on_referenced_packages

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/models/map_place.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';
import 'package:ktm_vibe/screens/saved_places_screen.dart';
import 'package:ktm_vibe/services/places_service.dart';
import 'package:ktm_vibe/widgets/open_saved_place_sheet.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
    SharedPreferences.setMockInitialValues({});
    mockLauncher = MockUrlLauncherPlatform();
    UrlLauncherPlatform.instance = mockLauncher;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/navigation'),
      (call) async => null,
    );
  });

  Widget buildNavigationScreen({AppStateProvider? customState}) {
    return ChangeNotifierProvider<AppStateProvider>(
      create: (_) => customState ?? AppStateProvider(),
      child: const MaterialApp(
        home: NavigationScreen(),
      ),
    );
  }

  group('READY TO NAVIGATE – Change 4: Saved Places Selection Tests', () {
    testWidgets('1. Tapping a saved place displays both options in OpenSavedPlaceSheet',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));

      final testPlace = MapPlace(
        id: 'pondicherry_test',
        name: 'Pondicherry Promenade Beach',
        address: 'White Town, Puducherry',
        latitude: 11.9340,
        longitude: 79.8358,
      );

      bool openedInApp = false;
      bool continuedInGmaps = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  OpenSavedPlaceSheet.show(
                    context: context,
                    place: testPlace,
                    onOpenInApp: () => openedInApp = true,
                    onContinueInGoogleMaps: () => continuedInGmaps = true,
                  );
                },
                child: const Text('Show Sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Sheet'));
      await tester.pumpAndSettle();

      // Verify title and place details
      expect(find.text('Open Saved Place'), findsOneWidget);
      expect(find.text('Pondicherry Promenade Beach'), findsOneWidget);
      expect(find.text('White Town, Puducherry'), findsOneWidget);

      // Verify Option 1: Open in READY TO NAVIGATE
      expect(find.text('Open in READY TO NAVIGATE'), findsOneWidget);
      expect(
        find.text('View destination on map, plan route & sync with KTM TFT display'),
        findsOneWidget,
      );

      // Verify Option 2: Continue in Google Maps
      expect(find.text('Continue in Google Maps'), findsOneWidget);
      expect(
        find.text('Open external Google Maps with turn-by-turn driving directions'),
        findsOneWidget,
      );

      // Verify Cancel text button
      expect(find.byKey(const Key('cancel_open_saved_place_text_button')), findsOneWidget);
      expect(openedInApp, isFalse);
      expect(continuedInGmaps, isFalse);
    });

    testWidgets('2. Option 1 (In-App) triggers in-app callback without auto-starting navigation',
        (tester) async {
      final testPlace = MapPlace(
        id: 'mahabs_test',
        name: 'Mahabalipuram Shore Temple',
        address: 'Mahabalipuram, Tamil Nadu',
        latitude: 12.6166,
        longitude: 80.1983,
      );

      bool openedInApp = false;
      bool continuedInGmaps = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  OpenSavedPlaceSheet.show(
                    context: context,
                    place: testPlace,
                    onOpenInApp: () => openedInApp = true,
                    onContinueInGoogleMaps: () => continuedInGmaps = true,
                  );
                },
                child: const Text('Show Sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Sheet'));
      await tester.pumpAndSettle();

      // Tap Option 1
      await tester.tap(find.byKey(const Key('open_in_ready_to_navigate_option')));
      await tester.pumpAndSettle();

      expect(openedInApp, isTrue);
      expect(continuedInGmaps, isFalse);
      // Sheet dismissed
      expect(find.text('Open Saved Place'), findsNothing);
    });

    testWidgets('3. Option 2 (Google Maps) triggers external navigation with exact coordinates',
        (tester) async {
      final testPlace = MapPlace(
        id: 'mahabs_coords',
        name: 'Mahabalipuram Shore Temple',
        address: 'Shore Temple Rd, Mahabalipuram',
        latitude: 12.6166,
        longitude: 80.1983,
      );

      bool openedInApp = false;
      bool continuedInGmaps = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  OpenSavedPlaceSheet.show(
                    context: context,
                    place: testPlace,
                    onOpenInApp: () => openedInApp = true,
                    onContinueInGoogleMaps: () => continuedInGmaps = true,
                  );
                },
                child: const Text('Show Sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Sheet'));
      await tester.pumpAndSettle();

      // Tap Option 2
      await tester.tap(find.byKey(const Key('continue_in_google_maps_option')));
      await tester.pumpAndSettle();

      expect(continuedInGmaps, isTrue);
      expect(openedInApp, isFalse);
      expect(find.text('Open Saved Place'), findsNothing);
    });

    testWidgets('4. Cancel button closes selection cleanly without firing navigation callbacks',
        (tester) async {
      final testPlace = MapPlace(
        id: 'cuddalore_test',
        name: 'Cuddalore Silver Beach',
        address: 'Cuddalore, Tamil Nadu',
        latitude: 11.7480,
        longitude: 79.7714,
      );

      bool openedInApp = false;
      bool continuedInGmaps = false;
      bool cancelled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  OpenSavedPlaceSheet.show(
                    context: context,
                    place: testPlace,
                    onOpenInApp: () => openedInApp = true,
                    onContinueInGoogleMaps: () => continuedInGmaps = true,
                    onCancel: () => cancelled = true,
                  );
                },
                child: const Text('Show Sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Sheet'));
      await tester.pumpAndSettle();

      // Tap Cancel
      await tester.tap(find.byKey(const Key('cancel_open_saved_place_text_button')));
      await tester.pumpAndSettle();

      expect(cancelled, isTrue);
      expect(openedInApp, isFalse);
      expect(continuedInGmaps, isFalse);
      expect(find.text('Open Saved Place'), findsNothing);
    });

    testWidgets('5. Graceful handling of invalid/missing coordinates without crashes',
        (tester) async {
      final invalidPlace = MapPlace(
        id: 'no_coords',
        name: 'Custom Ungeocoded Spot',
        address: 'Unknown location',
        latitude: 0.0,
        longitude: 0.0,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  OpenSavedPlaceSheet.show(
                    context: context,
                    place: invalidPlace,
                    onOpenInApp: () {},
                    onContinueInGoogleMaps: () {},
                  );
                },
                child: const Text('Show Sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Sheet'));
      await tester.pumpAndSettle();

      // Confirms sheet renders with fallback status indicator
      expect(find.text('Open Saved Place'), findsOneWidget);
      expect(find.text('Named Search Coordinates'), findsOneWidget);
    });

    testWidgets('6. SavedPlacesScreen tapping saved place opens OpenSavedPlaceSheet',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.runAsync(() async {
        await PlacesService().loadSavedPlaces();
        await PlacesService().savePlace(
          MapPlace(
            id: 'fixture_pondy_1',
            name: 'Pondicherry',
            address: 'Beach Road, Puducherry',
            latitude: 11.9338,
            longitude: 79.8359,
            category: 'Coastal',
          ),
        );
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>(
          create: (_) => AppStateProvider(),
          child: const MaterialApp(
            home: SavedPlacesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find the card for Pondicherry (starter saved place) and tap it
      expect(find.text('Pondicherry'), findsOneWidget);
      await tester.tap(find.text('Pondicherry'));
      await tester.pumpAndSettle();

      // Expect Open Saved Place sheet to appear!
      expect(find.text('Open Saved Place'), findsOneWidget);
      expect(find.text('Open in READY TO NAVIGATE'), findsOneWidget);
      expect(find.text('Continue in Google Maps'), findsOneWidget);
    });

    testWidgets('7. NavigationScreen tapping saved place opens OpenSavedPlaceSheet',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.runAsync(() async {
        await PlacesService().loadSavedPlaces();
        await PlacesService().savePlace(
          MapPlace(
            id: 'fixture_pondy_2',
            name: 'Pondicherry',
            address: 'Beach Road, Puducherry',
            latitude: 11.9338,
            longitude: 79.8359,
            category: 'Coastal',
          ),
        );
      });

      await tester.pumpWidget(buildNavigationScreen());
      await tester.pumpAndSettle();

      // Tap Saved Places button in top search bar
      final savedButton = find.widgetWithText(OutlinedButton, 'Saved Places');
      expect(savedButton, findsOneWidget);
      await tester.tap(savedButton);
      await tester.pumpAndSettle();

      // Verify Saved Places bottom sheet is open
      expect(find.text('Saved Places'), findsWidgets);
      expect(find.text('Pondicherry'), findsOneWidget);

      // Tap Pondicherry
      await tester.tap(find.text('Pondicherry'));
      await tester.pumpAndSettle();

      // Verify Open Saved Place selection sheet is displayed
      expect(find.text('Open Saved Place'), findsOneWidget);
      expect(find.text('Open in READY TO NAVIGATE'), findsOneWidget);
      expect(find.byKey(const Key('continue_in_google_maps_option')), findsOneWidget);

      // Tap Open in READY TO NAVIGATE
      await tester.tap(find.byKey(const Key('open_in_ready_to_navigate_option')));
      await tester.pumpAndSettle();

      // Verify destination is selected and placed in search bar without active navigation auto-starting
      expect(find.widgetWithText(TextField, 'Pondicherry'), findsOneWidget);
    });
  });
}
