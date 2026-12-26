import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';

enum AdFreeStatus {
  none,
  active,
  grace,
  canceled,
  expired,
  revoked,
}

/// Verified server-side entitlement model for `users/{uid}/entitlements/ad_free`.
class AdFreeEntitlement {
  final bool active;
  final String productId;
  final AdFreeStatus status;
  final String store;
  final int expiresAtMs;
  final bool autoRenewing;
  final String purchaseTokenHash;
  final int lastVerifiedAtMs;
  final int updatedAt;

  const AdFreeEntitlement({
    required this.active,
    required this.productId,
    required this.status,
    this.store = 'google_play',
    required this.expiresAtMs,
    required this.autoRenewing,
    required this.purchaseTokenHash,
    required this.lastVerifiedAtMs,
    required this.updatedAt,
  });

  static const AdFreeEntitlement none = AdFreeEntitlement(
    active: false,
    productId: EntitlementService.adFreeProductId,
    status: AdFreeStatus.none,
    store: 'google_play',
    expiresAtMs: 0,
    autoRenewing: false,
    purchaseTokenHash: '',
    lastVerifiedAtMs: 0,
    updatedAt: 0,
  );

  bool isCurrentlyActive({int? nowMs}) {
    if (!active) return false;
    if (productId != EntitlementService.adFreeProductId) return false;
    if (status != AdFreeStatus.active &&
        status != AdFreeStatus.grace &&
        status != AdFreeStatus.canceled) {
      return false;
    }
    final checkNow = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    if (expiresAtMs > 0 && expiresAtMs <= checkNow) {
      return false;
    }
    return true;
  }

  AdFreeStatus effectiveStatus({int? nowMs}) {
    final checkNow = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    if ((status == AdFreeStatus.active ||
            status == AdFreeStatus.grace ||
            status == AdFreeStatus.canceled) &&
        expiresAtMs > 0 &&
        expiresAtMs <= checkNow) {
      return AdFreeStatus.expired;
    }
    return status;
  }

  factory AdFreeEntitlement.fromMap(Map<String, dynamic> map) {
    final rawStatus = (map['status'] ?? '').toString().trim().toLowerCase();
    final AdFreeStatus status;
    switch (rawStatus) {
      case 'active':
        status = AdFreeStatus.active;
        break;
      case 'grace':
        status = AdFreeStatus.grace;
        break;
      case 'canceled':
      case 'cancelled':
        status = AdFreeStatus.canceled;
        break;
      case 'expired':
        status = AdFreeStatus.expired;
        break;
      case 'revoked':
        status = AdFreeStatus.revoked;
        break;
      default:
        status = AdFreeStatus.none;
    }

    int parseInt(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v?.toString() ?? '') ?? 0;
    }

    return AdFreeEntitlement(
      active: map['active'] == true,
      productId: (map['productId'] ?? EntitlementService.adFreeProductId).toString(),
      status: status,
      store: (map['store'] ?? 'google_play').toString(),
      expiresAtMs: parseInt(map['expiresAtMs']),
      autoRenewing: map['autoRenewing'] == true,
      purchaseTokenHash: (map['purchaseTokenHash'] ?? '').toString(),
      lastVerifiedAtMs: parseInt(map['lastVerifiedAtMs']),
      updatedAt: parseInt(map['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'active': active,
      'productId': productId,
      'status': status.name,
      'store': store,
      'expiresAtMs': expiresAtMs,
      'autoRenewing': autoRenewing,
      'purchaseTokenHash': purchaseTokenHash,
      'lastVerifiedAtMs': lastVerifiedAtMs,
      'updatedAt': updatedAt,
    };
  }
}

class RestoreEntitlementResult {
  final bool restored;
  final AdFreeEntitlement? entitlement;
  final String reason;

