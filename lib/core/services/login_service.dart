import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';

/// Email/password login. The app signs in with Supabase Auth, then sends the
/// access token to the EduTrack backend, which knows the role and department.
abstract class LoginService {
  /// True when a login is saved on this phone.
  bool get hasSession;

  /// True when the active auth user has confirmed their email address.
  bool get isCurrentUserConfirmed => false;

  /// Display name stored in the active auth profile, if any.
  String? get currentUserName => null;

  /// Throws [LoginException].
  Future<void> signIn(String email, String password);

  /// Creates an email/password account in Supabase Auth.
  /// Returns `true` when email OTP verification is required before sign-in,
  /// or `false` if Supabase immediately issued an active session.
  /// Throws [LoginException].
  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
  });

  /// Verifies the email OTP code sent on sign-up and establishes a session.
  /// Throws [LoginException].
  Future<void> verifyEmailOtp({required String email, required String token});

  /// Re-sends the sign-up verification OTP email. Throws [LoginException].
  Future<void> resendEmailOtp({required String email});

  /// "Continue with Google": the Google account picker, then Supabase Auth.
  /// Returns false when the user closed the picker. Throws [LoginException].
  Future<bool> signInWithGoogle();

  /// The current access token (refreshed automatically when it is old), or
  /// null when nobody is signed in.
  Future<String?> idToken();

  Future<void> signOut();

  /// Throws [LoginException] (e.g. the current password is wrong).
  Future<void> changePassword(String current, String next);
}

/// A login error with a message the UI can show. [code] is the normalized
/// auth error code, e.g. `invalid_credentials`, `user_banned`.
class LoginException extends AppException {
  const LoginException(this.code, super.message);

  final String code;

  /// Supabase Auth couldn't confirm the email + password. The account may
  /// still be a legacy (password_hash) one that the backend can migrate.
  bool get maybeOldAccount =>
      code == 'invalid_credentials' ||
      code == 'invalid_grant' ||
      code == 'user_not_found' ||
      code == 'invalid-credential' ||
      code == 'user-not-found' ||
      code == 'wrong-password' ||
      code == 'INVALID_LOGIN_CREDENTIALS';
}

/// Supabase Auth and Google Sign-In settings. Values come from `--dart-define`
/// or `--dart-define-from-file=.env`; [url] defaults to the project's Supabase
/// instance when omitted.
class SupabaseConfig {
  SupabaseConfig._();

  static const _defaultUrl = 'https://rpsokyjltxzqguthkbnd.supabase.co';
  static const _defaultPublishableKey =
      'sb_publishable_JzftwG5kmtQNcpmEJWZj-Q_-v0_k30o';
  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const _anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const _legacyKey = String.fromEnvironment('SUPABASE_KEY');
  static const _webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// Strips accidental suffixes such as `/rest/v1` or `/auth/v1` so users who
  /// paste the Supabase Data API URL still connect cleanly to Supabase Auth.
  static String normalizeUrl(String raw) {
    final trimmed = raw.trim().replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
      return '${uri.scheme}://${uri.authority}';
    }
    return trimmed;
  }

  static String get url => normalizeUrl(_or(_url, _defaultUrl));

  /// Supabase publishable / anon key (safe for client apps).
  static String get publishableKey {
    for (final candidate in [_publishableKey, _anonKey, _legacyKey]) {
      final trimmed = candidate.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return _defaultPublishableKey;
  }

  static bool get isConfigured => url.isNotEmpty && publishableKey.isNotEmpty;

  /// Web OAuth Client ID registered in Google Cloud Console & Supabase Google
  /// Auth provider settings.
  static String get googleWebClientId => _or(
    _webClientId,
    '328739659198-6abe00aesep3tbkc6r7gb0j6fcg6hovg.apps.googleusercontent.com',
  );

  /// Deep-link callback URI registered in AndroidManifest and Supabase
  /// Authentication -> URL Configuration -> Redirect URLs.
  static const oauthRedirectUrl = 'com.edutrack.app://login-callback';

  static String _or(String value, String fallback) =>
      value.trim().isEmpty ? fallback : value.trim();
}

