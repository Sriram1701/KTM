import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/services/auth_service.dart';

class _FakeUser extends Fake implements User {
  @override
  String get uid => 'test-uid-123';
  @override
  String? get email => 'rider@example.com';
  @override
  String? get displayName => 'Sriram';
  bool throwUserNotFoundOnReload = false;
  String? reloadErrorCode;

  _FakeUser();

  @override
  Future<void> reload() async {
    if (throwUserNotFoundOnReload) {
      throw FirebaseAuthException(code: 'user-not-found');
    }
    if (reloadErrorCode != null) {
      throw FirebaseAuthException(code: reloadErrorCode!);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'ktm_rider_name': 'Sriram',
      'ktm_tft_show_rider_name': false, // device/TFT preference to preserve
    });
    AuthService.instance.resetTestMode();
  });

  tearDown(() {
    AuthService.instance.resetTestMode();
  });

  Widget buildSettingsHarness(AppStateProvider appState) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppStateProvider>.value(value: appState),
        ChangeNotifierProvider<AuthService>.value(value: AuthService.instance),
      ],
      child: const MaterialApp(
        home: SettingsScreen(),
      ),
    );
  }

  testWidgets('1. Cancelled Google re-authentication aborts without deleting data',
      (tester) async {
    final user = _FakeUser();
    AuthService.instance.enableTestMode(initialUser: user);
    var callableInvoked = 0;
    AuthService.instance.setAccountDeletionTestHandlers(
      onReauthenticate: () async => false,
      onDeleteAccountCallable: () async {
        callableInvoked++;
      },
    );

    final appState = AppStateProvider();
    await appState.setRiderName('Sriram');

    await tester.pumpWidget(buildSettingsHarness(appState));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Delete Account'), 200);
    await tester.ensureVisible(find.text('Delete Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    // Subscription notice & confirmation checkbox must be present
    expect(find.textContaining('Google Play subscription'), findsOneWidget);
    final submitFinder = find.byKey(const Key('delete_account_submit_button'));
    expect(tester.widget<ElevatedButton>(submitFinder).onPressed, isNull);

    await tester.tap(find.byKey(const Key('delete_account_confirm_checkbox')));
    await tester.pumpAndSettle();
    expect(tester.widget<ElevatedButton>(submitFinder).onPressed, isNotNull);

    await tester.tap(submitFinder);
    await tester.pumpAndSettle();

    expect(callableInvoked, 0);
    expect(AuthService.instance.isAuthenticated, isTrue);
    expect(appState.riderName, 'Sriram');
    expect(
      find.text('Google verification was cancelled. Your account was not deleted.'),
      findsOneWidget,
    );
  });

  testWidgets('2. Re-authentication failure surfaces retryable error without deleting',
      (tester) async {
    final user = _FakeUser();
    AuthService.instance.enableTestMode(initialUser: user);
    var callableInvoked = 0;
    AuthService.instance.setAccountDeletionTestHandlers(
      onReauthenticate: () async {
        throw FirebaseAuthException(
          code: 'network-request-failed',
          message: 'No internet',
        );
      },
      onDeleteAccountCallable: () async {
        callableInvoked++;
      },
    );

    final appState = AppStateProvider();
    await appState.setRiderName('Sriram');

    await tester.pumpWidget(buildSettingsHarness(appState));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Delete Account'), 200);
    await tester.ensureVisible(find.text('Delete Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('delete_account_confirm_checkbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_account_submit_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 4));

    expect(callableInvoked, 0);
    expect(AuthService.instance.isAuthenticated, isTrue);
    expect(appState.riderName, 'Sriram');
    expect(find.byKey(const Key('delete_account_error_text')), findsOneWidget);
    expect(find.text('RETRY'), findsOneWidget);
  });

  testWidgets('3. Backend callable failure keeps user signed in and preserves local data',
      (tester) async {
    final user = _FakeUser();
    AuthService.instance.enableTestMode(initialUser: user);
    AuthService.instance.setAccountDeletionTestHandlers(
      onReauthenticate: () async => true,
      onDeleteAccountCallable: () async {
        throw FirebaseFunctionsException(
          code: 'unavailable',
          message: 'Service temporarily down',
        );
      },
    );

    final appState = AppStateProvider();
    await appState.setRiderName('Sriram');

    await tester.pumpWidget(buildSettingsHarness(appState));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Delete Account'), 200);
    await tester.ensureVisible(find.text('Delete Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('delete_account_confirm_checkbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_account_submit_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 4));

    expect(AuthService.instance.isAuthenticated, isTrue);
    expect(appState.riderName, 'Sriram');
    expect(find.byKey(const Key('delete_account_error_text')), findsOneWidget);
    expect(find.text('RETRY'), findsOneWidget);
  });

  testWidgets('4. Successful deletion clears user data, preserves TFT pref, and signs out',
      (tester) async {
    final user = _FakeUser();
    AuthService.instance.enableTestMode(initialUser: user);
    var callableInvoked = 0;
    AuthService.instance.setAccountDeletionTestHandlers(
      onReauthenticate: () async => true,
      onDeleteAccountCallable: () async {
        callableInvoked++;
      },
    );

    final appState = AppStateProvider();
    await appState.setRiderName('Sriram');

    await tester.pumpWidget(buildSettingsHarness(appState));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Delete Account'), 200);
    await tester.ensureVisible(find.text('Delete Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('delete_account_confirm_checkbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_account_submit_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 4));

    expect(callableInvoked, 1);
    expect(AuthService.instance.isAuthenticated, isFalse);
    expect(appState.riderName, '');
    expect(appState.bikes, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('ktm_rider_name'), isFalse);
    // Device/TFT preference preserved
    expect(prefs.containsKey('ktm_tft_show_rider_name'), isTrue);
  });

  test('5. Duplicate deleteAccount submissions are ignored while in progress', () async {
    final user = _FakeUser();
    AuthService.instance.enableTestMode(initialUser: user);
    final completer = Completer<void>();
    var callableInvoked = 0;

    AuthService.instance.setAccountDeletionTestHandlers(
      onReauthenticate: () async => true,
      onDeleteAccountCallable: () {
        callableInvoked++;
        return completer.future;
      },
    );

    final firstFuture = AuthService.instance.deleteAccount(
      onLocalCleanup: () async {},
    );
    await Future<void>.delayed(Duration.zero);

    final duplicateResult = await AuthService.instance.deleteAccount(
      onLocalCleanup: () async {},
    );
    expect(duplicateResult.status, AccountDeletionStatus.inProgress);

    completer.complete();
    final firstResult = await firstFuture;
    expect(firstResult.status, AccountDeletionStatus.success);
    expect(callableInvoked, 1);
  });

  test('6. Lost backend response followed by retry completes local cleanup safely',
      () async {
    final user = _FakeUser()..throwUserNotFoundOnReload = true;
    AuthService.instance.enableTestMode(initialUser: user);
    var localCleaned = false;

    AuthService.instance.setAccountDeletionTestHandlers(
      onReauthenticate: () async => true,
      onDeleteAccountCallable: () async {
        throw FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'User deleted on previous lost-response request',
        );
      },
    );

    final res = await AuthService.instance.deleteAccount(
      onLocalCleanup: () async {
        localCleaned = true;
      },
    );

    expect(res.status, AccountDeletionStatus.success);
    expect(localCleaned, isTrue);
    expect(AuthService.instance.isAuthenticated, isFalse);
  });

  test('7. Expired token (user-token-expired) is NOT treated as deleted and preserves local data',
      () async {
    final user = _FakeUser()..reloadErrorCode = 'user-token-expired';
    AuthService.instance.enableTestMode(initialUser: user);
    var localCleaned = false;

    AuthService.instance.setAccountDeletionTestHandlers(
      onReauthenticate: () async {
        throw FirebaseAuthException(code: 'user-token-expired');
      },
      onDeleteAccountCallable: () async {},
    );

    final res = await AuthService.instance.deleteAccount(
      onLocalCleanup: () async {
        localCleaned = true;
      },
    );

    expect(res.status, AccountDeletionStatus.error);
    expect(localCleaned, isFalse);
    expect(AuthService.instance.isAuthenticated, isTrue);
  });

  test('8. Disabled account (user-disabled) is NOT treated as deleted and preserves local data',
      () async {
    final user = _FakeUser()..reloadErrorCode = 'user-disabled';
    AuthService.instance.enableTestMode(initialUser: user);
    var localCleaned = false;

    AuthService.instance.setAccountDeletionTestHandlers(
      onReauthenticate: () async {
        throw FirebaseAuthException(code: 'user-disabled');
      },
      onDeleteAccountCallable: () async {},
    );

    final res = await AuthService.instance.deleteAccount(
      onLocalCleanup: () async {
        localCleaned = true;
      },
    );

    expect(res.status, AccountDeletionStatus.error);
    expect(localCleaned, isFalse);
    expect(AuthService.instance.isAuthenticated, isTrue);
  });

  test('9. Generic unauthenticated callable response without user-not-found preserves local data and allows retry',
      () async {
    final user = _FakeUser(); // reload() succeeds -> user NOT deleted!
    AuthService.instance.enableTestMode(initialUser: user);
    var localCleaned = false;
    var attempt = 0;

    AuthService.instance.setAccountDeletionTestHandlers(
      onReauthenticate: () async => true,
      onDeleteAccountCallable: () async {
        attempt++;
        if (attempt == 1) {
          throw FirebaseFunctionsException(
            code: 'unauthenticated',
            message: 'Stale token',
          );
        }
      },
    );

    final first = await AuthService.instance.deleteAccount(
      onLocalCleanup: () async {
        localCleaned = true;
      },
    );
    expect(first.status, AccountDeletionStatus.error);
    expect(localCleaned, isFalse);
    expect(AuthService.instance.isAuthenticated, isTrue);

    // Retry succeeds cleanly once backend confirms deletion
    final retry = await AuthService.instance.deleteAccount(
      onLocalCleanup: () async {
        localCleaned = true;
      },
    );
    expect(retry.status, AccountDeletionStatus.success);
    expect(localCleaned, isTrue);
    expect(AuthService.instance.isAuthenticated, isFalse);
  });

  test('10. Unauthenticated callable with user-token-expired on reload does NOT treat account as deleted',
      () async {
    final user = _FakeUser()..reloadErrorCode = 'user-token-expired';
    AuthService.instance.enableTestMode(initialUser: user);
    var localCleaned = false;

    AuthService.instance.setAccountDeletionTestHandlers(
      onReauthenticate: () async => true,
      onDeleteAccountCallable: () async {
        throw FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'Expired token',
        );
      },
    );

    final res = await AuthService.instance.deleteAccount(
      onLocalCleanup: () async {
        localCleaned = true;
      },
    );

    expect(res.status, AccountDeletionStatus.error);
    expect(localCleaned, isFalse);
    expect(AuthService.instance.isAuthenticated, isTrue);
  });
}