  const RestoreEntitlementResult({
    required this.restored,
    required this.entitlement,
    required this.reason,
  });
}

/// Abstract gateway for Google Play Billing client operations so tests can mock
/// `in_app_purchase` without touching Google Play Store services.
abstract class BillingClientGateway {
  Stream<List<PurchaseDetails>> get purchaseStream;
  Future<bool> isAvailable();
  Future<ProductDetailsResponse> queryProductDetails(Set<String> identifiers);
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam});
  Future<void> restorePurchases({String? applicationUserName});
  Future<void> completePurchase(PurchaseDetails purchase);
}

class DefaultBillingClientGateway implements BillingClientGateway {
  DefaultBillingClientGateway();

  @override
  Stream<List<PurchaseDetails>> get purchaseStream =>
      InAppPurchase.instance.purchaseStream;

  @override
  Future<bool> isAvailable() => InAppPurchase.instance.isAvailable();

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> identifiers) =>
      InAppPurchase.instance.queryProductDetails(identifiers);

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) =>
      InAppPurchase.instance.buyNonConsumable(purchaseParam: purchaseParam);

  @override
  Future<void> restorePurchases({String? applicationUserName}) =>
      InAppPurchase.instance.restorePurchases(
        applicationUserName: applicationUserName,
      );

  @override
  Future<void> completePurchase(PurchaseDetails purchase) =>
      InAppPurchase.instance.completePurchase(purchase);
}

/// Abstract gateway for Firebase Cloud Functions and Firestore entitlement reads.
abstract class EntitlementBackendGateway {
  Future<AdFreeEntitlement> verifyPlaySubscription({
    required String productId,
    required String purchaseToken,
  });

  Future<RestoreEntitlementResult> restoreEntitlement({
    required List<Map<String, String>> purchases,
  });

  Stream<AdFreeEntitlement?> watchUserEntitlement(String uid);
}

class FirebaseEntitlementBackendGateway implements EntitlementBackendGateway {
  static const String functionsRegion = 'asia-south1';

  @override
  Future<AdFreeEntitlement> verifyPlaySubscription({
    required String productId,
    required String purchaseToken,
  }) async {
    final callable = FirebaseFunctions.instanceFor(region: functionsRegion)
        .httpsCallable('verifyPlaySubscription');
    final result = await callable.call<dynamic>({
      'productId': productId,
      'purchaseToken': purchaseToken,
    });
    final data = _coerceStringDynamicMap(result.data);
    final rawEntitlement = _coerceStringDynamicMap(data['entitlement']);
    return AdFreeEntitlement.fromMap(rawEntitlement);
  }

  @override
  Future<RestoreEntitlementResult> restoreEntitlement({
    required List<Map<String, String>> purchases,
  }) async {
    final callable = FirebaseFunctions.instanceFor(region: functionsRegion)
        .httpsCallable('restoreEntitlement');
    final result = await callable.call<dynamic>({
      'purchases': purchases,
    });
    final data = _coerceStringDynamicMap(result.data);
    final rawEnt = data['entitlement'];
    final entitlement = rawEnt is Map
        ? AdFreeEntitlement.fromMap(_coerceStringDynamicMap(rawEnt))
        : null;
    return RestoreEntitlementResult(
      restored: data['restored'] == true,
      entitlement: entitlement,
      reason: (data['reason'] ?? '').toString(),
    );
  }

  @override
  Stream<AdFreeEntitlement?> watchUserEntitlement(String uid) {
    if (Firebase.apps.isEmpty || uid.trim().isEmpty) {
      return const Stream<AdFreeEntitlement?>.empty();
    }
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('entitlements')
        .doc('ad_free')
        .snapshots()
        .map((snap) {
      if (!snap.exists) return AdFreeEntitlement.none;
      final data = snap.data();
      if (data == null) return AdFreeEntitlement.none;
      return AdFreeEntitlement.fromMap(data);
    });
  }

  static Map<String, dynamic> _coerceStringDynamicMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((key, value) => MapEntry(key.toString(), value));
    }
    return <String, dynamic>{};
  }
}

