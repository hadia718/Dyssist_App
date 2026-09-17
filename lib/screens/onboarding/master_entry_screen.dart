import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:dyssist/app_router.dart';
import 'package:dyssist/theme/app_theme.dart';
import 'package:dyssist/screens/onboarding/parent_onboarding_screen.dart';

// ============================================================
//  MasterEntryScreen — Role Selection Screen
// ============================================================

class MasterEntryScreen extends StatelessWidget {
  const MasterEntryScreen({super.key});

  static const List<Map<String, dynamic>> _roles = [
    {
      'id': 'parent',
      'title': 'I am a Parent',
      'subtitle': 'Support your child\'s journey',
      'icon': LucideIcons.users,
      'accentColor': Color(0xFF10B981),
      'accentBg': Color(0xFFD1FAE5),
    },
    {
      'id': 'teacher',
      'title': 'I am a Teacher',
      'subtitle': 'Track classroom progress',
      'icon': LucideIcons.graduationCap,
      'accentColor': Color(0xFFF59E0B),
      'accentBg': Color(0xFFFEF3C7),
    },
    {
      'id': 'admin',
      'title': 'I am a School Admin',
      'subtitle': 'Manage the platform',
      'icon': LucideIcons.school,
      'accentColor': Color(0xFF3B82F6),
      'accentBg': Color(0xFFDBEAFE),
    },
  ];

  // ── Full navigation flow from App.tsx ──────────────────────
  void _onRoleSelect(BuildContext context, String role, {bool forceSignUp = true}) {
    // MasterEntryScreen is now sign-up only.
    // Login no longer routes through here — it goes directly via AuthScreen.
    Navigator.pushNamed(
      context,
      AppRoutes.auth,
      arguments: {
        'role': role,
        'isSignUp': forceSignUp,
        'onAuthenticate': (bool isSignUp, Map<String, dynamic>? data) {
          _handleSignUp(context, role, data);
        },
      },
    );
  }

  // ── SIGN UP flow ───────────────────────────────────────────
  void _handleSignUp(BuildContext context, String role, Map<String, dynamic>? data) {
    final isSSO = data?['isSSO'] == true;

    if (isSSO) {
      // SSO signup → collect name first
      Navigator.pushNamed(
        context,
        AppRoutes.ssoNameCollection,
        arguments: {
          'role': role,
          'onComplete': (String fullName) {
            final ssoData = {...?data, 'fullName': fullName};
            _continueAfterName(context, role, ssoData);
          },
        },
      );
    } else {
      // Email signup → skip name collection
      _continueAfterName(context, role, data);
    }
  }

  // ── After name is known, branch by role ───────────────────
  void _continueAfterName(BuildContext context, String role, Map<String, dynamic>? data) {
    switch (role) {
      case 'parent':
        _parentSignUpFlow(context, data);
        break;
      case 'teacher':
      // Email sign-up: data contains {email, password, fullName}.
      // Go to email verification first; once verified, the
      // EmailVerificationScreen will navigate to teacherOnboarding
      // automatically (role == 'teacher' branch already handles this).
        Navigator.pushNamed(
          context,
          AppRoutes.emailVerification,
          arguments: {
            'email': data?['email'] as String? ?? '',
            'role': 'teacher',
            'password': data?['password'] as String?,
          },
        );
        break;
      case 'admin':
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.adminDashboard, (_) => false);
        break;
    }
  }

  // ── Parent signup sub-flow ─────────────────────────────────
  void _parentSignUpFlow(BuildContext context, Map<String, dynamic>? data) {
    // Go straight to onboarding questions first.
    // PIN is offered at the END, after child profile is created.
    _goToParentOnboarding(context, data);
  }

  void _goToParentOnboarding(BuildContext context, Map<String, dynamic>? data) {
    Navigator.pushNamed(
      context,
      AppRoutes.parentOnboarding,
      arguments: {
        'registrationData': data,
        'onComplete': (ParentProfile profile) =>
            Navigator.pushNamed(
              context,
              AppRoutes.childProfileSetup,
              arguments: {
                'parentProfile': profile,
                'onComplete': () => _offerPinSetup(context),
              },
            ),
      },
    );
  }

  /// After child profile is done, optionally offer PIN setup before dashboard.
  void _offerPinSetup(BuildContext context) {
    Navigator.pushNamed(
      context,
      AppRoutes.secureParent,
      arguments: {
        'onSetPIN': () => Navigator.pushNamed(
          context,
          AppRoutes.setPin,
          arguments: {
            'onComplete': () => Navigator.pushNamedAndRemoveUntil(
                context, AppRoutes.returningUser, (_) => false),
          },
        ),
        'onSkip': () => Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.returningUser, (_) => false),
      },
    );
  }

  // ── LOGIN flow ─────────────────────────────────────────────
  void _handleLogin(BuildContext context, String role) {
    switch (role) {
      case 'parent':
        Navigator.pushNamed(
          context,
          AppRoutes.returningUser,
        );
        break;
      case 'teacher':
      // AuthScreen already called signInWithEmail and _navigateAfterLogin
      // will push teacherDashboard. Nothing extra to do here.
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.teacherDashboard, (_) => false);
        break;
      case 'admin':
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.adminDashboard, (_) => false);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Stack(
        children: [
          const _BackgroundBlobs(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
              child: Column(
                children: [
                  _buildHeader(),
                  const SizedBox(height: 40),
                  ..._roles.asMap().entries.map(
                        (e) => _buildRoleCard(context, e.value, e.key),
                  ),
                  const SizedBox(height: 32),
                  _buildFooter(context),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFA78BFA), Color(0xFF93C5FD)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(Icons.auto_stories, color: Colors.white, size: 36),
        )
            .animate()
            .scale(
          begin: const Offset(0.8, 0.8),
          duration: 500.ms,
          curve: Curves.elasticOut,
          delay: 100.ms,
        )
            .fadeIn(duration: 400.ms, delay: 100.ms),

        const SizedBox(height: 24),

        const Text(
          'Create an Account\nChoose your role to get started',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: Color(0xFF333333),
            height: 1.2,
          ),
        )
            .animate()
            .fadeIn(duration: 400.ms, delay: 200.ms)
            .slideY(begin: -0.2, duration: 400.ms, delay: 200.ms),
      ],
    );
  }

  Widget _buildRoleCard(BuildContext context, Map<String, dynamic> role, int index) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: _RoleCard(
        role: role,
        delay: Duration(milliseconds: 300 + index * 100),
        onTap: () => _onRoleSelect(context, role['id'] as String),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'Already Registered? ',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 14,
            color: Color(0xFF9CA3AF),
          ),
        ),
        GestureDetector(
          onTap: () => _onRoleSelect(context, 'parent', forceSignUp: false),
          child: const Text(
            'Log In',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.primary,
            ),
          ),
        ),
      ],
    ).animate().fadeIn(duration: 400.ms, delay: 800.ms);
  }
}

