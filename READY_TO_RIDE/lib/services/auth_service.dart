import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'entitlement_service.dart';

enum AccountDeletionStage {
  idle,
  reauthenticating,
  deletingBackend,
  cleaningLocal,
  completed,
}

enum AccountDeletionStatus {
  success,
  cancelled,
  inProgress,
  error,
}

class AccountDeletionResult {
  final AccountDeletionStatus status;
  final String? errorMessage;

  const AccountDeletionResult._(this.status, [this.errorMessage]);

  const AccountDeletionResult.success() : this._(AccountDeletionStatus.success);
  const AccountDeletionResult.cancelled() : this._(AccountDeletionStatus.cancelled);
  const AccountDeletionResult.inProgress() : this._(AccountDeletionStatus.inProgress);
  const AccountDeletionResult.error(String message)
      : this._(AccountDeletionStatus.error, message);
}

/// Authentication Service managing Firebase Auth & Google Sign-In SDK 7.x infrastructure.
/// Decoupled, non-blocking, and preserves existing anonymous app flow.
class AuthService extends ChangeNotifier {
  static final AuthService _instance = AuthService._internal();
  static AuthService get instance => _instance;
  factory AuthService() => _instance;
  AuthService._internal();

  FirebaseAuth get _auth => FirebaseAuth.instance;
  GoogleSignIn get _googleSignIn => GoogleSignIn.instance;

  bool _isGoogleSignInInitialized = false;
  bool get isGoogleSignInInitialized => _isGoogleSignInInitialized;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _lastErrorMessage;
  String? get lastErrorMessage => _lastErrorMessage;

  bool _isSessionChecked = false;
  bool get isSessionChecked => _isSessionChecked;

  StreamSubscription<User?>? _sessionListenerSubscription;
  // Test mode hooks for automated widget & unit testing
  StreamController<User?>? _testAuthStreamController;
  User? _testUser;
  bool _isTestMode = false;
  Future<bool> Function()? _testReauthenticateHandler;
  Future<void> Function()? _testDeleteAccountCallableHandler;

  bool _isDeletingAccount = false;
  bool get isDeletingAccount => _isDeletingAccount;

  AccountDeletionStage _deletionStage = AccountDeletionStage.idle;
  AccountDeletionStage get deletionStage => _deletionStage;

  bool get isAuthenticated => currentUser != null;