class SupabaseLoginService implements LoginService {
  SupabaseLoginService([GoTrueClient? auth])
    : _authOverride = auth,
      _nativeGoogleOverride = null,
      _oauthFallbackOverride = null;

  @visibleForTesting
  SupabaseLoginService.test({
    GoTrueClient? auth,
    Future<String?> Function()? nativeGoogleIdToken,
    Future<bool> Function(GoTrueClient auth)? oauthFallback,
  }) : _authOverride = auth,
       _nativeGoogleOverride = nativeGoogleIdToken,
       _oauthFallbackOverride = oauthFallback;

  final GoTrueClient? _authOverride;
  final Future<String?> Function()? _nativeGoogleOverride;
  final Future<bool> Function(GoTrueClient auth)? _oauthFallbackOverride;

  GoTrueClient? get _authOrNull {
    if (_authOverride != null) return _authOverride;
    try {
      return Supabase.instance.client.auth;
    } catch (_) {
      return null;
    }
  }

  GoTrueClient get _requireAuth {
    final auth = _authOrNull;
    if (auth == null) {
      throw const LoginException(
        'supabase-not-configured',
        'Supabase Auth is not configured yet. Add SUPABASE_URL and '
            'SUPABASE_ANON_KEY to .env and rebuild with '
            '--dart-define-from-file=.env.',
      );
    }
    return auth;
  }

  @override
  bool get hasSession => _authOrNull?.currentSession != null;

  @override
  bool get isCurrentUserConfirmed =>
      _authOrNull?.currentUser?.emailConfirmedAt != null;

