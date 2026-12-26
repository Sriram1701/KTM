import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:ktm_vibe/screens/subscription_screen.dart';
import 'package:ktm_vibe/services/app_check_service.dart';
import 'package:ktm_vibe/services/auth_service.dart';
import 'package:ktm_vibe/services/entitlement_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBillingUser extends Fake implements User {
  @override
  final String uid;

  _FakeBillingUser({required this.uid});

  @override
  String? get email => 'rider@example.com';

  @override
  String? get displayName => 'Rider One';
}

class _FakeBillingGateway implements BillingClientGateway {
  final StreamController<List<PurchaseDetails>> _purchaseController =
      StreamController<List<PurchaseDetails>>.broadcast();
  final StreamController<PurchaseDetails> completeCalls =
      StreamController<PurchaseDetails>.broadcast();

  bool available = true;
  bool launchResult = true;
  List<ProductDetails> products = [];
  List<String> notFoundIds = [];
  List<PurchaseDetails> restoreEmitPurchases = [];
  List<PurchaseDetails> completedPurchases = [];
  int restoreCallCount = 0;
  int buyCallCount = 0;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _purchaseController.stream;

  void emitPurchases(List<PurchaseDetails> updates) {
    _purchaseController.add(updates);
  }

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<ProductDetailsResponse> queryProductDetails(
    Set<String> identifiers,
  ) async {
    return ProductDetailsResponse(
      productDetails: products,
      notFoundIDs: notFoundIds,
    );
  }

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    buyCallCount++;
    return launchResult;
  }

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    restoreCallCount++;
    if (restoreEmitPurchases.isNotEmpty) {
      _purchaseController.add(restoreEmitPurchases);
    }
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completedPurchases.add(purchase);
  }

  Future<void> dispose() async {
    await _purchaseController.close();
    await completeCalls.close();
  }
}

class _FakeBackendGateway implements EntitlementBackendGateway {
  final Map<String, StreamController<AdFreeEntitlement?>> _streams = {};
  int verifyCallCount = 0;
  int restoreCallCount = 0;
  List<Map<String, String>> lastRestorePurchases = const [];
  Future<AdFreeEntitlement> Function(String productId, String purchaseToken)?
      onVerify;
  Future<RestoreEntitlementResult> Function(
    List<Map<String, String>> purchases,
  )? onRestore;

