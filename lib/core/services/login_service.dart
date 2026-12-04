import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';

/// Email/password login. The app signs in with Supabase Auth, then sends the
/// access token to the EduTrack backend, which knows the role and department.
abstract class LoginService {
  /// True when a login is saved on this phone.
  bool get hasSession;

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

  static String _or(String value, String fallback) =>
      value.trim().isEmpty ? fallback : value.trim();
}

class SupabaseLoginService implements LoginService {
  SupabaseLoginService([GoTrueClient? auth]) : _authOverride = auth;

  final GoTrueClient? _authOverride;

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

  @override
  Future<bool> signInWithGoogle() async {
    final auth = _requireAuth;
    final google = GoogleSignIn.instance;
    final GoogleSignInAccount account;
    try {
      if (!_googleReady) {
        await google.initialize(
          serverClientId: SupabaseConfig.googleWebClientId,
        );
        _googleReady = true;
      }
      account = await google.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      final detail = (e.description ?? '').trim();
      final hint =
          e.code == GoogleSignInExceptionCode.providerConfigurationError ||
              e.code == GoogleSignInExceptionCode.clientConfigurationError
          ? 'Verify Google OAuth setup (Web Client ID and Android SHA-1 for com.edutrack.app).'
          : detail.isNotEmpty
          ? detail
          : 'Check the internet connection and try again.';
      throw LoginException(
        'google-${e.code.name}',
        'Google login failed (${e.code.name}): $hint',
      );
    }
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const LoginException(
        'google-no-token',
        'Google did not return a login token. Please try again.',
      );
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
      'email_not_confirmed' =>
        'Please verify your email address with the OTP code before signing in.',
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
      'validation_failed' when lower.contains('email') =>
        'Enter a valid email.',
      _ => msg.isNotEmpty ? msg : 'Login failed ($code).',
    };
    return LoginException(code, friendly);
  }
}
