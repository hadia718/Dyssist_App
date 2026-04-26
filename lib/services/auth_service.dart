import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'supabase_client.dart';

class AuthService {
  // ── Current session ──────────────────────────────────────────
  User? get currentUser => supabase.auth.currentUser;
  bool get isLoggedIn => currentUser != null;
  Stream<AuthState> get authStateChanges => supabase.auth.onAuthStateChange;

  // ── Email / Password ─────────────────────────────────────────
  Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    required String role,
  }) async {
    return await supabase.auth.signUp(
      email: email,
      password: password,
      data: {'full_name': fullName, 'role': role},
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
    final GoogleSignIn googleSignIn = GoogleSignIn(
      // We'll add credentials here after Google Cloud Console setup
      // For now email/password auth is fully working
    );


    final googleUser = await googleSignIn.signIn();
    if (googleUser == null) return null; // user cancelled

    final googleAuth = await googleUser.authentication;
    if (googleAuth.accessToken == null || googleAuth.idToken == null) {
      throw Exception('Google sign in failed — missing tokens');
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

  // ── Sign out ─────────────────────────────────────────────────
  Future<void> signOut() async {
    await GoogleSignIn().signOut();
    await supabase.auth.signOut();
  }
}

final authService = AuthService();