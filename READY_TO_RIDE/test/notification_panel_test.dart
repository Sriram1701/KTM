import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/widgets/notification_panel.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildTestApp(AppStateProvider state, {Widget? home}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppStateProvider>.value(value: state),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        home: home ??
            Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => NotificationPanel.show(context),
                  child: const Text('Open Notifications'),
                ),
              ),
            ),
      ),
    );
  }

  testWidgets('1. NotificationPanel: Displays clean empty state when no notifications exist', (tester) async {
    final state = AppStateProvider(enableNativeGps: false);
    addTearDown(state.dispose);

    await tester.pumpWidget(buildTestApp(state));
    await tester.pumpAndSettle();

    // Tap to open notification panel
    await tester.tap(find.text('Open Notifications'));
    await tester.pumpAndSettle();

    // Verify header and empty state
    expect(find.text('NOTIFICATIONS'), findsOneWidget);
    expect(find.text('No notifications yet.'), findsOneWidget);
    expect(find.text("You're all caught up. Alerts and reminders will appear here."), findsOneWidget);
    // Clear All button must NOT be present when empty
    expect(find.text('Clear All'), findsNothing);
  });

  testWidgets('2. NotificationPanel: Renders genuine notification with title, message, timestamp and unread badge', (tester) async {
    final state = AppStateProvider(enableNativeGps: false);
    addTearDown(state.dispose);

    // Add a real notification
    await state.addNotification(
      id: 'test-maint-1',
      title: 'Chain Lubrication Due',
      message: 'Chain lubrication required in 50 km.',
      category: NotificationCategory.maintenance,
      timestamp: DateTime.now(),
    );

    expect(state.unreadNotificationCount, 1);
    expect(state.notifications.length, 1);

    await tester.pumpWidget(buildTestApp(state));
    await tester.pumpAndSettle();

    // Open notifications
    await tester.tap(find.text('Open Notifications'));
    await tester.pumpAndSettle();

    // Verify notification content
    expect(find.text('NOTIFICATIONS'), findsOneWidget);
    expect(find.text('1 NEW'), findsOneWidget);
    expect(find.text('Chain Lubrication Due'), findsOneWidget);
    expect(find.text('Chain lubrication required in 50 km.'), findsOneWidget);
    expect(find.text('Clear All'), findsOneWidget);
    expect(find.text('No notifications yet.'), findsNothing);
  });

  testWidgets('3. NotificationPanel: Tapping notification marks it read and closes panel', (tester) async {
    final state = AppStateProvider(enableNativeGps: false);
    addTearDown(state.dispose);

    await state.addNotification(
      id: 'test-ride-1',
      title: 'Ride Completed',
      message: 'Recorded 15.4 km in 22 mins.',
      category: NotificationCategory.ride,
      timestamp: DateTime.now(),
    );

    expect(state.unreadNotificationCount, 1);

    await tester.pumpWidget(buildTestApp(state));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Notifications'));
    await tester.pumpAndSettle();

    // Tap on the notification card
    await tester.tap(find.text('Ride Completed'));
    await tester.pumpAndSettle();

    // Notification panel is dismissed and item marked read
    expect(find.text('NOTIFICATIONS'), findsNothing);
    expect(state.unreadNotificationCount, 0);
    expect(state.notifications.first.isRead, isTrue);
  });

  testWidgets('4. NotificationPanel: Clear All shows confirmation dialog and cancels or clears', (tester) async {
    final state = AppStateProvider(enableNativeGps: false);
    addTearDown(state.dispose);

    await state.addNotification(
      id: 'alert-1',
      title: 'Motorcycle Connected',
      message: 'Connected to KTM Duke 160.',
      category: NotificationCategory.bluetooth,
      timestamp: DateTime.now(),
    );

    await tester.pumpWidget(buildTestApp(state));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Notifications'));
    await tester.pumpAndSettle();

    expect(find.text('Clear All'), findsOneWidget);
    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();

    // Confirmation dialog appears
    expect(find.text('Clear Notifications'), findsOneWidget);
    expect(find.text('Are you sure you want to clear all notifications? This action cannot be undone.'), findsOneWidget);

    // Cancel first
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();

    // Notifications still intact
    expect(state.notifications.length, 1);

    // Tap Clear All again and confirm
    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CLEAR ALL'));
    await tester.pumpAndSettle();

    // Now empty
    expect(state.notifications.isEmpty, isTrue);
    expect(find.text('No notifications yet.'), findsOneWidget);
  });

  testWidgets('5. AppStateProvider: Notification deduplication prevents duplicates by ID and recent time window', (tester) async {
    final state = AppStateProvider(enableNativeGps: false);
    addTearDown(state.dispose);

    // First insertion
    await state.addNotification(
      id: 'dupe-id-1',
      title: 'Low Fuel Warning',
      message: 'Fuel level is below 15%.',
      category: NotificationCategory.system,
      timestamp: DateTime.now(),
    );
    expect(state.notifications.length, 1);

    // Duplicate by exact ID
    await state.addNotification(
      id: 'dupe-id-1',
      title: 'Low Fuel Warning',
      message: 'Fuel level is below 15%.',
      category: NotificationCategory.system,
      timestamp: DateTime.now(),
    );
    expect(state.notifications.length, 1);

    // Duplicate by title + category within 15 minutes with different ID
    await state.addNotification(
      id: 'dupe-id-2',
      title: 'Low Fuel Warning',
      message: 'Fuel level is below 15%.',
      category: NotificationCategory.system,
      timestamp: DateTime.now(),
    );
    expect(state.notifications.length, 1);

    // Different title or category is allowed
    await state.addNotification(
      id: 'different-id',
      title: 'Service Due',
      message: 'First service required.',
      category: NotificationCategory.maintenance,
      timestamp: DateTime.now(),
    );
    expect(state.notifications.length, 2);
  });

  testWidgets('6. DashboardScreen: Tapping notification icon opens panel without changing Home tab or resizing layout', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final state = AppStateProvider(enableNativeGps: false);
    addTearDown(state.dispose);

    int currentTab = 0;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppStateProvider>.value(value: state),
        ],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: DashboardScreen(
              onNavigateToTab: (index) {
                currentTab = index;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Find the notifications icon button in AppBar
    final notifBtn = find.byTooltip('Notifications');
    expect(notifBtn, findsOneWidget);

    // Tap notification button
    await tester.tap(notifBtn);
    await tester.pump(const Duration(milliseconds: 300));

    // Verify Notification panel modal sheet is open
    expect(find.text('NOTIFICATIONS'), findsOneWidget);
    expect(find.text('No notifications yet.'), findsOneWidget);

    // Crucial check: currentTab did NOT change to 3 (or any other tab)!
    expect(currentTab, 0);

    // Close panel by popping modal bottom sheet
    Navigator.of(tester.element(find.text('NOTIFICATIONS'))).pop();
    await tester.pump(const Duration(milliseconds: 300));

    // Panel is closed and Dashboard remains intact
    expect(find.text('NOTIFICATIONS'), findsNothing);
    expect(find.text('WELCOME, RIDER'), findsOneWidget);
    expect(currentTab, 0);
  });
}

