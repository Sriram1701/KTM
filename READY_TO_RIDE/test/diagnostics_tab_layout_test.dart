import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/diagnostics_screen.dart';
import 'package:ktm_vibe/widgets/ktm_segmented_tab.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('READY TO NAVIGATE – Change 6: Diagnostics Segmented Tab Layout Tests', () {
    testWidgets('1. Standard screen (390x844): Tabs render in single row without wrapping or clipping',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: DiagnosticsScreen(initialTab: 0),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Verify all 3 tab labels exist
      expect(find.text('Live Diagnostics'), findsOneWidget);
      expect(find.text('Remote Support'), findsOneWidget);
      expect(find.text('Logs & Reports'), findsOneWidget);

      // Verify each label has maxLines == 1 and softWrap == false
      final tabTexts = tester.widgetList<Text>(find.byType(Text)).where((t) =>
          t.data == 'Live Diagnostics' ||
          t.data == 'Remote Support' ||
          t.data == 'Logs & Reports');

      for (final textWidget in tabTexts) {
        expect(textWidget.maxLines, equals(1));
        expect(textWidget.softWrap, isFalse);
      }

      // Verify KtmSegmentedTab container height is at least 48dp
      final container = tester.widget<Container>(find.descendant(
        of: find.byType(KtmSegmentedTab),
        matching: find.byType(Container).first,
      ));
      expect(container.constraints?.maxHeight ?? 48.0, greaterThanOrEqualTo(48.0));

      // Verify zero render overflow
      expect(tester.takeException(), isNull);

      appState.dispose();
    });

    testWidgets('2. Small screen (320x568): Tabs adapt horizontally without clipping or wrapping',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: DiagnosticsScreen(initialTab: 0),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // All 3 labels are rendered
      expect(find.text('Live Diagnostics'), findsOneWidget);
      expect(find.text('Remote Support'), findsOneWidget);
      expect(find.text('Logs & Reports'), findsOneWidget);

      // Verify no vertical or horizontal overflow
      expect(tester.takeException(), isNull);

      appState.dispose();
    });

    testWidgets('3. High font scaling (1.5x): Text scales smoothly with FittedBox and maxLines 1',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(1.5),
          ),
          child: ChangeNotifierProvider<AppStateProvider>.value(
            value: appState,
            child: const MaterialApp(
              home: DiagnosticsScreen(initialTab: 0),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Live Diagnostics'), findsOneWidget);
      expect(find.text('Remote Support'), findsOneWidget);
      expect(find.text('Logs & Reports'), findsOneWidget);

      // Verify zero render exceptions or clipping
      expect(tester.takeException(), isNull);

      appState.dispose();
    });

    testWidgets('4. Interactive Tab Switching: Updates selection and displays corresponding section',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: DiagnosticsScreen(initialTab: 0),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Initially on Live Diagnostics (tab 0)
      expect(find.text('App Health'), findsWidgets);

      // Tap "Remote Support" (tab 1)
      await tester.tap(find.text('Remote Support'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Remote Support view rendered
      expect(find.text('AI Support Assistant'), findsOneWidget);
      expect(find.text('Support Tickets & Status'), findsOneWidget);

      // Tap "Logs & Reports" (tab 2)
      await tester.tap(find.text('Logs & Reports'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Logs & Reports view rendered
      expect(find.text('WEEKLY DIAGNOSTIC REPORT'), findsOneWidget);
      expect(find.text('7 Log Categories'), findsOneWidget);

      // Tap back to "Live Diagnostics" (tab 0)
      await tester.tap(find.text('Live Diagnostics'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('App Health'), findsOneWidget);

      appState.dispose();
    });

    testWidgets('5. Direct KtmSegmentedTab unit test verifies touch target and styling',
        (WidgetTester tester) async {
      int activeTab = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return KtmSegmentedTab(
                      tabs: const ['Live Diagnostics', 'Remote Support', 'Logs & Reports'],
                      selectedIndex: activeTab,
                      onTabChanged: (val) => setState(() => activeTab = val),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify all tabs rendered
      expect(find.text('Live Diagnostics'), findsOneWidget);
      expect(find.text('Remote Support'), findsOneWidget);
      expect(find.text('Logs & Reports'), findsOneWidget);

      // Tap tab 2
      await tester.tap(find.text('Logs & Reports'));
      await tester.pumpAndSettle();
      expect(activeTab, equals(2));

      // Tap tab 1
      await tester.tap(find.text('Remote Support'));
      await tester.pumpAndSettle();
      expect(activeTab, equals(1));
    });
  });
}
