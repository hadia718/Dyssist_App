import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app_router.dart';
import '../../services/supabase_client.dart';

class EmailVerificationScreen extends StatefulWidget {
  final String email;
  final String role;
  final String? password; // used for polling — sign in gives fresh server state

  const EmailVerificationScreen({
    super.key,
    required this.email,
    required this.role,
    this.password,
  });

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen>
    with SingleTickerProviderStateMixin {
  bool _isResending = false;
  int _resendCooldown = 0;
  Timer? _cooldownTimer;
  Timer? _pollTimer;
  bool _hasNavigated = false;

  late AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();

    // Poll every 2 seconds — silently checks if the email link has been clicked
    // (on phone OR laptop). As soon as verified, auto-navigates.
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _pollVerification();
    });
  }

  @override
  void dispose() {
    _animController.dispose();
    _cooldownTimer?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  /// Called by the poll timer every 2 seconds.
  /// Signs in fresh every poll — signInWithPassword throws if email is not
  /// yet confirmed (on Supabase "confirm email" mode), and succeeds once it is.
  Future<void> _pollVerification() async {
    if (_hasNavigated || !mounted) return;

    try {
      if (widget.password != null && widget.password!.isNotEmpty) {
        // Most reliable method: attempt a fresh sign-in.
        // Supabase returns error "Email not confirmed" until the link is clicked.
        // Once clicked, sign-in succeeds — emailConfirmedAt will be set.
        final response = await supabase.auth.signInWithPassword(
          email: widget.email,
          password: widget.password!,
        );
        final user = response.user;
        if (user != null && user.emailConfirmedAt != null && mounted && !_hasNavigated) {
          _hasNavigated = true;
          _pollTimer?.cancel();
          _navigateAfterVerification();
        }
      } else {
        // Fallback if no password available: try refreshSession + getUser
        try { await supabase.auth.refreshSession(); } catch (_) {}
        final response = await supabase.auth.getUser();
        final user = response.user;
        if (user != null && user.emailConfirmedAt != null && mounted && !_hasNavigated) {
          _hasNavigated = true;
          _pollTimer?.cancel();
          _navigateAfterVerification();
        }
      }
    } catch (_) {
      // "Email not confirmed" error or network error — keep polling silently
    }
  }

  void _navigateAfterVerification() {
    if (!mounted) return;
    switch (widget.role) {
      case 'parent':
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.childProfileSetup, (r) => false);
        break;
      case 'teacher':
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.teacherOnboarding, (r) => false);
        break;
      case 'admin':
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.adminDashboard, (r) => false);
        break;
      default:
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.childProfileSetup, (r) => false);
    }
  }

  Future<void> _handleResend() async {
    if (_resendCooldown > 0 || _isResending) return;

    setState(() => _isResending = true);

    try {
      await supabase.auth.resend(
        type: OtpType.signup,
        email: widget.email,
      );
      if (mounted) {
        setState(() {
          _isResending = false;
          _resendCooldown = 60;
        });
        _startCooldownTimer();
      }
    } catch (e) {
      if (mounted) setState(() => _isResending = false);
    }
  }

  void _startCooldownTimer() {
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendCooldown <= 1) {
        timer.cancel();
        if (mounted) setState(() => _resendCooldown = 0);
      } else {
        if (mounted) setState(() => _resendCooldown--);
      }
    });
  }

  Future<void> _handleBackToLogin() async {
    await supabase.auth.signOut();
    if (mounted) {
      Navigator.pushNamedAndRemoveUntil(
          context, AppRoutes.masterEntry, (r) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      body: SafeArea(
        child: Column(
          children: [
            // ── Top bar ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _handleBackToLogin,
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      size: 14, color: Color(0xFF6B7280)),
                  label: const Text(
                    'Back to Login',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                ),
              ),
            ),

            // ── Content ────────────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: AnimatedBuilder(
                  animation: _animController,
                  builder: (context, child) => Opacity(
                    opacity: _animController.value,
                    child: Transform.translate(
                      offset: Offset(0, 24 * (1 - _animController.value)),
                      child: child,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 32),

                      // ── Animated envelope icon ─────────────────
                      Center(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0.8, end: 1.0),
                          duration: const Duration(milliseconds: 800),
                          curve: Curves.elasticOut,
                          builder: (context, scale, child) =>
                              Transform.scale(scale: scale, child: child),
                          child: Container(
                            width: 96,
                            height: 96,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEEF2FF),
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                  color: const Color(0xFFE0E7FF), width: 1.5),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x204F46E5),
                                  blurRadius: 20,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.mark_email_unread_outlined,
                              color: Color(0xFF4F46E5),
                              size: 44,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 28),

                      // ── Heading ────────────────────────────────
                      const Text(
                        'Check your inbox',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF111827),
                          letterSpacing: -0.3,
                        ),
                      ),

                      const SizedBox(height: 10),

                      // ── Subtext ────────────────────────────────
                      RichText(
                        textAlign: TextAlign.center,
                        text: TextSpan(
                          style: const TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 14,
                            color: Color(0xFF6B7280),
                            height: 1.6,
                          ),
                          children: [
                            const TextSpan(text: 'We sent a verification link to\n'),
                            TextSpan(
                              text: widget.email,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF4F46E5),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 32),

                      // ── Waiting indicator ──────────────────────
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F9FF),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFBAE6FD)),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: Color(0xFF0EA5E9),
                                strokeWidth: 2.5,
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Waiting for verification…',
                                    style: TextStyle(
                                      fontFamily: 'Nunito',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF0369A1),
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Click the link in your email — on your phone or laptop. This screen will automatically proceed.',
                                    style: TextStyle(
                                      fontFamily: 'Nunito',
                                      fontSize: 12,
                                      color: Color(0xFF0369A1),
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // ── Spam hint ──────────────────────────────
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border:
                          Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded,
                                color: Color(0xFFB45309), size: 16),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                "Can't find the email? Check your spam or junk folder.",
                                style: TextStyle(
                                  fontFamily: 'Nunito',
                                  fontSize: 13,
                                  color: Color(0xFF92400E),
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ── Resend button ──────────────────────────
                      SizedBox(
                        height: 52,
                        child: OutlinedButton(
                          onPressed:
                          (_resendCooldown > 0 || _isResending)
                              ? null
                              : _handleResend,
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: _resendCooldown > 0
                                  ? const Color(0xFFE5E7EB)
                                  : const Color(0xFF4F46E5),
                              width: 1.5,
                            ),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          child: _isResending
                              ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                  color: Color(0xFF4F46E5),
                                  strokeWidth: 2))
                              : Text(
                            _resendCooldown > 0
                                ? 'Resend in ${_resendCooldown}s'
                                : 'Resend Verification Email',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: _resendCooldown > 0
                                  ? const Color(0xFF9CA3AF)
                                  : const Color(0xFF4F46E5),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}