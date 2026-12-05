import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../errors/app_exception.dart';

/// Email/password & Google login. The app signs in with Firebase Auth, then
/// sends the Firebase ID token to the EduTrack backend, which knows the role
/// and department.
abstract class LoginService {
  /// True when a login is saved on this phone.
  bool get hasSession;

  /// Throws [LoginException].
  Future<void> signIn(String email, String password);

  /// "Continue with Google": native Google account picker, with automatic
  /// fallback to Firebase's OAuth flow if native Credential Manager fails.
  /// Returns false when the user closed the picker. Throws [LoginException].
  Future<bool> signInWithGoogle();

  /// The current Firebase ID token (refreshed automatically when it is old),
  /// or null when nobody is signed in.
  Future<String?> idToken();

  Future<void> signOut();

  /// Throws [LoginException] (e.g. the current password is wrong).
  Future<void> changePassword(String current, String next);
}

/// A login error with a message the UI can show. [code] is Firebase's
/// error code, e.g. `invalid-credential`, `user-disabled`.
class LoginException extends AppException {
  const LoginException(this.code, super.message);

  final String code;

  /// Firebase couldn't confirm the email + password. The account may
  /// still be an old (pre-Firebase) one that the backend can move over.
  bool get maybeOldAccount =>
      code == 'invalid-credential' ||
      code == 'user-not-found' ||
      code == 'wrong-password' ||
      code == 'INVALID_LOGIN_CREDENTIALS';
}

/// Firebase project settings (from `google-services.json`). Given in code so
/// the app works without the Google Services Gradle plugin. Each value can be
/// overridden in `.env` via `--dart-define-from-file=.env`.
class FirebaseConfig {
  FirebaseConfig._();

  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _bucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const _webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// The Web OAuth Client ID registered in Firebase Authentication -> Google
  /// & Google Cloud Console for project `uniconnect-15e20`.
  static String get googleWebClientId => _or(
    _webClientId,
    '338345955735-remdt779obrlof12tlb68lht25gf1vf4.apps.googleusercontent.com',
  );

  static String _or(String value, String fallback) =>
      value.trim().isEmpty ? fallback : value.trim();

  static final options = FirebaseOptions(
    apiKey: _or(_apiKey, 'AIzaSyA4DX4_hphxipMlj6B6En7BKyuUZW0dFx8'),
    appId: _or(_appId, '1:338345955735:android:753a09ad88a264821f34d2'),
    messagingSenderId: _or(_senderId, '338345955735'),
    projectId: _or(_projectId, 'uniconnect-15e20'),
    storageBucket: _or(_bucket, 'uniconnect-15e20.firebasestorage.app'),
  );
}

class FirebaseLoginService implements LoginService {
  FirebaseLoginService([FirebaseAuth? auth])
    : _authOverride = auth,
      _nativeGoogleOverride = null,
      _providerFallbackOverride = null;

  @visibleForTesting
  FirebaseLoginService.test({
    FirebaseAuth? auth,
    Future<String?> Function()? nativeGoogleIdToken,
    Future<bool> Function(FirebaseAuth auth)? providerFallback,
  }) : _authOverride = auth,
       _nativeGoogleOverride = nativeGoogleIdToken,
       _providerFallbackOverride = providerFallback;

  final FirebaseAuth? _authOverride;
  final Future<String?> Function()? _nativeGoogleOverride;
  final Future<bool> Function(FirebaseAuth auth)? _providerFallbackOverride;

