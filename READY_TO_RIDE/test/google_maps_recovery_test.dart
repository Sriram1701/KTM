// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';
import 'package:ktm_vibe/services/navigation_service.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _MockUrlLauncher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final List<String> launchedUrls = [];
  bool Function(String url)? canLaunchPredicate;
  Future<bool> Function(String url, LaunchOptions options)? onLaunch;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async {
    if (canLaunchPredicate != null) {
      return canLaunchPredicate!(url);
    }
    return true;
  }

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launchedUrls.add(url);
    if (onLaunch != null) {
      return onLaunch!(url, options);
    }
    return true;
  }
}

class _FakeNavigationService extends NavigationService {
  bool isNavigationActiveOverride = false;

  @override
  bool get isNavigationActive => isNavigationActiveOverride;
}

class _TestAppState extends AppStateProvider {
  _TestAppState({super.navService})
      : super(enableNativeGps: false);

  int stopSessionCalls = 0;
  List<String>? callOrderRecorder;

  @override
  Future<void> stopNavigationSession() async {
    callOrderRecorder?.add('stop_session');
    stopSessionCalls++;
    await super.stopNavigationSession();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const navChannel = MethodChannel('com.readytonavigate.app/navigation');
  late _MockUrlLauncher mockLauncher;
  late _FakeNavigationService fakeNavService;
  late _TestAppState appState;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockLauncher = _MockUrlLauncher();
    UrlLauncherPlatform.instance = mockLauncher;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(navChannel, (call) async => null);
    fakeNavService = _FakeNavigationService();
    appState = _TestAppState(navService: fakeNavService);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(navChannel, null);
    appState.dispose();
  });

  Widget buildScreen({VoidCallback? onPostStopCompleted}) {
    return ChangeNotifierProvider<AppStateProvider>.value(
      value: appState,
      child: MaterialApp(
        home: NavigationScreen(onPostStopCompleted: onPostStopCompleted),
      ),
    );
  }

  void simulateLifecycleResume(WidgetTester tester) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  group('Change 17 – Google Maps 3-Retry Recovery', () {
    testWidgets('1. Launch failure triggers bounded maximum 3 automatic retries then shows Recovery UI',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      mockLauncher.onLaunch = (_, _) async => false;

      await tester.pumpWidget(buildScreen());
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      await tester.tap(find.text('Continue in Google Maps'));
      await tester.pump();
      expect(mockLauncher.launchedUrls.length, equals(1)); // initial attempt

      // 3 bounded automatic retries (1200ms each)
      for (var i = 0; i < 3; i++) {
        await tester.pump(NavigationScreen.externalMapsRetryDelay);
        await tester.pump();
      }
      expect(mockLauncher.launchedUrls.length, equals(4)); // 1 initial + 3 retries

      // No 4th automatic retry after extra time
      await tester.pump(const Duration(seconds: 5));
      expect(mockLauncher.launchedUrls.length, equals(4));

      await tester.pumpAndSettle();
      expect(find.text('Google Maps Recovery'), findsOneWidget);
      expect(find.text('Retries used: 3 / 3'), findsOneWidget);
      expect(find.byKey(const Key('maps_recovery_stop_button')), findsOneWidget);

      final retryBtn = tester.widget<ElevatedButton>(
        find.byKey(const Key('maps_recovery_retry_button')),
      );
      expect(retryBtn.onPressed, isNull);
    });

    testWidgets('2. Duplicate concurrent launch attempts are prevented while launch is in progress',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final completer = Completer<bool>();
      mockLauncher.onLaunch = (_, _) => completer.future;

      await tester.pumpWidget(buildScreen());
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      await tester.tap(find.text('Continue in Google Maps'));
      await tester.tap(find.text('Continue in Google Maps'));
      await tester.tap(find.text('Continue in Google Maps'));
      await tester.pump();

      expect(mockLauncher.launchedUrls.length, equals(1));

      completer.complete(true);
      await tester.pumpAndSettle();
      expect(mockLauncher.launchedUrls.length, equals(1));
    });

    testWidgets('3. Resume with inactive Maps displays Recovery UI without automatic relaunch',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(buildScreen());
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      await tester.tap(find.text('Continue in Google Maps'));
      await tester.pumpAndSettle();
      expect(mockLauncher.launchedUrls.length, equals(1));

      simulateLifecycleResume(tester);
      await tester.pumpAndSettle();

      // Never auto-relaunches on resume; shows Recovery UI instead
      expect(mockLauncher.launchedUrls.length, equals(1));
      expect(find.text('Google Maps Recovery'), findsOneWidget);
      expect(find.byKey(const Key('maps_recovery_retry_button')), findsOneWidget);
      expect(find.byKey(const Key('maps_recovery_stop_button')), findsOneWidget);
    });

    testWidgets('4 & 5. Stop Navigation initiates cleanup without waiting and invokes onPostStopCompleted in strict order',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final callOrder = <String>[];
      appState.callOrderRecorder = callOrder;
      mockLauncher.onLaunch = (_, _) async => false;

      await tester.pumpWidget(
        buildScreen(onPostStopCompleted: () => callOrder.add('post_stop')),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      await tester.tap(find.text('Continue in Google Maps'));
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.pump(NavigationScreen.externalMapsRetryDelay);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Google Maps Recovery'), findsOneWidget);

      await tester.tap(find.byKey(const Key('maps_recovery_stop_button')));
      await tester.pump();

      expect(appState.stopSessionCalls, equals(1));
      expect(callOrder, equals(['stop_session', 'post_stop']));

      await tester.pump(const Duration(seconds: 5));
      expect(mockLauncher.launchedUrls.length, equals(4));
    });

    testWidgets('6. Dispose cancels pending retry timers with zero leaked timers',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      mockLauncher.onLaunch = (_, _) async => false;

      await tester.pumpWidget(buildScreen());
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      await tester.tap(find.text('Continue in Google Maps'));
      await tester.pump();
      expect(mockLauncher.launchedUrls.length, equals(1));

      // Dispose screen while 1200ms retry timer is active
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Unmounted'))));
      await tester.pumpAndSettle();

      // Advance past retry delay -> no retry executed and no pending timer exception
      await tester.pump(const Duration(seconds: 3));
      expect(mockLauncher.launchedUrls.length, equals(1));
    });

    testWidgets('7. Retry Maps performs an explicit rider-initiated launch from Recovery UI',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(buildScreen());
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      await tester.tap(find.text('Continue in Google Maps'));
      await tester.pumpAndSettle();
      expect(mockLauncher.launchedUrls.length, equals(1));

      simulateLifecycleResume(tester);
      await tester.pumpAndSettle();
      expect(find.text('Google Maps Recovery'), findsOneWidget);

      await tester.tap(find.byKey(const Key('maps_recovery_retry_button')));
      await tester.pumpAndSettle();
      expect(mockLauncher.launchedUrls.length, equals(2));
    });

    testWidgets('8. Existing primary-to-fallback URI fallback behavior remains intact',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      mockLauncher.canLaunchPredicate = (url) => url.startsWith('https://');

      await tester.pumpWidget(buildScreen());
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      await tester.enterText(find.byType(TextField), 'Marina Beach');
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Continue in Google Maps'));
      await tester.pumpAndSettle();

      expect(mockLauncher.launchedUrls.length, equals(1));
      expect(
        mockLauncher.launchedUrls.single,
        startsWith('https://www.google.com/maps/dir/?api=1&destination='),
      );
    });

    testWidgets('9. Stop Navigation while 1200ms retry timer is pending cancels timer and cleans up immediately',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final callOrder = <String>[];
      appState.callOrderRecorder = callOrder;
      mockLauncher.onLaunch = (_, _) async => false;

      await tester.pumpWidget(
        buildScreen(onPostStopCompleted: () => callOrder.add('post_stop')),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      // Make the search-bar close (Stop Navigation) icon available during active session
      await tester.enterText(find.byType(TextField), 'Marina Beach');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.runAsync(() => appState.startNavigationSession('Marina Beach'));
      await tester.pump();

      // Trigger external Maps launch failure -> 1200ms retry timer is now pending
      await tester.tap(find.text('Continue in Google Maps'));
      await tester.pump();
      expect(mockLauncher.launchedUrls.length, equals(1));

      // Mid-countdown (400ms < 1200ms), tap Stop Navigation via search bar close icon
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();

      expect(appState.stopSessionCalls, equals(1));
      expect(callOrder, equals(['stop_session', 'post_stop']));

      // Advance well past 1200ms -> pending retry timer was cancelled, no retry fires
      await tester.pump(const Duration(seconds: 3));
      expect(mockLauncher.launchedUrls.length, equals(1));
    });

    testWidgets('10. Resume while external Maps navigation is active does not show Recovery UI',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(buildScreen());
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      await tester.tap(find.text('Continue in Google Maps'));
      await tester.pumpAndSettle();
      expect(mockLauncher.launchedUrls.length, equals(1));

      fakeNavService.isNavigationActiveOverride = true;
      simulateLifecycleResume(tester);
      await tester.pumpAndSettle();

      expect(find.text('Google Maps Recovery'), findsNothing);
      expect(mockLauncher.launchedUrls.length, equals(1));
    });
  });
}
