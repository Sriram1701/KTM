import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/models/map_place.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/add_fuel_screen.dart';
import 'package:ktm_vibe/screens/costs_screen.dart';
import 'package:ktm_vibe/screens/garage_screen.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/services/ai_riding_companion.dart';
import 'package:ktm_vibe/services/auth_service.dart';
import 'package:ktm_vibe/services/entitlement_service.dart';
import 'package:ktm_vibe/services/places_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthUser extends Fake implements User {
  @override
  final String uid;
  @override
  String? get email => null;
  @override
  String? get displayName => null;

  _FakeAuthUser(this.uid);
}

class _NoopBillingGateway implements BillingClientGateway {
  final _ctrl = StreamController<List<PurchaseDetails>>.broadcast();
  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _ctrl.stream;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(productDetails: const [], notFoundIDs: ids.toList());
  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async => true;
  @override
  Future<void> restorePurchases({String? applicationUserName}) async {}
  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {}
  Future<void> dispose() => _ctrl.close();
  void emit(List<PurchaseDetails> items) => _ctrl.add(items);
}

class _StubBackendGateway implements EntitlementBackendGateway {
  Future<AdFreeEntitlement> Function(String productId, String token)? onVerify;
  @override
  Future<AdFreeEntitlement> verifyPlaySubscription({
    required String productId,
    required String purchaseToken,
  }) =>
      onVerify!(productId, purchaseToken);

  @override
  Future<RestoreEntitlementResult> restoreEntitlement({
    required List<Map<String, String>> purchases,
  }) async =>
      const RestoreEntitlementResult(
        restored: false,
        entitlement: null,
        reason: 'no_active_purchase',
      );