  User? get currentUser {
    if (_isTestMode) return _testUser;
    try {
      return _auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  Stream<User?> get authStateChanges {
    if (_isTestMode && _testAuthStreamController != null) {
      return _testAuthStreamController!.stream;
    }
    try {
      return _auth.authStateChanges();
    } catch (_) {
      return const Stream.empty();
    }
  }

  String? get userEmail => currentUser?.email;
  String? get userDisplayName => currentUser?.displayName;
  String? get userPhotoUrl => currentUser?.photoURL;

  void clearError() {
    _lastErrorMessage = null;
    notifyListeners();
  }

  /// Initializes the Google Sign-In 7.x SDK infrastructure safely
  Future<void> initializeGoogleSignIn() async {
    if (_isGoogleSignInInitialized) return;
    try {
      await _googleSignIn.initialize();
      _isGoogleSignInInitialized = true;
      notifyListeners();
    } catch (e) {
      debugPrint('[AuthService] GoogleSignIn initialization notice: $e');
    }
  }

  /// Starts listening to Firebase Auth state to mark session as verified
  void initSessionListener() {
    _sessionListenerSubscription?.cancel();
    _sessionListenerSubscription = null;
    try {
      _sessionListenerSubscription = _auth.authStateChanges().listen((user) {
        _isSessionChecked = true;
        notifyListeners();
      });
    } catch (_) {
      _isSessionChecked = true;
    }
  }

  /// Signs in using Google Sign-In 7.x and Firebase Auth
  Future<UserCredential?> signInWithGoogle() async {
    if (_isLoading) return null; // Debounce duplicate taps
    _isLoading = true;
    _lastErrorMessage = null;
    notifyListeners();

    try {
      if (!_isGoogleSignInInitialized) {
        await initializeGoogleSignIn();
      }

      final googleAccount = await _googleSignIn.authenticate();
      final GoogleSignInAuthentication googleAuth = googleAccount.authentication;

      if (googleAuth.idToken == null || googleAuth.idToken!.isEmpty) {
        throw FirebaseAuthException(
          code: 'missing-id-token',
          message: 'Unable to retrieve Google ID token. Please try again.',
        );
      }

      final OAuthCredential credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      final userCredential = await _auth.signInWithCredential(credential);
      _isSessionChecked = true;
      _lastErrorMessage = null;
      notifyListeners();
      return userCredential;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        debugPrint('[AuthService] User cancelled Google Sign-In.');
        _lastErrorMessage = 'Sign-in cancelled. Please continue with Google to access your motorcycle dashboard.';
        return null;
      }
      debugPrint('[AuthService] GoogleSignInException: ${e.code} ${e.description}');
      _lastErrorMessage = e.description ?? 'Google Sign-In failed (${e.code.name}). Please try again.';
      rethrow;
    } on FirebaseAuthException catch (e) {
      debugPrint('[AuthService] FirebaseAuthException [${e.code}]: ${e.message}');
      _lastErrorMessage = _mapFirebaseAuthError(e);
      rethrow;
    } catch (e) {
      debugPrint('[AuthService] Unexpected Sign-In error: $e');
      _lastErrorMessage = 'Authentication failed. Please check your connection and try again.';
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Signs out from both Firebase Auth and Google Sign-In
  Future<void> signOut() async {
    _isLoading = true;
    notifyListeners();
    try {
      if (!_isTestMode) {
        try {
          await _googleSignIn.signOut();
        } catch (e) {
          debugPrint('[AuthService] Google sign out notice: $e');
        }
        try {
          await _auth.signOut();
        } catch (e) {
          debugPrint('[AuthService] Firebase sign out notice: $e');
        }
      } else {
        setMockUser(null);
      }
      notifyListeners();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _setDeletionStage(AccountDeletionStage stage) {
    _deletionStage = stage;
    notifyListeners();
  }

  /// Re-authenticates the currently signed-in Google user using a fresh ID token.
  /// Returns true on success, false if the user cancelled Google Sign-In.
  Future<bool> _reauthenticateWithGoogle() async {
    if (_testReauthenticateHandler != null) {
      return await _testReauthenticateHandler!();
    }

    final user = currentUser;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'No authenticated user session found.',
      );
    }

    if (!_isGoogleSignInInitialized) {
      await initializeGoogleSignIn();
    }

    final googleAccount = await _googleSignIn.authenticate();
    final googleAuth = googleAccount.authentication;
    final idToken = googleAuth.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw FirebaseAuthException(
        code: 'missing-id-token',
        message: 'Unable to retrieve Google ID token. Please try again.',
      );
    }

    final credential = GoogleAuthProvider.credential(idToken: idToken);
    await user.reauthenticateWithCredential(credential);
    return true;
  }

  /// Calls the `deleteUserAccount` Cloud Function in `asia-south1`.
  /// Never sends a UID in the request payload; UID is derived server-side.
  Future<void> _invokeDeleteUserAccountCallable() async {
    if (_testDeleteAccountCallableHandler != null) {
      await _testDeleteAccountCallableHandler!();
      return;
    }

    final callable = FirebaseFunctions.instanceFor(region: 'asia-south1')
        .httpsCallable('deleteUserAccount');
    await callable.call<dynamic>();
  }

  static bool _isConfirmedAuthUserNotFound(Object err) {
    return err is FirebaseAuthException && err.code == 'user-not-found';
  }

  /// Independently verifies with Firebase Auth whether the current user record
  /// has actually been deleted (`user-not-found`). Never treats expired tokens,
  /// disabled accounts, or generic unauthenticated errors as proof of deletion.
  Future<bool> _verifyAuthUserAlreadyDeleted() async {
    final user = currentUser;
    if (user == null) return false;
    try {
      await user.reload();
      return false;
    } catch (reloadErr) {
      return _isConfirmedAuthUserNotFound(reloadErr);
    }
  }

  static String _mapAccountDeletionError(Object err) {
    if (err is GoogleSignInException) {
      return err.description ??
          'Google re-authentication failed (${err.code.name}). Please try again.';
    }
    if (err is FirebaseFunctionsException) {
      switch (err.code) {
        case 'unauthenticated':
          return 'Your session expired. Please verify your Google account and try again.';
        case 'unavailable':
        case 'deadline-exceeded':
          return 'Account deletion service is temporarily unavailable. Please check your internet connection and retry.';
        default:
          return err.message ?? 'Unable to delete account (${err.code}). Please try again.';
      }
    }
    if (err is FirebaseAuthException) {
      return _mapFirebaseAuthError(err);
    }
    return 'Unable to delete your account right now. Please check your connection and try again.';
  }

  /// Executes Google re-authentication, server-side `deleteUserAccount` deletion,
  /// and post-confirmation local user-data cleanup + sign-out.
  Future<AccountDeletionResult> deleteAccount({
    required Future<void> Function() onLocalCleanup,
  }) async {
    if (_isDeletingAccount) {
      return const AccountDeletionResult.inProgress();
    }

    _isDeletingAccount = true;
    _lastErrorMessage = null;
    _setDeletionStage(AccountDeletionStage.reauthenticating);

    var alreadyDeletedOnBackend = false;

    try {
      try {
        final reauthed = await _reauthenticateWithGoogle();
        if (!reauthed) {
          _setDeletionStage(AccountDeletionStage.idle);
          return const AccountDeletionResult.cancelled();
        }
      } on GoogleSignInException catch (e) {
        if (e.code == GoogleSignInExceptionCode.canceled) {
          _setDeletionStage(AccountDeletionStage.idle);
          return const AccountDeletionResult.cancelled();
        }
        rethrow;
      } catch (e) {
        if (_isConfirmedAuthUserNotFound(e) &&
            await _verifyAuthUserAlreadyDeleted()) {
          alreadyDeletedOnBackend = true;
        } else {
          rethrow;
        }
      }

      if (!alreadyDeletedOnBackend) {
        _setDeletionStage(AccountDeletionStage.deletingBackend);
        try {
          await _invokeDeleteUserAccountCallable();
        } on FirebaseFunctionsException catch (e) {
          // If the backend already deleted the Auth user on an earlier attempt
          // whose response was lost, independently confirm via reload() == user-not-found.
          if (e.code == 'unauthenticated') {
            alreadyDeletedOnBackend = await _verifyAuthUserAlreadyDeleted();
          }
          if (!alreadyDeletedOnBackend) {
            rethrow;
          }
        }
      }

      _setDeletionStage(AccountDeletionStage.cleaningLocal);
      final deletedUid = currentUser?.uid;
      await onLocalCleanup();
      await EntitlementService.instance.clearDeletedUserEntitlementCache(deletedUid);
      await signOut();
      _setDeletionStage(AccountDeletionStage.completed);
      return const AccountDeletionResult.success();
    } catch (e) {
      final message = _mapAccountDeletionError(e);
      _lastErrorMessage = message;
      _setDeletionStage(AccountDeletionStage.idle);
      return AccountDeletionResult.error(message);
    } finally {
      _isDeletingAccount = false;
      notifyListeners();
    }
  }

  static String _mapFirebaseAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'network-request-failed':
        return 'Network connection unavailable. Please check your internet connection and try again.';
      case 'account-exists-with-different-credential':
        return 'An account already exists with a different credential for this email address.';
      case 'user-disabled':
        return 'This account has been disabled. Please contact support.';
      case 'invalid-credential':
        return 'Invalid Google credentials. Please verify your Google account and try again.';
      case 'operation-not-allowed':
        return 'Google Sign-In is not enabled for this project. Please check Firebase Console.';
      default:
        return e.message ?? 'Authentication error (${e.code}). Please try again.';
    }
  }