  FirebaseAuth? get _authOrNull {
    if (_authOverride != null) return _authOverride;
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  FirebaseAuth get _requireAuth {
    final auth = _authOrNull;
    if (auth == null) {
      throw const LoginException(
        'firebase-not-initialized',
        'Firebase Auth is not initialized. Check your Firebase configuration and rebuild.',
      );
    }
    return auth;
  }

  @override
  bool get hasSession => _authOrNull?.currentUser != null;

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await _requireAuth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw _friendly(e);
    }
  }

  bool _googleReady = false;

  Future<String?> _obtainNativeGoogleIdToken() async {
    if (_nativeGoogleOverride != null) {
      return _nativeGoogleOverride();
    }
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(serverClientId: FirebaseConfig.googleWebClientId);
      _googleReady = true;
    }
    final account = await google.authenticate();
    return account.authentication.idToken;
  }

  Future<bool> _signInWithGoogleProviderFallback(FirebaseAuth auth) async {
    if (_providerFallbackOverride != null) {
      return _providerFallbackOverride(auth);
    }
    try {
      final provider = GoogleAuthProvider()
        ..setCustomParameters(const {'prompt': 'select_account'});
      await auth.signInWithProvider(provider);
      return true;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'canceled' || e.code == 'web-context-canceled') {
        return false;
      }
      throw _friendlyGoogle(e);
    } catch (e) {
      debugPrint('Google signInWithProvider fallback failed: $e');
      throw LoginException(
        'google-oauth-failed',
        'Google login could not complete: $e',
      );
    }
  }

  @override
  Future<bool> signInWithGoogle() async {
    final auth = _requireAuth;
    String? idToken;
    try {
      idToken = await _obtainNativeGoogleIdToken();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      debugPrint(
        'Native Google Sign-In fell back to provider OAuth: ${e.code} (${e.description})',
      );
      // Credential Manager can fail locally if the Android debug SHA-1 or Play
      // Services is not set up; fall back to Firebase's OAuth browser flow.
      return _signInWithGoogleProviderFallback(auth);
    } catch (e) {
      debugPrint('Native Google Sign-In threw non-GoogleSignInException: $e');
      return _signInWithGoogleProviderFallback(auth);
    }
    if (idToken == null) {
      return _signInWithGoogleProviderFallback(auth);
    }
    try {
      await auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
    } on FirebaseAuthException catch (e) {
      // Stale or mismatched OAuth client ID on cached native credential -> recover via provider flow.
      if (e.code == 'invalid-credential') {
        return _signInWithGoogleProviderFallback(auth);
      }
      throw _friendlyGoogle(e);
    }
    return true;
  }

  static LoginException _friendlyGoogle(FirebaseAuthException e) {
    if (e.code == 'invalid-credential') {
      return LoginException(
        e.code,
        'Google login token was rejected by Firebase. Check GOOGLE_WEB_CLIENT_ID and Firebase Google provider settings.',
      );
    }
    return _friendly(e);
  }

  @override
  Future<String?> idToken() async {
    final auth = _authOrNull;
    if (auth == null) return null;
    try {
      return await auth.currentUser?.getIdToken();
    } on FirebaseAuthException catch (e) {
      // Disabled / deleted login, or the session was ended by the admin.
      throw _friendly(e);
    }
  }

  @override
  Future<void> signOut() async {
    final auth = _authOrNull;
    if (auth != null) {
      try {
        await auth.signOut();
      } catch (_) {}
    }
    // So the next "Continue with Google" shows the account picker again.
    if (_googleReady) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }

  @override
  Future<void> changePassword(String current, String next) async {
    final user = _requireAuth.currentUser;
    if (user == null || user.email == null) {
      throw const LoginException('no-user', 'Please log in again.');
    }
    if (!user.providerData.any((p) => p.providerId == 'password')) {
      throw const LoginException(
        'no-password',
        'You log in with Google, so there is no EduTrack password to change.',
      );
    }
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email!, password: current),
      );
      await user.updatePassword(next);
    } on FirebaseAuthException catch (e) {
      final f = _friendly(e);
      throw f.maybeOldAccount
          ? LoginException(e.code, 'Current password is wrong.')
          : f;
    }
  }

  static LoginException _friendly(FirebaseAuthException e) {
    final message = switch (e.code) {
      'invalid-credential' ||
      'user-not-found' ||
      'wrong-password' ||
      'INVALID_LOGIN_CREDENTIALS' => 'Wrong email or password.',
      'invalid-email' => 'Enter a valid email.',
      'email-already-in-use' =>
        'This email is already registered. Sign in instead.',
      'configuration-not-found' || 'CONFIGURATION_NOT_FOUND' =>
        'Firebase login is not set up yet. Ask the admin to open '
            'Firebase console → Authentication → Get started.',
      'operation-not-allowed' =>
        'This login method is turned off in Firebase. '
            'Ask the admin to turn it on in Firebase console.',
      'account-exists-with-different-credential' =>
        'This email already has a password login. '
            'Log in with your email and password.',
      'user-disabled' => 'Your access is disabled. Please contact the admin.',
      'too-many-requests' =>
        'Too many tries. Please wait a few minutes and try again.',
      'network-request-failed' =>
        'No internet connection. Please check it and try again.',
      'weak-password' => 'Password must be at least 6 characters.',
      'requires-recent-login' ||
      'user-token-expired' => 'Session expired. Please log in again.',
      _ => e.message ?? 'Login failed (${e.code}).',
    };
    return LoginException(e.code, message);
  }
}
