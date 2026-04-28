import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_router.dart';
import 'theme/app_theme.dart';
import 'services/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: 'assets/.env');

  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL']!,
    anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
    ),
  );

  runApp(const DyssistApp());
}

class DyssistApp extends StatefulWidget {
  const DyssistApp({super.key});

  @override
  State<DyssistApp> createState() => _DyssistAppState();
}

class _DyssistAppState extends State<DyssistApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final StreamSubscription<AuthState> _authSubscription;

  @override
  void initState() {
    super.initState();
    _authSubscription = _listenToAuthStateChanges();
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }

  StreamSubscription<AuthState> _listenToAuthStateChanges() {
    return Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final event = data.event;

      // ── Password reset deep link ──────────────────────────────
      if (event == AuthChangeEvent.passwordRecovery) {
        Future.delayed(const Duration(milliseconds: 500), () {
          _showPasswordResetDialog();
        });
        return;
      }

      // ── Signed in ────────────────────────────────────────────
      if (event == AuthChangeEvent.signedIn &&
          data.session?.user.emailConfirmedAt != null) {
        Future.delayed(const Duration(milliseconds: 300), () {
          final user = data.session!.user;
          final role =
              user.userMetadata?['role'] as String? ?? 'parent';
          final navigator = _navigatorKey.currentState;
          if (navigator == null) return;

          switch (role) {
            case 'teacher':
              navigator.pushNamedAndRemoveUntil(
                  AppRoutes.teacherOnboarding, (r) => false);
              break;
            case 'admin':
              navigator.pushNamedAndRemoveUntil(
                  AppRoutes.adminDashboard, (r) => false);
              break;
            default:
              // Check if this parent already has a child profile.
              // New parents → setup screen. Returning parents → profile selector.
              _routeParentAfterLogin(navigator, user.id);
          }
        });
      }
    });
  }

  Future<void> _routeParentAfterLogin(
      NavigatorState navigator, String userId) async {
    try {
      final existing = await Supabase.instance.client
          .from('children')
          .select('id')
          .eq('parent_id', userId)
          .maybeSingle();

      final destination = existing != null
          ? AppRoutes.returningUser   // profile already set up
          : AppRoutes.childProfileSetup; // first-time setup

      navigator.pushNamedAndRemoveUntil(destination, (r) => false);
    } catch (_) {
      // On error, fall back to returning user (safer than setup loop)
      navigator.pushNamedAndRemoveUntil(AppRoutes.returningUser, (r) => false);
    }
  }

  void _showPasswordResetDialog() {
    final context = _navigatorKey.currentContext;
    if (context == null) return;

    final passwordController = TextEditingController();
    final confirmController = TextEditingController();
    String? errorText;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: const Row(
                children: [
                  Icon(Icons.lock_reset_rounded,
                      color: Color(0xFF6366F1), size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text('Set New Password',
                        style: TextStyle(
                            fontFamily: 'Nunito',
                            fontWeight: FontWeight.w700,
                            fontSize: 20)),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Enter your new password below.',
                    style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 14,
                        color: Color(0xFF6B7280)),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'New Password',
                      hintText: 'Min 6 characters',
                      prefixIcon: const Icon(Icons.lock_outline, size: 20),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: confirmController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'Confirm Password',
                      prefixIcon: const Icon(Icons.lock_outline, size: 20),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 12),
                    Text(errorText!,
                        style: const TextStyle(
                            color: Color(0xFFDC2626), fontSize: 13)),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final password = passwordController.text.trim();
                    final confirm = confirmController.text.trim();

                    if (password.length < 6) {
                      setDialogState(() => errorText =
                      'Password must be at least 6 characters.');
                      return;
                    }
                    if (password != confirm) {
                      setDialogState(
                              () => errorText = 'Passwords do not match.');
                      return;
                    }

                    try {
                      await authService.updatePassword(password);
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'Password updated successfully! You can now log in.'),
                            backgroundColor: Color(0xFF10B981),
                          ),
                        );
                        _navigatorKey.currentState?.pushNamedAndRemoveUntil(
                          AppRoutes.masterEntry,
                              (route) => false,
                        );
                      }
                    } catch (e) {
                      setDialogState(() =>
                      errorText = 'Failed to update password. Try again.');
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Update Password',
                      style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Dyssist',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.light,
      initialRoute: AppRoutes.ftue,
      onGenerateRoute: AppRouter.generateRoute,
    );
  }
}