// ============================================================
//  _RoleCard
// ============================================================
class _RoleCard extends StatefulWidget {
  final Map<String, dynamic> role;
  final Duration delay;
  final VoidCallback onTap;

  const _RoleCard({
    required this.role,
    required this.delay,
    required this.onTap,
  });

  @override
  State<_RoleCard> createState() => _RoleCardState();
}

class _RoleCardState extends State<_RoleCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final accentColor = widget.role['accentColor'] as Color;
    final accentBg    = widget.role['accentBg'] as Color;

    return GestureDetector(
      onTapDown:  (_) => setState(() => _pressed = true),
      onTapUp:    (_) { setState(() => _pressed = false); widget.onTap(); },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: _pressed ? accentColor : Colors.transparent,
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: _pressed
                    ? accentColor.withAlpha(60)
                    : Colors.black.withAlpha(20),
                blurRadius: _pressed ? 24 : 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: accentBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(widget.role['icon'] as IconData,
                    color: accentColor, size: 32),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.role['title'] as String,
                      style: const TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF333333),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.role['subtitle'] as String,
                      style: const TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 14,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.arrowRight, color: accentColor, size: 24),
            ],
          ),
        ),
      ),
    )
        .animate()
        .fadeIn(duration: 400.ms, delay: widget.delay)
        .slideY(
      begin: 0.2,
      duration: 400.ms,
      delay: widget.delay,
      curve: Curves.easeOut,
    );
  }
}

// ============================================================
//  _BackgroundBlobs
// ============================================================
class _BackgroundBlobs extends StatefulWidget {
  const _BackgroundBlobs();

  @override
  State<_BackgroundBlobs> createState() => _BackgroundBlobsState();
}

class _BackgroundBlobsState extends State<_BackgroundBlobs>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) {
        final t = _controller.value;
        return Stack(
          children: [
            Positioned(
              top: -80 + (t * 20),
              left: -80 + (t * 30),
              child: _blob(384, const Color(0xFFA78BFA), 0.3),
            ),
            Positioned(
              top: MediaQuery.of(context).size.height * 0.33 + (t * 30),
              right: -128 - (t * 40),
              child: _blob(500, const Color(0xFFFBBF24), 0.2),
            ),
            Positioned(
              bottom: 40 - (t * 30),
              left: MediaQuery.of(context).size.width * 0.25 + (t * 20),
              child: _blob(320, const Color(0xFFEC4899), 0.15),
            ),
          ],
        );
      },
    );
  }

  Widget _blob(double size, Color color, double opacity) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withOpacity(opacity), Colors.transparent],
        ),
      ),
    );
  }
}