  // --- Testing Methods ---
  @visibleForTesting
  void enableTestMode({User? initialUser, bool isSessionChecked = true}) {
    _isTestMode = true;
    _testUser = initialUser;
    _isSessionChecked = isSessionChecked;
    _testAuthStreamController = StreamController<User?>.broadcast();
    if (initialUser != null) {
      _testAuthStreamController!.add(initialUser);
    }
    notifyListeners();
  }

  @visibleForTesting
  void setMockUser(User? user) {
    _testUser = user;
    _isSessionChecked = true;
    _testAuthStreamController?.add(user);
    notifyListeners();
  }

  @visibleForTesting
  void setAccountDeletionTestHandlers({
    Future<bool> Function()? onReauthenticate,
    Future<void> Function()? onDeleteAccountCallable,
  }) {
    _testReauthenticateHandler = onReauthenticate;
    _testDeleteAccountCallableHandler = onDeleteAccountCallable;
  }

  @visibleForTesting
  void resetTestMode() {
    _sessionListenerSubscription?.cancel();
    _sessionListenerSubscription = null;
    _isTestMode = false;
    _testUser = null;
    _isSessionChecked = false;
    _testAuthStreamController?.close();
    _testAuthStreamController = null;
    _testReauthenticateHandler = null;
    _testDeleteAccountCallableHandler = null;
    _isDeletingAccount = false;
    _deletionStage = AccountDeletionStage.idle;
    _lastErrorMessage = null;
    _isLoading = false;
    notifyListeners();
  }
}
