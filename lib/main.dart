import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import 'app_router.dart';
import 'theme/app_theme.dart';
import 'providers/font_provider.dart';
import 'providers/accessibility_provider.dart';
import 'providers/companion_controller.dart';
import 'services/child_service.dart';
import 'widgets/companion/companion_overlay.dart';
import 'widgets/companion/companion_route_observer.dart';


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: 'assets/.env');

  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL']!,
    anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
    authOptions: const FlutterAuthClientOptions(
      // Using implicit flow because PKCE tokens are one-time-use — email
      // scanners (Gmail, etc.) prefetch the Supabase verify URL and consume
      // the PKCE token before the user ever taps it, causing "otp_expired".
      authFlowType: AuthFlowType.implicit,
    ),
  );

  final initialRoute = await _getInitialRoute();

  final accessibility = AccessibilityProvider.instance;
  final userId = Supabase.instance.client.auth.currentUser?.id;
  if (userId != null) await accessibility.loadAdult(userId);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => FontProvider()),
        ChangeNotifierProvider.value(value: accessibility),
        ChangeNotifierProvider(create: (_) => CompanionController()),
      ],
      child: MyApp(initialRoute: initialRoute),
    ),
  );
}

Future<String> _getInitialRoute() async {
  final supabase = Supabase.instance.client;
  final user = supabase.auth.currentUser;

  if (user == null) {
    return AppRoutes.ftue;
  }

  try {
    final profile = await supabase
        .from('profiles')
        .select('role')
        .eq('id', user.id)
        .maybeSingle();

    final role = profile?['role'] as String?;

    switch (role) {
      case 'admin':
        return AppRoutes.adminDashboard;

      case 'teacher':
        return AppRoutes.teacherDashboard;

      case 'parent':
        final child = await supabase
            .from('children')
            .select('id')
            .eq('parent_id', user.id)
            .maybeSingle();

        return child != null
            ? AppRoutes.returningUser
            : AppRoutes.childProfileSetup;

      default:
        return AppRoutes.ftue;
    }
  } catch (_) {
    return AppRoutes.ftue;
  }
}

class MyApp extends StatelessWidget {
  final String initialRoute;

  const MyApp({
    super.key,
    required this.initialRoute,
  });

  @override
  Widget build(BuildContext context) {
    return DyssistApp(initialRoute: initialRoute);
  }
}

// TEAMMATE'S CODE: Made DyssistApp Stateful to handle auth/link streams
class DyssistApp extends StatefulWidget {
  final String initialRoute;

  const DyssistApp({
    super.key,
    required this.initialRoute,
  });

  @override
  State<DyssistApp> createState() => _DyssistAppState();
}

class _DyssistAppState extends State<DyssistApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final StreamSubscription<AuthState> _authSubscription;
  late final AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;

  bool _handlingDeepLink = false;
  AppColorTheme? _lastTheme;

  static void _rebuildAll(Element el) {
    el.markNeedsBuild();
    el.visitChildren(_rebuildAll);
  }

  @override
  void initState() {
    super.initState();
    _authSubscription = _listenToAuthStateChanges();
    _initDeepLinks();
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    _linkSubscription?.cancel();
    super.dispose();
  }

  // ── Deep link handler ─────────────────────────────────────────

  void _initDeepLinks() {
    _appLinks = AppLinks();

    _appLinks.getInitialLink().then((uri) {
      if (uri != null) _handleIncomingLink(uri);
    });

    _linkSubscription = _appLinks.uriLinkStream.listen(
      _handleIncomingLink,
      onError: (_) {},
    );
  }

  Future<void> _handleIncomingLink(Uri uri) async {
    _handlingDeepLink = true;
    try {
      await Supabase.instance.client.auth.getSessionFromUrl(uri);
    } catch (_) {
      _handlingDeepLink = false;
    }
  }

  // ── Auth state listener ───────────────────────────────────────

  StreamSubscription<AuthState> _listenToAuthStateChanges() {
    return Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final event = data.event;
      final navigator = _navigatorKey.currentState;
      if (navigator == null) return;

      // Password reset link tapped
      if (event == AuthChangeEvent.passwordRecovery) {
        _handlingDeepLink = false;
        Future.delayed(const Duration(milliseconds: 300), () {
          navigator.pushNamedAndRemoveUntil(
            AppRoutes.resetPassword,
                (r) => false,
          );
        });
        return;
      }

      // Email verification link tapped
      if (event == AuthChangeEvent.signedIn && _handlingDeepLink) {
        _handlingDeepLink = false;
        final user = data.session?.user;
        if (user == null) return;

        if (user.emailConfirmedAt == null) return;

        final role = user.userMetadata?['role'] as String? ?? 'parent';
        Future.delayed(const Duration(milliseconds: 300), () {
          switch (role) {
            case 'teacher':
              navigator.pushNamedAndRemoveUntil(
                  AppRoutes.teacherDashboard, (r) => false);
              break;
            case 'admin':
              navigator.pushNamedAndRemoveUntil(
                  AppRoutes.adminDashboard, (r) => false);
              break;
            default: // parent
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

      // ADD THIS: tell the companion who the current child is.
      if (existing != null && mounted) {
        context.read<CompanionController>().setChildId(existing['id'] as String);
      }

      final destination = existing != null
          ? AppRoutes.returningUser
          : AppRoutes.childProfileSetup;

      navigator.pushNamedAndRemoveUntil(destination, (r) => false);
    } catch (_) {
      navigator.pushNamedAndRemoveUntil(AppRoutes.returningUser, (r) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Child or adult display preferences, whichever applies right now.
    final prefs = context.watch<AccessibilityProvider>().active;
    final fontFamily = prefs.fontFamily;

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Dyssist',
      debugShowCheckedModeBanner: false,
      // Colour themes only change screens that use Theme colours; screens
      // with their own fixed colours keep them.
      theme: switch (prefs.theme) {
        AppColorTheme.light => AppTheme.getLight(fontFamily: fontFamily),
        AppColorTheme.dark => AppTheme.getDark(fontFamily: fontFamily),
        AppColorTheme.pastel => AppTheme.getPastel(fontFamily: fontFamily),
        AppColorTheme.highContrast =>
          AppTheme.getHighContrast(fontFamily: fontFamily),
      },
      themeMode: ThemeMode.light,
      builder: (context, child) {
        // Screens read their colours from ThemedColors while building, so
        // when the colour theme changes every screen is rebuilt once.
        if (_lastTheme != prefs.theme) {
          final first = _lastTheme == null;
          _lastTheme = prefs.theme;
          if (!first) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final root = _navigatorKey.currentContext;
              if (root is Element) _rebuildAll(root);
            });
          }
        }
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(prefs.textScale),
          ),
          child: Stack(
            children: [
              child ?? const SizedBox.shrink(),
              Overlay(
                initialEntries: [
                  OverlayEntry(
                    builder: (context) => const Material(
                      type: MaterialType.transparency,
                      child: CompanionOverlay(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
      initialRoute: widget.initialRoute,
      onGenerateRoute: AppRouter.generateRoute,
      navigatorObservers: [CompanionRouteObserver()],
    );
  }
}