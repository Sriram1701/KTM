import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/diagnostics_screen.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget buildTestWidget({
    required Size screenSize,
    double textScale = 1.0,
    AppStateProvider? customState,
  }) {
    final state = customState ?? AppStateProvider();
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: screenSize,
          textScaler: TextScaler.linear(textScale),
        ),
        child: ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: const DiagnosticsScreen(initialTab: 0),
        ),
      ),
    );
  }

  group('Live Diagnostics – Run Complete App UI & Responsive Layout Tests', () {
    testWidgets('1. Small Android screen (320x568): Run Complete App and content below render with NO overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget(screenSize: const Size(320, 568)));
      await tester.pumpAndSettle();

      // Verify "Run Complete App" header text is visible
      expect(find.text('Run Complete App Diagnostics'), findsOneWidget);

      // Verify Run Complete App Diagnostics card is rendered without overflow
      expect(find.text('Run Complete App Diagnostics'), findsOneWidget);

      // Verify "RUN COMPLETE APP HEALTH CHECK" button is visible
      final runButton = find.text('RUN COMPLETE APP HEALTH CHECK');
      expect(runButton, findsOneWidget);

      // Verify "SEND REPORT" button is visible
      final sendButton = find.text('SEND REPORT');
      expect(sendButton, findsOneWidget);

      // Verify filter chips below are visible and free of duplicates
      expect(find.textContaining('All ('), findsOneWidget);
      expect(find.text('Failed'), findsOneWidget);
      expect(find.text('Warnings'), findsOneWidget);
      expect(find.text('Passed'), findsOneWidget);
      expect(find.text('Unsupported'), findsOneWidget);

      // Verify no exceptions or overflow occurred
      expect(tester.takeException(), isNull);
    });

    testWidgets('2. Standard Android screen (390x844): Full layout renders cleanly', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget(screenSize: const Size(390, 844)));
      await tester.pumpAndSettle();

      expect(find.text('Run Complete App Diagnostics'), findsOneWidget);
      expect(find.text('RUN COMPLETE APP HEALTH CHECK'), findsOneWidget);
      expect(find.text('SEND REPORT'), findsOneWidget);
      expect(find.textContaining('App Health'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('3. Large screen / tablet (600x900): Wide layout renders side-by-side without overflow', (tester) async {
      tester.view.physicalSize = const Size(600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget(screenSize: const Size(600, 900)));
      await tester.pumpAndSettle();

      expect(find.text('RUN COMPLETE APP HEALTH CHECK'), findsOneWidget);
      expect(find.text('SEND REPORT'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('4. High font scaling (1.5x) on standard screen: No clipping or overflow', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget(
        screenSize: const Size(390, 844),
        textScale: 1.5,
      ));
      await tester.pumpAndSettle();

      expect(find.text('RUN COMPLETE APP HEALTH CHECK'), findsOneWidget);
      expect(find.text('SEND REPORT'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('5. Tapping SEND REPORT opens bottom sheet dialog', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget(screenSize: const Size(390, 844)));
      await tester.pumpAndSettle();

      final sendButton = find.text('SEND REPORT');
      await tester.tap(sendButton);
      await tester.pumpAndSettle();

      // Modal bottom sheet should appear
      expect(find.textContaining('DIAGNOSTIC REPORT'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