  @override
  Stream<AdFreeEntitlement?> watchUserEntitlement(String uid) =>
      const Stream<AdFreeEntitlement?>.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    AuthService.instance.resetTestMode();
    PlacesService().resetNetworkStateForTesting();
  });

  group('Step 2G – Account Isolation & Backward-Compatible Migration', () {
    test('1. User A local data is isolated from User B on sign-out and account switch, and restores for User A', () async {
      SharedPreferences.setMockInitialValues({});
      AuthService.instance.enableTestMode(
        initialUser: _FakeAuthUser('uid-user-a'),
        isSessionChecked: true,
      );

      final placesService = PlacesService();
      await placesService.loadSavedPlaces();
      final state = AppStateProvider(enableNativeGps: false);
      await state.prefsLoadedForTesting;
      await state.bikesLoadedForTesting;

      await state.setRiderName('Alice Rider');
      await state.setCurrencySymbol('\$');
      state.addBike(
        BikeProfile(
          id: 'bike-alice',
          model: 'KTM 390 Duke',
          year: '2025',
          nickname: 'Alice Duke',
          deviceName: 'KTM_Alice',
          tftVerified: false,
          odometer: 4500,
          fuelLevel: 90,
          batteryVoltage: 12.8,
          tftStatus: 'Disconnected',
        ),
      );
      await state.addFuelEntry(
        quantityLitres: 10,
        totalAmount: 1000,
        odometerKm: 4500,
        isFullTank: true,
        createdAt: DateTime.now(),
      );
      await placesService.savePlace(
        MapPlace(
          id: 'place-alice',
          name: 'Alice Spot',
          address: 'Chennai',
          latitude: 13.08,
          longitude: 80.27,
        ),
      );

      // Sign out -> in-memory user data clears while global prefs stay intact
      AuthService.instance.setMockUser(null);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(state.riderName, isEmpty);
      expect(state.bikes, isEmpty);
      expect(state.fuelEntries, isEmpty);
      expect(placesService.savedPlaces, isEmpty);
      expect(state.currencySymbol, equals('\$'));

      // Sign in as User B -> does NOT see User A's private data
      AuthService.instance.setMockUser(_FakeAuthUser('uid-user-b'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(state.riderName, isEmpty);
      expect(state.bikes, isEmpty);
      expect(state.fuelEntries, isEmpty);
      expect(placesService.savedPlaces, isEmpty);

      // Switch back to User A -> User A's exact data restores
      AuthService.instance.setMockUser(_FakeAuthUser('uid-user-a'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(state.riderName, equals('Alice Rider'));
      expect(state.bikes.any((b) => b.id == 'bike-alice'), isTrue);
      expect(state.fuelEntries.length, equals(1));
      expect(placesService.savedPlaces.any((p) => p.id == 'place-alice'), isTrue);

      state.dispose();
    });

    test('2. Legacy unscoped data migrates safely to first signed-in UID and clears on deletion only for that UID', () async {
      final legacyBike = BikeProfile(
        id: 'legacy-bike-1',
        model: 'KTM Duke 250',
        year: '2025',
        nickname: 'Legacy Beast',
        deviceName: 'KTM_Legacy',
        tftVerified: false,
        odometer: 1200,
        fuelLevel: 80,
        batteryVoltage: 12.7,
        tftStatus: 'Disconnected',
      );
      SharedPreferences.setMockInitialValues({
        'ktm_rider_name': 'Legacy Rider',
        'ktm_garage_bikes_v1': jsonEncode([legacyBike.toJson()]),
        'ktm_active_bike_id_v1': 'legacy-bike-1',
        'ktm_accent_color_hex': '#FF6600',
        'ktm_saved_places_v1': jsonEncode([
          MapPlace(
            id: 'legacy-place',
            name: 'Legacy Hub',
            address: 'Madurai',
            latitude: 9.93,
            longitude: 78.12,
          ).toJson(),
        ]),
        'u_uid-other_ktm_rider_name': 'Other User Intact',
      });

      AuthService.instance.enableTestMode(
        initialUser: _FakeAuthUser('uid-legacy-owner'),
        isSessionChecked: true,
      );

      final placesService = PlacesService();
      await placesService.loadSavedPlaces();
      final state = AppStateProvider(enableNativeGps: false);
      await state.prefsLoadedForTesting;
      await state.bikesLoadedForTesting;

      expect(state.riderName, equals('Legacy Rider'));
      expect(state.activeBike.id, equals('legacy-bike-1'));
      expect(placesService.savedPlaces.any((p) => p.id == 'legacy-place'), isTrue);

      // Account deletion wipes owner's local keys but preserves global accent & other UID keys
      await state.clearDeletedUserLocalData();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('u_uid-legacy-owner_ktm_rider_name'), isNull);
      expect(prefs.getString('u_uid-other_ktm_rider_name'), equals('Other User Intact'));
      expect(prefs.getString('ktm_accent_color_hex'), equals('#FF6600'));

      state.dispose();
    });
  });

  group('Step 2G – Unified Add/Edit Bike Validation & Bike Integrity', () {
    testWidgets('3. AccountSettingsScreen opens unified Add New Bike dialog with Odometer field', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: const MaterialApp(home: AccountSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('ADD MOTORCYCLE'));
      await tester.pumpAndSettle();

      expect(find.text('Add New Bike'), findsOneWidget);
      expect(find.byKey(const Key('add_bike_odometer_field')), findsOneWidget);

      state.dispose();
    });

    testWidgets('4. GarageScreen Edit Motorcycle rejects invalid negative odometer', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: const MaterialApp(home: GarageScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final targetBike = state.bikes.first;
      final originalOdo = targetBike.odometer;
      await tester.tap(find.byKey(Key('edit_bike_${targetBike.id}')));
      await tester.pumpAndSettle();

      expect(find.text('EDIT MOTORCYCLE'), findsOneWidget);
      final odoInput = find.widgetWithText(TextField, originalOdo.toString());
      await tester.enterText(odoInput, '-50');
      await tester.tap(find.text('SAVE CHANGES'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Enter a valid odometer'), findsOneWidget);
      expect(state.bikes.first.odometer, equals(originalOdo));

      state.dispose();
    });

    test('5. deleteBike stops active navigation, syncs new active bike odometer, and preserves history', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);
      await state.bikesLoadedForTesting;

      final bike1 = state.bikes.first;
      await state.addFuelEntry(
        quantityLitres: 5,
        totalAmount: 500,
        odometerKm: bike1.odometer,
        isFullTank: true,
        createdAt: DateTime.now(),
      );
      await state.startNavigationSession('Test Destination');
      expect(state.isNavigationSessionActive, isTrue);

      final deleted = state.deleteBike(bike1.id);
      expect(deleted, isTrue);
      await Future<void>.delayed(Duration.zero);

      expect(state.isNavigationSessionActive, isFalse);
      expect(state.activeBike.id, isNot(equals(bike1.id)));
      expect(state.fuelEntries.length, equals(1)); // historical log preserved

      state.dispose();
    });
  });

  group('Step 2G – Entitlement Edge Cases, AI Query Routing & Currency Propagation', () {
    test('6. TimeoutException holds retry verification and UID switch discards stale error', () async {
      SharedPreferences.setMockInitialValues({});
      final billing = _NoopBillingGateway();
      final backend = _StubBackendGateway();
      AuthService.instance.enableTestMode(
        initialUser: _FakeAuthUser('uid-one'),
        isSessionChecked: true,
      );

      final entitlement = EntitlementService.forTesting(
        billingGateway: billing,
        backendGateway: backend,
        authService: AuthService.instance,
      );
      await entitlement.initialize();

      final timeoutCompleter = Completer<AdFreeEntitlement>();
      backend.onVerify = (productId, token) => timeoutCompleter.future;

      final purchase = PurchaseDetails(
        purchaseID: 'p-timeout',
        productID: EntitlementService.adFreeProductId,
        verificationData: PurchaseVerificationData(
          localVerificationData: 'local',
          serverVerificationData: 'tok-timeout-1234',
          source: 'google_play',
        ),
        transactionDate: '1700000000000',
        status: PurchaseStatus.purchased,
      );

      billing.emit([purchase]);
      await Future<void>.delayed(Duration.zero);
      timeoutCompleter.completeError(TimeoutException('Timed out'));
      await Future<void>.delayed(Duration.zero);

      expect(entitlement.isAdFree, isFalse);
      expect(entitlement.hasPendingVerification, isTrue);

      // Switch user -> old pending verification cannot apply to uid-two
      AuthService.instance.setMockUser(_FakeAuthUser('uid-two'));
      await Future<void>.delayed(Duration.zero);
      expect(entitlement.hasPendingVerification, isFalse);
      expect(entitlement.isAdFree, isFalse);

      entitlement.dispose();
      await billing.dispose();
    });

    test('7. AiRidingCompanionEngine routes general expense queries separately from fuel queries', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);
      final lastMonth = DateTime(DateTime.now().year, DateTime.now().month - 1, 10);

      await state.addFuelEntry(
        quantityLitres: 5,
        totalAmount: 500,
        odometerKm: 1000,
        isFullTank: true,
        createdAt: lastMonth,
      );
      await state.addExpenseEntry(
        category: 'Accessories',
        amount: 2400,
        odometerKm: 1000,
        createdAt: lastMonth,
      );

      final answer = AiRidingCompanionEngine.generateAnswer(
        query: 'How much was my expense last month?',
        lowerQuery: 'how much was my expense last month?',
        language: 'English',
        state: state,
      );

      expect(answer.toLowerCase(), contains('expense'));
      expect(answer, contains('2400'));

      state.dispose();
    });

    testWidgets('8. Currency symbol propagates to AddFuelScreen and CostsScreen', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'ktm_currency_symbol': '\$'});
      final state = AppStateProvider(enableNativeGps: false);
      await state.prefsLoadedForTesting;

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: const MaterialApp(home: AddFuelScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Total Amount (\$) *'), findsOneWidget);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: const MaterialApp(home: CostsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('\$ '), findsWidgets);

      state.dispose();
    });
  });
}
