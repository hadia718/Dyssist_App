import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'supabase_client.dart';

class AuthService {
  // ── Current session ──────────────────────────────────────────
  User? get currentUser => supabase.auth.currentUser;
  bool get isLoggedIn => currentUser != null;
  Stream<AuthState> get authStateChanges => supabase.auth.onAuthStateChange;

  /// Whether the current user's email has been confirmed
  bool get isEmailVerified =>
      currentUser?.emailConfirmedAt != null;

  // ── Email / Password ─────────────────────────────────────────
  Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    required String role,
  }) async {
    final safeRole = role == 'teacher' ? 'teacher' : 'parent';

    return await supabase.auth.signUp(
      email: email,
      password: password,
      data: {
        'full_name': fullName,
        'role': safeRole,
      },
      emailRedirectTo: _redirectUrl,
    );
  }

  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) async {
    return await supabase.auth.signInWithPassword(
      email: email,
      password: password,
    );
  }

  // ── Password Reset ───────────────────────────────────────────
  /// Sends a password-reset email to [email].
  /// The email contains a link that, when clicked, sets the session
  /// to a PASSWORD_RECOVERY state.
  Future<void> resetPassword(String email) async {
    await supabase.auth.resetPasswordForEmail(
      email,
      redirectTo: _resetRedirectUrl,
    );
  }

  /// Updates the current user's password after a reset-link click.
  /// Must only be called while the session is in PASSWORD_RECOVERY state.
  Future<void> updatePassword(String newPassword) async {
    await supabase.auth.updateUser(
      UserAttributes(password: newPassword),
    );
  }

  // ── Email Verification ───────────────────────────────────────
  /// Resends the confirmation/verification email.
  Future<void> resendVerificationEmail(String email) async {
    await supabase.auth.resend(
      type: OtpType.signup,
      email: email,
      emailRedirectTo: _redirectUrl,
    );
  }

  /// Refresh the session AND re-fetch the user from the server so that
  /// [isEmailVerified] reflects the actual confirmed state (not a stale cache).
  Future<void> refreshSession() async {
    try {
      await supabase.auth.refreshSession();
    } catch (_) {
      // refreshSession may throw if session is expired; that's ok, fall through
    }
    // getUser() makes a live API call and updates supabase.auth.currentUser
    // with the latest emailConfirmedAt from the server.
    await supabase.auth.getUser();
  }

  // ── Child profile check ──────────────────────────────────────
  Future<bool> hasChildProfile() async {
    if (currentUser == null) return false;
    final data = await supabase
        .from('children')
        .select('id')
        .eq('parent_id', currentUser!.id)
        .maybeSingle();
    return data != null;
  }

  // ── Google SSO ───────────────────────────────────────────────
  Future<AuthResponse?> signInWithGoogle() async {
    // The Web Client ID is required to obtain an idToken on Android.
    // Set GOOGLE_WEB_CLIENT_ID in your assets/.env file.
    final webClientId = dotenv.env['GOOGLE_WEB_CLIENT_ID'] ?? '';

    final GoogleSignIn googleSignIn = GoogleSignIn(
      serverClientId: webClientId.isNotEmpty ? webClientId : null,
    );

    final googleUser = await googleSignIn.signIn();
    if (googleUser == null) return null; // user cancelled

    final googleAuth = await googleUser.authentication;
    if (googleAuth.accessToken == null || googleAuth.idToken == null) {
      throw Exception('Google sign-in failed — missing tokens. '
          'Make sure GOOGLE_WEB_CLIENT_ID is set in your .env file.');
    }

    return await supabase.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: googleAuth.idToken!,
      accessToken: googleAuth.accessToken!,
    );
  }

  // ── Profile helpers ───────────────────────────────────────────
  Future<bool> isProfileComplete() async {
    if (currentUser == null) return false;
    final data = await supabase
        .from('profiles')
        .select('full_name, role')
        .eq('id', currentUser!.id)
        .maybeSingle();
    return data != null &&
        (data['full_name'] as String?)?.isNotEmpty == true &&
        data['role'] != null;
  }

  Future<void> updateProfile({
    required String fullName,
    required String role,
  }) async {
    await supabase.from('profiles').upsert({
      'id': currentUser!.id,
      'full_name': fullName,
      'role': role,
    });
  }

  Future<Map<String, dynamic>?> getProfile() async {
    if (currentUser == null) return null;
    return await supabase
        .from('profiles')
        .select()
        .eq('id', currentUser!.id)
        .maybeSingle();
  }

  // ── Teacher onboarding ───────────────────────────────────
  /// Returns true if the teacher has completed onboarding
  /// (school_name, class_name filled and onboarding_complete = true).
  Future<bool> hasTeacherOnboarded() async {
    if (currentUser == null) return false;
    final data = await supabase
        .from('profiles')
        .select('onboarding_complete')
        .eq('id', currentUser!.id)
        .maybeSingle();
    return data?['onboarding_complete'] == true;
  }

  /// Saves teacher-specific profile fields and marks onboarding complete.
  Future<void> saveTeacherProfile({
    required String schoolName,
    required List<String> gradesTaught,
    String? className,           // optional — teacher can set this later
  }) async {
    // Use update (not upsert) — the profile row already exists from sign-up.
    // upsert without all NOT NULL columns would cause a null-role DB error.
    await supabase.from('profiles').update({
      'school_name': schoolName,
      'grades_taught': gradesTaught,
      if (className != null && className.isNotEmpty) 'class_name': className,
      'onboarding_complete': true,
    }).eq('id', currentUser!.id);
  }

  // ── Sign out ─────────────────────────────────────────────────
  Future<void> signOut() async {
    try {
      await GoogleSignIn().signOut();
    } catch (_) {
      // Google sign-out can throw on web (no client ID set) or when the
      // user never used Google. It must not block the real sign-out.
    }
    await supabase.auth.signOut();
  }

  // ── Helpers ──────────────────────────────────────────────────
  /// Redirect URL for password reset / email verify callbacks.
  ///
  /// For EMAIL VERIFICATION:
  ///   Points to a hosted static page (email-verified.html) that shows
  ///   "Email Verified!" to laptop users. The app detects verification
  ///   automatically via polling — no deep link needed.
  ///
  /// For PASSWORD RESET:
  ///   Still uses the deep link scheme so Android opens the app directly.
  ///   The ResetPasswordScreen also handles it via auth state listener.
  ///
  /// HOST THE FILE: Upload web_redirect/email-verified.html to GitHub Pages,
  /// Netlify, or any static host. Then set EMAIL_REDIRECT_URL in assets/.env.
  /// Example: https://yourusername.github.io/dyssist/email-verified.html
  /// Redirect URL used ONLY for password-reset emails.
  ///
  /// Must NOT be the email-verified page, otherwise the reset link shows
  /// "Email Verified!" and the user never gets to set a new password.
  /// Set PASSWORD_RESET_REDIRECT_URL in assets/.env to the hosted
  /// reset-password.html page (works on any device, no deep link needed).
  /// If it is empty we fall back to the app deep link (mobile only).
  String get _resetRedirectUrl {
    final hosted = dotenv.env['PASSWORD_RESET_REDIRECT_URL'] ?? '';
    return hosted.isNotEmpty ? hosted : 'com.example.dyssistapp://login-callback';
  }

  String get _redirectUrl {
    // Use hosted page URL from .env if set, otherwise fall back to deep link
    final hostedUrl = dotenv.env['EMAIL_REDIRECT_URL'] ?? '';
    return hostedUrl.isNotEmpty
        ? hostedUrl
        : 'com.example.dyssistapp://login-callback';
  }
}

final authService = AuthService();
// NOTE: append above the closing brace — this is appended for reference,
// actual insertion done via sed below