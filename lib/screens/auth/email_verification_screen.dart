import 'dart:async';
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../app_router.dart';
import '../../services/auth_service.dart';

class EmailVerificationScreen extends StatefulWidget {
  final String email;
  final String role;

  const EmailVerificationScreen({
    super.key,
    required this.email,
    required this.role,
  });

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen>
    with SingleTickerProviderStateMixin {
  bool _isChecking = false;
  bool _isResending = false;
  int _resendCooldown = 0;
  Timer? _cooldownTimer;
  String? _message;
  bool _isError = false;

  // ── FIX: guards to prevent false-positive auto-navigation ──
  bool _hasNavigated = false;

  late AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();

    // Poll every 5 seconds — but ONLY navigate after user has tapped the button
    // at least once, confirming intent. This prevents stale-session false triggers.

  }

  @override
  void dispose() {
    _animController.dispose();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkVerification({bool silent = false}) async {
    if (_isChecking || _hasNavigated) return;

    if (!silent) {
      setState(() {
        _isChecking = true;
        _message = null;
      });
    }

    try {
      await authService.refreshSession();
      final verified = authService.isEmailVerified;

      if (verified && mounted && !_hasNavigated) {
        _hasNavigated = true;
        _navigateAfterVerification();
      } else if (!silent && mounted) {
        // NOT verified — show clear error, do NOT set _userHasManuallyChecked
        setState(() {
          _isChecking = false;
          _message = 'Email not verified yet. Please click the link in your inbox first.';
          _isError = true;
        });
      }
    } catch (e) {
      if (!silent && mounted) {
        setState(() {
          _isChecking = false;
          _message = 'Could not check verification. Try again.';
          _isError = true;
        });
      }
    }

    if (!silent && mounted) setState(() => _isChecking = false);
  }

  void _navigateAfterVerification() {
    setState(() {
      _message = 'Email verified! Redirecting…';
      _isError = false;
    });

    Future.delayed(const Duration(milliseconds: 900), () {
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
    });
  }

  Future<void> _handleResend() async {
    if (_resendCooldown > 0 || _isResending) return;

    setState(() {
      _isResending = true;
      _message = null;
    });

    try {
      await authService.resendVerificationEmail(widget.email);
      if (mounted) {
        setState(() {
          _isResending = false;
          _resendCooldown = 60;
          _message = 'Verification email resent successfully.';
          _isError = false;
        });
        _startCooldownTimer();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isResending = false;
          _message = 'Failed to resend. Please try again.';
          _isError = true;
        });
      }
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
    await authService.signOut();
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
            // ── Top bar ──────────────────────────────────────────
            Padding(
              padding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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

            // ── Scrollable content ───────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: AnimatedBuilder(
                  animation: _animController,
                  builder: (context, child) => Opacity(
                    opacity: _animController.value,
                    child: Transform.translate(
                      offset:
                      Offset(0, 24 * (1 - _animController.value)),
                      child: child,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 24),

                      // ── Icon ──────────────────────────────────
                      Center(
                        child: Container(
                          width: 88,
                          height: 88,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                                color: const Color(0xFFE0E7FF), width: 1.5),
                          ),
                          child: const Icon(
                            Icons.mark_email_unread_outlined,
                            color: Color(0xFF4F46E5),
                            size: 40,
                          ),
                        ),
                      ),

                      const SizedBox(height: 28),

                      // ── Heading ───────────────────────────────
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

                      // ── Subtext ───────────────────────────────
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
                            const TextSpan(
                                text:
                                'We sent a verification link to\n'),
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

                      const SizedBox(height: 28),

                      // ── Status message ────────────────────────
                      if (_message != null) ...[
                        const SizedBox(height: 16),
                        _buildStatusBanner(),
                      ],

                      const SizedBox(height: 20),

                      // ── Primary button ────────────────────────
                      SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          onPressed: _isChecking
                              ? null
                              : () => _checkVerification(silent: false),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF4F46E5),
                            disabledBackgroundColor:
                            const Color(0xFF4F46E5).withAlpha(140),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          child: _isChecking
                              ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2))
                              : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.verified_outlined,
                                  size: 18, color: Colors.white),
                              SizedBox(width: 8),
                              Text(
                                "I've Verified My Email",
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 10),

                      // ── Resend button ─────────────────────────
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

                      const SizedBox(height: 20),

                      // ── Spam hint ─────────────────────────────
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: const Color(0xFFFDE68A)),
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

  Widget _buildStatusBanner() {
    final isSuccess = !_isError;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isSuccess
            ? const Color(0xFFF0FDF4)
            : const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSuccess
              ? const Color(0xFFBBF7D0)
              : const Color(0xFFFECACA),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isSuccess
                ? Icons.check_circle_outline_rounded
                : Icons.error_outline_rounded,
            color: isSuccess
                ? const Color(0xFF16A34A)
                : const Color(0xFFDC2626),
            size: 16,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _message!,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isSuccess
                    ? const Color(0xFF15803D)
                    : const Color(0xFFB91C1C),
              ),
            ),
          ),
        ],
      ),
    );
  }
}