/// Exception thrown when a transient backend/network failure happens so the
/// client preserves the unverified purchase for safe retry without granting access.
class TransientVerificationException implements Exception {
  final String message;
  const TransientVerificationException(this.message);
}

class PermanentVerificationException implements Exception {
  final String code;
  final String message;
  const PermanentVerificationException(this.code, this.message);
}

/// Manages Google Play subscription lifecycle (`ad_free_monthly`) and
/// server-verified Ad-Free entitlement scoped to the authenticated Firebase UID.
class EntitlementService extends ChangeNotifier {
  EntitlementService._internal({
    BillingClientGateway? billingGateway,
    EntitlementBackendGateway? backendGateway,
    AuthService? authService,
    int Function()? nowMsProvider,
  })  : _billing = billingGateway ?? DefaultBillingClientGateway(),
        _backend = backendGateway ?? FirebaseEntitlementBackendGateway(),
        _auth = authService ?? AuthService.instance,
        _nowMs = nowMsProvider ?? (() => DateTime.now().millisecondsSinceEpoch);

  @visibleForTesting
  factory EntitlementService.forTesting({
    required BillingClientGateway billingGateway,
    required EntitlementBackendGateway backendGateway,
    required AuthService authService,
    int Function()? nowMsProvider,
  }) {
    return EntitlementService._internal(
      billingGateway: billingGateway,
      backendGateway: backendGateway,
      authService: authService,
      nowMsProvider: nowMsProvider,
    );
  }

  static final EntitlementService instance = EntitlementService._internal();

  static const String adFreeProductId = 'ad_free_monthly';
  static const String _cacheKeyPrefix = 'ktm_entitlement_v1_';

  final BillingClientGateway _billing;
  final EntitlementBackendGateway _backend;
  final AuthService _auth;
  final int Function() _nowMs;

  StreamSubscription<List<PurchaseDetails>>? _purchaseSubscription;
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<AdFreeEntitlement?>? _firestoreSubscription;

  bool _initialized = false;
  String? _activeUid;

  bool _isStoreAvailable = false;
  bool _isLoadingProduct = false;
  ProductDetails? _productDetails;

  bool _isPurchasing = false;
  bool _isVerifying = false;
  bool _isRestoring = false;
  bool _isPendingPurchase = false;

  String? _statusMessage;
  String? _errorMessage;

  AdFreeEntitlement _entitlement = AdFreeEntitlement.none;

  final Set<String> _inFlightTokenKeys = <String>{};
  final Set<String> _verifiedTokenKeys = <String>{};
  PurchaseDetails? _pendingRetryPurchase;
  String? _pendingRetryUid;

  Completer<void>? _restoreCollectorCompleter;
  final List<PurchaseDetails> _restoredCandidates = <PurchaseDetails>[];

  bool get isInitialized => _initialized;
  bool get isStoreAvailable => _isStoreAvailable;
  bool get isLoadingProduct => _isLoadingProduct;
  ProductDetails? get productDetails => _productDetails;
  bool get isProductAvailable => _isStoreAvailable && _productDetails != null;

  /// Actual store price from Google Play; null if product has not been loaded.
  /// Never hardcodes a fallback price.
  String? get formattedPrice => _productDetails?.price;

  bool get isPurchasing => _isPurchasing;
  bool get isVerifying => _isVerifying;
  bool get isRestoring => _isRestoring;
  bool get isPendingPurchase => _isPendingPurchase;
  bool get isBusy => _isPurchasing || _isVerifying || _isRestoring;

  bool get hasPendingVerification =>
      _pendingRetryPurchase != null &&
      _activeUid != null &&
      _pendingRetryUid == _activeUid;

  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  String? get activeUid => _activeUid;

  AdFreeEntitlement get entitlement => _entitlement;