  @override
  String? get currentUserName {
    final meta = _authOrNull?.currentUser?.userMetadata;
    if (meta == null) return null;
    for (final key in ['full_name', 'name']) {
      final raw = meta[key];
      if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    }
    return null;
  }

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await _requireAuth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final response = await _requireAuth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': name.trim(), 'name': name.trim()},
      );
      final identities = response.user?.identities;
      // Supabase returns an obfuscated 200 user with empty identities when
      // email confirmation is on and the email is already registered.
      if (response.session == null &&
          response.user != null &&
          identities != null &&
          identities.isEmpty) {
        throw const LoginException(
          'user_already_exists',
          'This email is already registered. Sign in instead.',
        );
      }
      return response.session == null;
    } on AuthException catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<void> verifyEmailOtp({
    required String email,
    required String token,
  }) async {
    final auth = _requireAuth;
    try {
      final response = await auth.verifyOTP(
        email: email.trim(),
        token: token.trim(),
        type: OtpType.signup,
      );
      if (response.session == null && auth.currentSession == null) {
        throw const LoginException(
          'otp_failed',
          'Verification did not complete. Please try again.',
        );
      }
    } on AuthException catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<void> resendEmailOtp({required String email}) async {
    try {
      await _requireAuth.resend(type: OtpType.signup, email: email.trim());
    } on AuthException catch (e) {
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
      await google.initialize(serverClientId: SupabaseConfig.googleWebClientId);
      _googleReady = true;
    }
    final account = await google.authenticate();
    return account.authentication.idToken;
  }

  @override
  Future<bool> signInWithGoogle() async {
    final auth = _requireAuth;
    String? idToken;
    try {
      idToken = await _obtainNativeGoogleIdToken();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      // Credential Manager fails locally when Android OAuth SHA-1 or Play
      // Services is not configured; fall back to Supabase browser OAuth PKCE.
      return _runGoogleOAuthFallback(auth);
    }
    if (idToken == null) {
      return _runGoogleOAuthFallback(auth);
    }
    try {
      await auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
    } on AuthException catch (e) {
      throw _friendly(e);
    }
    return true;
  }

  Future<bool> _runGoogleOAuthFallback(GoTrueClient auth) {
    if (_oauthFallbackOverride != null) {
      return _oauthFallbackOverride(auth);
    }
    return _signInWithGoogleOAuth(auth);
  }

  /// Opens Supabase Google OAuth in the browser and waits for SupabaseAuth's
  /// deep-link handler (`com.edutrack.app://login-callback`) to finish PKCE.
  Future<bool> _signInWithGoogleOAuth(GoTrueClient auth) async {
    final completer = Completer<bool>();
    StreamSubscription<AuthState>? sub;
    Timer? overallTimer;
    Timer? resumeTimer;
    _ResumeObserver? observer;
    var leftForeground = false;

    void finishOk(bool signedIn) {
      if (!completer.isCompleted) completer.complete(signedIn);
    }

    void finishError(Object error) {
      if (completer.isCompleted) return;
      if (error is LoginException) {
        completer.completeError(error);
      } else if (error is AuthException) {
        completer.completeError(_friendly(error));
      } else {
        completer.completeError(
          const LoginException(
            'google-oauth-failed',
            'Google sign-in could not be completed. Please try again.',
          ),
        );
      }
    }

    sub = auth.onAuthStateChange.listen((state) {
      if (state.session != null || auth.currentSession != null) {
        finishOk(true);
      }
    }, onError: (Object error, StackTrace _) => finishError(error));

    WidgetsBinding? binding;
    try {
      binding = WidgetsBinding.instance;
    } catch (_) {
      binding = null;
    }

    if (binding != null) {
      observer = _ResumeObserver(
        onStateChanged: (state) {
          if (state == AppLifecycleState.paused ||
              state == AppLifecycleState.hidden) {
            leftForeground = true;
            resumeTimer?.cancel();
            return;
          }
          if (state == AppLifecycleState.resumed && leftForeground) {
            resumeTimer?.cancel();
            // Give AppLinks + getSessionFromUrl time to exchange the PKCE code.
            resumeTimer = Timer(const Duration(seconds: 6), () {
              finishOk(auth.currentSession != null);
            });
          }
        },
      );
      binding.addObserver(observer);
    }

    overallTimer = Timer(const Duration(minutes: 3), () => finishOk(false));

    try {
      final launched = await auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: SupabaseConfig.oauthRedirectUrl,
        queryParams: const {'prompt': 'select_account'},
      );
      if (!launched) {
        throw const LoginException(
          'google-browser-unavailable',
          'Could not open the browser for Google sign-in.',
        );
      }
      return await completer.future;
    } on AuthException catch (e) {
      throw _friendly(e);
    } finally {
      await sub.cancel();
      overallTimer.cancel();
      resumeTimer?.cancel();
      if (observer != null) {
        binding?.removeObserver(observer);
      }
    }
  }

  @override
  Future<String?> idToken() async {
    final auth = _authOrNull;
    if (auth == null) return null;
    final session = auth.currentSession;
    if (session == null) return null;
    if (!session.isExpired) return session.accessToken;
    try {
      final fresh = await auth.getSession();
      return fresh?.accessToken ?? session.accessToken;
    } on AuthRetryableFetchException {
      // Offline / transient fetch failure: keep the cached token so API calls
      // fail cleanly as NetworkException instead of logging the user out.
      return session.accessToken;
    } on AuthException catch (e) {
      if (_isNetworkError(e)) return session.accessToken;
      // Disabled / deleted login, or expired/revoked refresh token.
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
    final auth = _requireAuth;
    final user = auth.currentUser;
    if (user == null || user.email == null) {
      throw const LoginException('no-user', 'Please log in again.');
    }
    final providers = user.appMetadata['providers'];
    final hasEmailProvider =
        (user.identities?.any((i) => i.provider == 'email') ?? false) ||
        user.appMetadata['provider'] == 'email' ||
        (providers is List && providers.contains('email'));
    if (!hasEmailProvider) {
      throw const LoginException(
        'no-password',
        'You log in with Google, so there is no EduTrack password to change.',
      );
    }
    try {
      await auth.signInWithPassword(email: user.email!, password: current);
      await auth.updateUser(UserAttributes(password: next));
    } on AuthException catch (e) {
      final f = _friendly(e);
      throw f.maybeOldAccount
          ? LoginException(f.code, 'Current password is wrong.')
          : f;
    }
  }

  static bool _isNetworkError(AuthException e) {
    if (e is AuthRetryableFetchException) return true;
    final msg = e.message.toLowerCase();
    return msg.contains('socketexception') ||
        msg.contains('failed host lookup') ||
        msg.contains('connection refused') ||
        msg.contains('clientexception') ||
        msg.contains('network');
  }

  static LoginException _friendly(AuthException e) {
    if (_isNetworkError(e)) {
      return const LoginException(
        'network-request-failed',
        'No internet connection. Please check it and try again.',
      );
    }
    final msg = e.message;
    final lower = msg.toLowerCase();
    var code = (e.code ?? '').trim();
    if (code.isEmpty) {
      if (lower.contains('invalid login credentials') ||
          lower.contains('invalid_grant')) {
        code = 'invalid_credentials';
      } else if (lower.contains('email not confirmed')) {
        code = 'email_not_confirmed';
      } else if (lower.contains('already registered') ||
          lower.contains('user already exists')) {
        code = 'user_already_exists';
      } else if (lower.contains('password should be at least') ||
          lower.contains('weak password')) {
        code = 'weak_password';
      } else if (lower.contains('user not found')) {
        code = 'user_not_found';
      } else if (lower.contains('banned')) {
        code = 'user_banned';
      } else if (lower.contains('provider is not enabled') ||
          lower.contains('unsupported provider')) {
        code = 'provider_disabled';
      } else if (lower.contains('token has expired') ||
          (lower.contains('otp') && lower.contains('expired')) ||
          (lower.contains('token') && lower.contains('invalid'))) {
        code = 'otp_expired';
      } else if (e.statusCode == '429') {
        code = 'over_request_rate_limit';
      } else {
        code = e.statusCode ?? 'auth_error';
      }
    }

    final friendly = switch (code) {
      'invalid_credentials' ||
      'invalid_grant' ||
      'user_not_found' => 'Wrong email or password.',
      'email_not_confirmed' => 'Please verify your email using the OTP code or confirmation link before signing in.',
      'otp_expired' => 'That OTP code is invalid or has expired. Check the code or request a new one.',
      'otp_disabled' =>
        'Email OTP verification is turned off in Supabase Auth settings.',
      'user_already_exists' ||
      'email_exists' => 'This email is already registered. Sign in instead.',
      'email_provider_disabled' || 'provider_disabled' || 'signup_disabled' =>
        'This login method is turned off in Supabase Auth. '
            'Ask the admin to turn it on in the Supabase dashboard.',
      'user_banned' => 'Your access is disabled. Please contact the admin.',
      'over_request_rate_limit' || 'over_email_send_rate_limit' =>
        'Too many tries. Please wait a few minutes and try again.',
      'weak_password' => 'Password must be at least 6 characters.',
      'same_password' => 'Choose a different new password.',
      'session_expired' ||
      'session_not_found' ||
      'session_missing' ||
      'bad_jwt' ||
      'reauthentication_needed' => 'Session expired. Please log in again.',
      'bad_oauth_callback' ||
      'bad_oauth_state' ||
      'oauth_provider_not_supported' => 'Google login setup is incomplete in Supabase (check Google Client ID/Secret and Redirect URL).',
      'validation_failed' when lower.contains('email') =>
        'Enter a valid email.',
      _ => msg.isNotEmpty ? msg : 'Login failed ($code).',
    };
    return LoginException(code, friendly);
  }
}

class _ResumeObserver with WidgetsBindingObserver {
  _ResumeObserver({required this.onStateChanged});

  final void Function(AppLifecycleState state) onStateChanged;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      onStateChanged(state);
}