  @override
  Future<AdFreeEntitlement> verifyPlaySubscription({
    required String productId,
    required String purchaseToken,
  }) async {
    verifyCallCount++;
    if (onVerify != null) {
      return onVerify!(productId, purchaseToken);
    }
    return AdFreeEntitlement(
      active: true,
      productId: productId,
      status: AdFreeStatus.active,
      expiresAtMs: DateTime.now()
          .add(const Duration(days: 30))
          .millisecondsSinceEpoch,
      autoRenewing: true,
      purchaseTokenHash: 'hash-$purchaseToken',
      lastVerifiedAtMs: DateTime.now().millisecondsSinceEpoch,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  Future<RestoreEntitlementResult> restoreEntitlement({
    required List<Map<String, String>> purchases,
  }) async {
    restoreCallCount++;
    lastRestorePurchases = purchases;
    if (onRestore != null) {
      return onRestore!(purchases);
    }
    return const RestoreEntitlementResult(
      restored: false,
      entitlement: null,
      reason: 'no_active_purchase',
    );
  }

  @override
  Stream<AdFreeEntitlement?> watchUserEntitlement(String uid) {
    return _streams
        .putIfAbsent(uid, () => StreamController<AdFreeEntitlement?>.broadcast())
        .stream;
  }

  void pushFirestoreEntitlement(String uid, AdFreeEntitlement ent) {
    _streams
        .putIfAbsent(uid, () => StreamController<AdFreeEntitlement?>.broadcast())
        .add(ent);
  }

  Future<void> dispose() async {
    for (final c in _streams.values) {
      await c.close();
    }
  }
}

PurchaseDetails _buildPurchase({
  required String token,
  required PurchaseStatus status,
  String productId = EntitlementService.adFreeProductId,
  bool pendingComplete = true,
  IAPError? error,
}) {
  final p = PurchaseDetails(
    purchaseID: 'order-$token',
    productID: productId,
    verificationData: PurchaseVerificationData(
      localVerificationData: 'local-$token',
      serverVerificationData: token,
      source: 'google_play',
    ),
    transactionDate: DateTime.now().millisecondsSinceEpoch.toString(),
    status: status,
  );
  p.pendingCompletePurchase = pendingComplete;
  p.error = error;
  return p;
}

ProductDetails _buildProduct({String price = '₹29.00'}) {
  return ProductDetails(
    id: EntitlementService.adFreeProductId,
    title: 'Ad-Free Monthly',
    description: 'Ad-free riding experience',
    price: price,
    rawPrice: 29.0,
    currencyCode: 'INR',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 3 – Firebase App Check Service Tests', () {
    tearDown(() {
      AppCheckService.instance.resetForTesting();
    });

    test('1. Selects Play Integrity in release/profile and Debug in debug mode', () {
      expect(
        AppCheckService.shouldUsePlayIntegrityForMode(
          isRelease: true,
          isProfile: false,
        ),
        isTrue,
      );
      expect(
        AppCheckService.shouldUsePlayIntegrityForMode(
          isRelease: false,
          isProfile: true,
        ),
        isTrue,
      );
      expect(
        AppCheckService.shouldUsePlayIntegrityForMode(
          isRelease: false,
          isProfile: false,
        ),
        isFalse,
      );
    });

    test('2. Initialize runs idempotently and handles activation failures safely', () async {
      var calls = 0;
      bool? capturedPlayIntegrity;
      AppCheckService.instance.configureForTesting(
        activateOverride: ({required bool usePlayIntegrity}) async {
          calls++;
          capturedPlayIntegrity = usePlayIntegrity;
        },
      );

      final first = await AppCheckService.instance.initialize(forcePlayIntegrity: true);
      final second = await AppCheckService.instance.initialize(forcePlayIntegrity: true);
      expect(first, isTrue);
      expect(second, isTrue);
      expect(calls, equals(1));
      expect(capturedPlayIntegrity, isTrue);
      expect(AppCheckService.instance.isInitialized, isTrue);

      AppCheckService.instance.configureForTesting(
        activateOverride: ({required bool usePlayIntegrity}) async {
          throw StateError('Play Integrity unavailable');
        },
      );
      final failed = await AppCheckService.instance.initialize(forcePlayIntegrity: true);
      expect(failed, isFalse);
      expect(AppCheckService.instance.isInitialized, isFalse);
      expect(AppCheckService.instance.lastError, equals('StateError'));
    });

    test('3. Handles debug provider path, empty Firebase apps, and recovery after failure', () async {
      // Empty Firebase.apps without override returns false safely
      AppCheckService.instance.resetForTesting();
      final noFirebase = await AppCheckService.instance.initialize(forcePlayIntegrity: false);
      expect(noFirebase, isFalse);
      expect(AppCheckService.instance.isInitialized, isFalse);

      // Debug provider path passes usePlayIntegrity=false
      bool? capturedDebugFlag;
      AppCheckService.instance.configureForTesting(
        activateOverride: ({required bool usePlayIntegrity}) async {
          capturedDebugFlag = usePlayIntegrity;
        },
      );
      final debugInit = await AppCheckService.instance.initialize(forcePlayIntegrity: false);
      expect(debugInit, isTrue);
      expect(capturedDebugFlag, isFalse);
      expect(AppCheckService.instance.usedPlayIntegrity, isFalse);

      // Recovery after failure clears lastError
      AppCheckService.instance.configureForTesting(
        activateOverride: ({required bool usePlayIntegrity}) async {
          throw StateError('Temporary failure');
        },
      );
      expect(await AppCheckService.instance.initialize(forcePlayIntegrity: true), isFalse);
      expect(AppCheckService.instance.lastError, equals('StateError'));

      AppCheckService.instance.configureForTesting(
        activateOverride: ({required bool usePlayIntegrity}) async {},
      );
      expect(await AppCheckService.instance.initialize(forcePlayIntegrity: true), isTrue);
      expect(AppCheckService.instance.isInitialized, isTrue);
      expect(AppCheckService.instance.lastError, isNull);
    });
  });

  group('Phase 2 – Google Play Billing & EntitlementService Tests', () {
    late _FakeBillingGateway billing;
    late _FakeBackendGateway backend;
    late int fakeNowMs;
    late EntitlementService service;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      fakeNowMs = 1700000000000;
      billing = _FakeBillingGateway();
      backend = _FakeBackendGateway();
      AuthService.instance.enableTestMode(
        initialUser: _FakeBillingUser(uid: 'uid-alice'),
        isSessionChecked: true,
      );
      service = EntitlementService.forTesting(
        billingGateway: billing,
        backendGateway: backend,
        authService: AuthService.instance,
        nowMsProvider: () => fakeNowMs,
      );
    });

    tearDown(() async {
      service.dispose();
      await billing.dispose();
      await backend.dispose();
      AuthService.instance.resetTestMode();
    });

    test('1. Store unavailability prevents purchase and never grants Ad-Free', () async {
      billing.available = false;
      await service.initialize();
      await service.refreshStoreProducts();

      expect(service.isStoreAvailable, isFalse);
      expect(service.isProductAvailable, isFalse);
      expect(service.formattedPrice, isNull);

      final started = await service.startSubscriptionPurchase();
      expect(started, isFalse);
      expect(billing.buyCallCount, equals(0));
      expect(service.isAdFree, isFalse);
      expect(service.shouldShowAds, isTrue);
    });

    test('2. Pending, canceled, and error purchase states do NOT grant Ad-Free', () async {
      billing.products = [_buildProduct(price: '₹29.00')];
      await service.initialize();
      await service.refreshStoreProducts();

      expect(service.formattedPrice, equals('₹29.00'));
      expect(await service.startSubscriptionPurchase(), isTrue);
      expect(billing.buyCallCount, equals(1));

      billing.emitPurchases([
        _buildPurchase(token: 'tok-pend', status: PurchaseStatus.pending),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(service.isPendingPurchase, isTrue);
      expect(service.isAdFree, isFalse);

      billing.emitPurchases([
        _buildPurchase(token: 'tok-pend', status: PurchaseStatus.canceled),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(service.isPurchasing, isFalse);
      expect(service.isAdFree, isFalse);

      billing.emitPurchases([
        _buildPurchase(
          token: 'tok-err',
          status: PurchaseStatus.error,
          error: IAPError(source: 'google_play', code: 'itemUnavailable', message: 'Billing failed'),
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(service.errorMessage, equals('Billing failed'));
      expect(service.isAdFree, isFalse);
      expect(backend.verifyCallCount, equals(0));
    });

    test('3. Purchased token unlocks Ad-Free ONLY after backend verification and completes purchase', () async {
      await service.initialize();
      backend.onVerify = (productId, token) async => AdFreeEntitlement(
            active: true,
            productId: productId,
            status: AdFreeStatus.active,
            expiresAtMs: fakeNowMs + 86400000,
            autoRenewing: true,
            purchaseTokenHash: 'hash-$token',
            lastVerifiedAtMs: fakeNowMs,
            updatedAt: fakeNowMs,
          );

      billing.emitPurchases([
        _buildPurchase(
          token: 'valid-token-1234',
          status: PurchaseStatus.purchased,
          pendingComplete: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(backend.verifyCallCount, equals(1));
      expect(service.isAdFree, isTrue);
      expect(service.shouldShowAds, isFalse);
      expect(billing.completedPurchases.length, equals(1));

      // Duplicate emission of already-verified token skips redundant backend call
      billing.emitPurchases([
        _buildPurchase(
          token: 'valid-token-1234',
          status: PurchaseStatus.purchased,
          pendingComplete: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(backend.verifyCallCount, equals(1));
    });

    test('4. Transient network error holds pending retry without granting access and retries safely', () async {
      await service.initialize();
      var failFirst = true;
      backend.onVerify = (productId, token) async {
        if (failFirst) {
          failFirst = false;
          throw const TransientVerificationException('Offline');
        }
        return AdFreeEntitlement(
          active: true,
          productId: productId,
          status: AdFreeStatus.active,
          expiresAtMs: fakeNowMs + 86400000,
          autoRenewing: true,
          purchaseTokenHash: 'hash-$token',
          lastVerifiedAtMs: fakeNowMs,
          updatedAt: fakeNowMs,
        );
      };

      billing.emitPurchases([
        _buildPurchase(token: 'retry-token-9999', status: PurchaseStatus.purchased),
      ]);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(service.isAdFree, isFalse);
      expect(service.hasPendingVerification, isTrue);

      await service.retryPendingVerification();
      expect(service.isAdFree, isTrue);
      expect(service.hasPendingVerification, isFalse);
      expect(backend.verifyCallCount, equals(2));
    });

    test('5. Restore purchases sends store candidates to backend and restores entitlement', () async {
      await service.initialize();
      billing.restoreEmitPurchases = [
        _buildPurchase(token: 'restored-tok-5678', status: PurchaseStatus.restored),
      ];
      backend.onRestore = (purchases) async {
        return RestoreEntitlementResult(
          restored: true,
          reason: 'verified_from_play',
          entitlement: AdFreeEntitlement(
            active: true,
            productId: EntitlementService.adFreeProductId,
            status: AdFreeStatus.active,
            expiresAtMs: fakeNowMs + 86400000,
            autoRenewing: true,
            purchaseTokenHash: 'hash-restored',
            lastVerifiedAtMs: fakeNowMs,
            updatedAt: fakeNowMs,
          ),
        );
      };

      final restored = await service.restorePurchases(
        collectionWindow: const Duration(milliseconds: 20),
      );
      expect(restored, isTrue);
      expect(billing.restoreCallCount, equals(1));
      expect(backend.restoreCallCount, equals(1));
      expect(backend.lastRestorePurchases.first['purchaseToken'], equals('restored-tok-5678'));
      expect(service.isAdFree, isTrue);
    });

    test('6. Handles canceled, expired, revoked states and UID isolation across sign-out / account switch / restart', () async {
      await service.initialize();

      // Canceled before expiry -> active
      backend.pushFirestoreEntitlement(
        'uid-alice',
        AdFreeEntitlement(
          active: true,
          productId: EntitlementService.adFreeProductId,
          status: AdFreeStatus.canceled,
          expiresAtMs: fakeNowMs + 5000,
          autoRenewing: false,
          purchaseTokenHash: 'hash-a',
          lastVerifiedAtMs: fakeNowMs,
          updatedAt: fakeNowMs,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(service.isAdFree, isTrue);

      // Advance time past expiry -> automatically drops Ad-Free
      fakeNowMs += 10000;
      expect(service.isAdFree, isFalse);
      fakeNowMs -= 10000; // reset before expiry

      // Revoked -> immediately inactive
      backend.pushFirestoreEntitlement(
        'uid-alice',
        AdFreeEntitlement(
          active: false,
          productId: EntitlementService.adFreeProductId,
          status: AdFreeStatus.revoked,
          expiresAtMs: fakeNowMs + 5000,
          autoRenewing: false,
          purchaseTokenHash: 'hash-a',
          lastVerifiedAtMs: fakeNowMs,
          updatedAt: fakeNowMs,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(service.isAdFree, isFalse);

      // Re-activate for Alice, verify persistence across restart & isolation on switch
      backend.pushFirestoreEntitlement(
        'uid-alice',
        AdFreeEntitlement(
          active: true,
          productId: EntitlementService.adFreeProductId,
          status: AdFreeStatus.active,
          expiresAtMs: fakeNowMs + 60000,
          autoRenewing: true,
          purchaseTokenHash: 'hash-a',
          lastVerifiedAtMs: fakeNowMs,
          updatedAt: fakeNowMs,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(service.isAdFree, isTrue);

      // Sign out -> Alice's entitlement no longer accessible
      AuthService.instance.setMockUser(null);
      await Future<void>.delayed(Duration.zero);
      expect(service.isAdFree, isFalse);

      // Switch to Bob -> Bob does NOT get Alice's entitlement
      AuthService.instance.setMockUser(_FakeBillingUser(uid: 'uid-bob'));
      await Future<void>.delayed(Duration.zero);
      expect(service.isAdFree, isFalse);

      // Restart with Alice -> Alice's cached verified entitlement restores cleanly
      AuthService.instance.setMockUser(_FakeBillingUser(uid: 'uid-alice'));
      final restartedService = EntitlementService.forTesting(
        billingGateway: billing,
        backendGateway: backend,
        authService: AuthService.instance,
        nowMsProvider: () => fakeNowMs,
      );
      await restartedService.initialize();
      expect(restartedService.isAdFree, isTrue);

      // Account deletion cache wipe clears Alice's cached entitlement
      await restartedService.clearDeletedUserEntitlementCache('uid-alice');
      expect(restartedService.isAdFree, isFalse);
      restartedService.dispose();
    });

    testWidgets('7. SubscriptionScreen renders actual Play price, disables unavailable subscribe, and updates when active', (WidgetTester tester) async {
      billing.products = [_buildProduct(price: '₹29.00')];

      await tester.pumpWidget(
        MaterialApp(
          home: SubscriptionScreen(entitlementService: service),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('₹29.00 / month'), findsOneWidget);
      expect(find.text('SUBSCRIBE (₹29.00 / MO)'), findsOneWidget);
      expect(find.text('Free Plan'), findsOneWidget);

      backend.pushFirestoreEntitlement(
        'uid-alice',
        AdFreeEntitlement(
          active: true,
          productId: EntitlementService.adFreeProductId,
          status: AdFreeStatus.active,
          expiresAtMs: fakeNowMs + 86400000,
          autoRenewing: true,
          purchaseTokenHash: 'hash-ui',
          lastVerifiedAtMs: fakeNowMs,
          updatedAt: fakeNowMs,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ad-Free Active'), findsOneWidget);
      expect(find.text('SUBSCRIPTION ACTIVE'), findsOneWidget);
    });
  });
}