  /// True ONLY when an authenticated user holds a backend-verified, unexpired
  /// entitlement (`active`, `grace`, or `canceled` before `expiresAtMs`).
  bool get isAdFree {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.trim().isEmpty || uid != _activeUid) {
      return false;
    }
    return _entitlement.isCurrentlyActive(nowMs: _nowMs());
  }

  /// Centralized ad gating flag: future/permitted ad widgets must check
  /// `!entitlementService.isAdFree` (i.e. `shouldShowAds`).
  bool get shouldShowAds => !isAdFree;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      _purchaseSubscription = _billing.purchaseStream.listen(
        _onPurchaseUpdates,
        onError: (Object err) {
          _isPurchasing = false;
          _errorMessage = 'Billing stream error. Please try again.';
          notifyListeners();
        },
      );
    } catch (e) {
      debugPrint('[EntitlementService] Purchase stream init notice: ${e.runtimeType}');
    }

    _authSubscription = _auth.authStateChanges.listen(_handleAuthChanged);
    await _handleAuthChanged(_auth.currentUser);
  }

  Future<void> _handleAuthChanged(User? user) async {
    final nextUid = user?.uid.trim();
    if (nextUid == null || nextUid.isEmpty) {
      await _firestoreSubscription?.cancel();
      _firestoreSubscription = null;
      _activeUid = null;
      _entitlement = AdFreeEntitlement.none;
      _isPurchasing = false;
      _isVerifying = false;
      _isRestoring = false;
      _isPendingPurchase = false;
      _pendingRetryPurchase = null;
      _pendingRetryUid = null;
      _inFlightTokenKeys.clear();
      _verifiedTokenKeys.clear();
      _errorMessage = null;
      _statusMessage = null;
      notifyListeners();
      return;
    }

    if (_activeUid == nextUid) {
      return;
    }

    await _firestoreSubscription?.cancel();
    _firestoreSubscription = null;
    _activeUid = nextUid;
    _entitlement = AdFreeEntitlement.none;
    _pendingRetryPurchase = null;
    _pendingRetryUid = null;
    _inFlightTokenKeys.clear();
    _verifiedTokenKeys.clear();
    _errorMessage = null;
    _statusMessage = null;

    await _loadCachedEntitlementForUid(nextUid);
    _subscribeFirestoreEntitlement(nextUid);
    notifyListeners();
  }

  Future<void> _loadCachedEntitlementForUid(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_cacheKeyPrefix$uid');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final loaded = AdFreeEntitlement.fromMap(decoded);
        if (_activeUid == uid) {
          _entitlement = loaded;
        }
      }
    } catch (e) {
      debugPrint('[EntitlementService] Cache load notice: ${e.runtimeType}');
    }
  }

  Future<void> _persistEntitlementForUid(
    String uid,
    AdFreeEntitlement entitlement,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_cacheKeyPrefix$uid',
        jsonEncode(entitlement.toJson()),
      );
    } catch (e) {
      debugPrint('[EntitlementService] Cache write notice: ${e.runtimeType}');
    }
  }

  void _subscribeFirestoreEntitlement(String uid) {
    try {
      _firestoreSubscription = _backend.watchUserEntitlement(uid).listen(
        (entitlement) {
          if (_activeUid != uid || entitlement == null) return;
          _applyVerifiedEntitlement(uid, entitlement);
        },
        onError: (Object err) {
          debugPrint('[EntitlementService] Firestore stream notice: ${err.runtimeType}');
          if (_activeUid == uid && !_entitlement.isCurrentlyActive(nowMs: _nowMs())) {
            _entitlement = AdFreeEntitlement.none;
            notifyListeners();
          }
        },
      );
    } catch (e) {
      debugPrint('[EntitlementService] Firestore subscribe notice: ${e.runtimeType}');
    }
  }

  void _applyVerifiedEntitlement(String uid, AdFreeEntitlement next) {
    if (_activeUid != uid) return;
    _entitlement = next;
    unawaited(_persistEntitlementForUid(uid, next));
    notifyListeners();
  }

  /// Clears locally cached entitlement for a deleted user account.
  Future<void> clearDeletedUserEntitlementCache(String? uid) async {
    await _firestoreSubscription?.cancel();
    _firestoreSubscription = null;
    _activeUid = null;
    _entitlement = AdFreeEntitlement.none;
    _isPurchasing = false;
    _isVerifying = false;
    _isRestoring = false;
    _isPendingPurchase = false;
    _pendingRetryPurchase = null;
    _pendingRetryUid = null;
    _inFlightTokenKeys.clear();
    _verifiedTokenKeys.clear();
    _errorMessage = null;
    _statusMessage = null;

    try {
      final prefs = await SharedPreferences.getInstance();
      final trimmedUid = uid?.trim();
      if (trimmedUid != null && trimmedUid.isNotEmpty) {
        await prefs.remove('$_cacheKeyPrefix$trimmedUid');
      } else {
        final allKeys = prefs.getKeys();
        for (final key in allKeys) {
          if (key.startsWith(_cacheKeyPrefix)) {
            await prefs.remove(key);
          }
        }
      }
    } catch (e) {
      debugPrint('[EntitlementService] Clear cache notice: ${e.runtimeType}');
    }
    notifyListeners();
  }

  /// Queries Google Play Billing availability and fetches `ad_free_monthly`
  /// ProductDetails including localized store pricing.
  Future<void> refreshStoreProducts() async {
    _isLoadingProduct = true;
    notifyListeners();

    try {
      final available = await _billing.isAvailable();
      _isStoreAvailable = available;
      if (!available) {
        _productDetails = null;
        return;
      }

      final response = await _billing.queryProductDetails({adFreeProductId});
      if (response.error != null) {
        _productDetails = null;
        _errorMessage = 'Unable to load subscription details from Google Play.';
        return;
      }

      final matches = response.productDetails
          .where((p) => p.id == adFreeProductId)
          .toList();
      _productDetails = matches.isNotEmpty ? matches.first : null;
    } catch (e) {
      _isStoreAvailable = false;
      _productDetails = null;
      debugPrint('[EntitlementService] Product query notice: ${e.runtimeType}');
    } finally {
      _isLoadingProduct = false;
      notifyListeners();
    }
  }

  /// Initiates Google Play subscription purchase for `ad_free_monthly`.
  /// Never hardcodes price or grants entitlement client-side.
  Future<bool> startSubscriptionPurchase() async {
    if (isBusy) return false;

    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.trim().isEmpty) {
      _errorMessage = 'Please sign in with Google before subscribing.';
      notifyListeners();
      return false;
    }
    _activeUid = uid;

    if (!_isStoreAvailable || _productDetails == null) {
      await refreshStoreProducts();
    }

    final product = _productDetails;
    if (!_isStoreAvailable || product == null) {
      _errorMessage =
          'Subscription product is currently unavailable on Google Play.';
      notifyListeners();
      return false;
    }

    _errorMessage = null;
    _statusMessage = null;
    _isPurchasing = true;
    _isPendingPurchase = false;
    notifyListeners();

    try {
      final param = PurchaseParam(
        productDetails: product,
        applicationUserName: uid,
      );
      final launched = await _billing.buyNonConsumable(purchaseParam: param);
      if (!launched) {
        _isPurchasing = false;
        _errorMessage = 'Could not open Google Play purchase flow.';
        notifyListeners();
      }
      return launched;
    } catch (e) {
      _isPurchasing = false;
      _errorMessage = 'Unable to start subscription purchase. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.productID != adFreeProductId) {
        continue;
      }

      if (_restoreCollectorCompleter != null &&
          !_restoreCollectorCompleter!.isCompleted &&
          (purchase.status == PurchaseStatus.restored ||
              purchase.status == PurchaseStatus.purchased)) {
        _restoredCandidates.add(purchase);
        continue;
      }

      switch (purchase.status) {
        case PurchaseStatus.pending:
          _isPurchasing = true;
          _isPendingPurchase = true;
          _errorMessage = null;
          _statusMessage =
              'Payment is pending confirmation from Google Play. Ad-Free will unlock once verified.';
          notifyListeners();
          break;

        case PurchaseStatus.canceled:
          _isPurchasing = false;
          _isPendingPurchase = false;
          _errorMessage = null;
          _statusMessage = 'Purchase was canceled.';
          notifyListeners();
          break;

        case PurchaseStatus.error:
          _isPurchasing = false;
          _isPendingPurchase = false;
          _errorMessage =
              purchase.error?.message ?? 'Google Play reported a billing error.';
          _statusMessage = null;
          notifyListeners();
          break;

        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          _isPurchasing = false;
          _isPendingPurchase = false;
          await _verifyPurchaseWithBackend(purchase);
          break;
      }
    }
  }

  Future<void> _verifyPurchaseWithBackend(PurchaseDetails purchase) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.trim().isEmpty) {
      _errorMessage = 'Sign in required to verify your subscription.';
      notifyListeners();
      return;
    }

    final token = purchase.verificationData.serverVerificationData.trim();
    if (token.isEmpty) {
      _errorMessage = 'Missing purchase verification token from Google Play.';
      notifyListeners();
      return;
    }

    final tokenKey = '$uid:$token';
    if (_inFlightTokenKeys.contains(tokenKey)) {
      return;
    }
    if (_verifiedTokenKeys.contains(tokenKey) && isAdFree) {
      await _safeCompletePurchase(purchase);
      return;
    }

    _inFlightTokenKeys.add(tokenKey);
    _isVerifying = true;
    _errorMessage = null;
    _statusMessage = 'Verifying subscription with server...';
    notifyListeners();

    try {
      final verifiedEntitlement = await _backend.verifyPlaySubscription(
        productId: purchase.productID,
        purchaseToken: token,
      );

      if (_auth.currentUser?.uid != uid) {
        return;
      }

      _pendingRetryPurchase = null;
      _pendingRetryUid = null;
      _verifiedTokenKeys.add(tokenKey);
      _applyVerifiedEntitlement(uid, verifiedEntitlement);

      await _safeCompletePurchase(purchase);

      if (verifiedEntitlement.isCurrentlyActive(nowMs: _nowMs())) {
        _statusMessage = 'Ad-Free subscription verified and active.';
        _errorMessage = null;
      } else {
        _statusMessage =
            'Subscription status: ${verifiedEntitlement.effectiveStatus(nowMs: _nowMs()).name}.';
      }
    } catch (e) {
      if (_auth.currentUser?.uid != uid) {
        return;
      }
      if (_isTransientError(e)) {
        _pendingRetryPurchase = purchase;
        _pendingRetryUid = uid;
        _errorMessage =
            'Network unavailable while verifying purchase. Tap Retry Verification when online.';
        _statusMessage = null;
      } else {
        _pendingRetryPurchase = null;
        _pendingRetryUid = null;
        _errorMessage = _mapBackendError(e);
        _statusMessage = null;
      }
    } finally {
      _inFlightTokenKeys.remove(tokenKey);
      _isVerifying = false;
      notifyListeners();
    }
  }

  Future<void> _safeCompletePurchase(PurchaseDetails purchase) async {
    if (!purchase.pendingCompletePurchase) return;
    try {
      await _billing.completePurchase(purchase);
    } catch (e) {
      debugPrint('[EntitlementService] completePurchase notice: ${e.runtimeType}');
    }
  }

  /// Retries verification of the last purchase that hit a transient network error.
  Future<void> retryPendingVerification() async {
    final pending = _pendingRetryPurchase;
    final uid = _auth.currentUser?.uid;
    if (pending == null || uid == null || _pendingRetryUid != uid) {
      return;
    }
    await _verifyPurchaseWithBackend(pending);
  }

  /// Queries Google Play for historical purchases and calls the backend
  /// `restoreEntitlement` callable to revalidate ownership and expiry.
  Future<bool> restorePurchases({
    Duration collectionWindow = const Duration(milliseconds: 600),
  }) async {
    if (isBusy) return false;

    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.trim().isEmpty) {
      _errorMessage = 'Please sign in with Google to restore purchases.';
      notifyListeners();
      return false;
    }
    _activeUid = uid;

    _isRestoring = true;
    _errorMessage = null;
    _statusMessage = 'Checking Google Play purchases...';
    _restoredCandidates.clear();
    final collector = Completer<void>();
    _restoreCollectorCompleter = collector;
    notifyListeners();

    try {
      final available = await _billing.isAvailable();
      _isStoreAvailable = available;

      if (available) {
        await _billing.restorePurchases(applicationUserName: uid);
        await Future.any<void>([
          collector.future,
          Future<void>.delayed(collectionWindow),
        ]);
      }

      if (!collector.isCompleted) {
        collector.complete();
      }
      _restoreCollectorCompleter = null;

      final candidateList = <Map<String, String>>[];
      final seenTokens = <String>{};
      for (final p in _restoredCandidates) {
        final token = p.verificationData.serverVerificationData.trim();
        if (p.productID == adFreeProductId &&
            token.length >= 8 &&
            seenTokens.add(token)) {
          candidateList.add({
            'productId': p.productID,
            'purchaseToken': token,
          });
        }
      }

      final result = await _backend.restoreEntitlement(purchases: candidateList);

      if (_auth.currentUser?.uid != uid) {
        return false;
      }

      if (result.entitlement != null) {
        _applyVerifiedEntitlement(uid, result.entitlement!);
      }

      for (final p in _restoredCandidates) {
        final token = p.verificationData.serverVerificationData.trim();
        if (result.restored &&
            p.productID == adFreeProductId &&
            token.length >= 8) {
          await _safeCompletePurchase(p);
        }
      }

      if (result.restored &&
          (result.entitlement?.isCurrentlyActive(nowMs: _nowMs()) ?? false)) {
        _statusMessage = 'Ad-Free subscription restored.';
        _errorMessage = null;
        return true;
      } else {
        _statusMessage = 'No active subscription found for this account.';
        _errorMessage = null;
        return false;
      }
    } catch (e) {
      _errorMessage = _mapBackendError(e);
      _statusMessage = null;
      return false;
    } finally {
      if (_restoreCollectorCompleter != null &&
          !_restoreCollectorCompleter!.isCompleted) {
        _restoreCollectorCompleter!.complete();
      }
      _restoreCollectorCompleter = null;
      _restoredCandidates.clear();
      _isRestoring = false;
      notifyListeners();
    }
  }

  bool _isTransientError(Object e) {
    if (e is TransientVerificationException || e is TimeoutException) {
      return true;
    }
    if (e is FirebaseFunctionsException) {
      return e.code == 'unavailable' ||
          e.code == 'deadline-exceeded' ||
          e.code == 'aborted';
    }
    final typeName = e.runtimeType.toString();
    return typeName.contains('SocketException') ||
        typeName.contains('ClientException');
  }

  String _mapBackendError(Object e) {
    if (e is TransientVerificationException) return e.message;
    if (e is PermanentVerificationException) return e.message;
    if (e is FirebaseFunctionsException) {
      switch (e.code) {
        case 'unauthenticated':
          return 'Please sign in again to verify your subscription.';
        case 'permission-denied':
          return 'This subscription belongs to a different Google/READY TO NAVIGATE account.';
        case 'unavailable':
        case 'deadline-exceeded':
          return 'Verification service is temporarily unavailable. Please try again.';
        default:
          return e.message ?? 'Unable to verify subscription (${e.code}).';
      }
    }
    return 'Unable to complete subscription request. Please try again.';
  }

  @override
  void dispose() {
    _purchaseSubscription?.cancel();
    _authSubscription?.cancel();
    _firestoreSubscription?.cancel();
    super.dispose();
  }
}
