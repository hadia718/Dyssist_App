import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../app_router.dart';
import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/supabase_client.dart';
import '../../providers/accessibility_provider.dart';
import '../../services/child_service.dart';

import '../../theme/themed_colors.dart';
class ReturningUserScreen extends StatefulWidget {
  const ReturningUserScreen({super.key});

  @override
  State<ReturningUserScreen> createState() => _ReturningUserScreenState();
}

class _ReturningUserScreenState extends State<ReturningUserScreen> {
  bool _showPinModal = false;
  String _pin = '';
  String _pinError = '';
  Map<String, dynamic>? _child;
  bool _isLoading = true;

  // Avatar emoji map
  static const _avatarEmojis = {
    'dino':   ('🦕', Color(0xFFD6F8E8)),
    'robot':  ('🤖', Color(0xFFD6E9F8)),
    'cat':    ('🐱', Color(0xFFF8E6D6)),
    'rocket': ('🚀', Color(0xFFE8D6F8)),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => AccessibilityProvider.instance.enterAdultMode());
    _loadChild();
  }

  Future<void> _loadChild() async {
    try {
      final user = authService.currentUser;
      if (user == null) return;

      // Try as parent first
      var data = await supabase
          .from('children')
          .select()
          .eq('parent_id', user.id)
          .maybeSingle();

      // If not found, try as the child itself
      data ??= await supabase
          .from('children')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (mounted) setState(() { _child = data; _isLoading = false; });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _handleChildClick() {
    if (_child != null) {
      childService.setCurrentChild(_child!);
    }
    Navigator.pushReplacementNamed(context, AppRoutes.childDashboard);
  }

  Future<void> _handleParentClick() async {
    bool hasPin = true; // if we can't tell, show the PIN pad (fail closed)
    try {
      hasPin = await supabase.rpc('has_parent_pin') as bool;
    } catch (_) {}
    if (!mounted) return;

    if (!hasPin) {
      // No PIN yet: the parent must create one first.
      Navigator.pushNamed(
        context,
        AppRoutes.setPin,
        arguments: {
          'onComplete': () => Navigator.pushReplacementNamed(
              context, AppRoutes.parentDashboard),
        },
      );
      return;
    }
    setState(() { _showPinModal = true; _pin = ''; _pinError = ''; });
  }

  Future<void> _handleSignOut() async {
    await authService.signOut();
    if (mounted) {
      Navigator.pushNamedAndRemoveUntil(
          context, AppRoutes.ftue, (r) => false);
    }
  }

  Future<void> _handlePinInput(String digit) async {
    if (_pin.length >= 4) return;
    final newPin = _pin + digit;
    setState(() {
      _pin = newPin;
      _pinError = '';
    });
    if (newPin.length < 4) return;

    String result;
    try {
      result = await supabase
          .rpc('verify_parent_pin', params: {'p_pin': newPin}) as String;
    } catch (_) {
      result = 'error';
    }
    if (!mounted) return;

    if (result == 'ok') {
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) {
          Navigator.pushReplacementNamed(context, AppRoutes.parentDashboard);
        }
      });
    } else {
      setState(() {
        _pinError = result == 'locked'
            ? 'Too many tries. Please wait a few minutes.'
            : result == 'not_set'
            ? 'No PIN is set yet. Close this and tap Parent again.'
            : result == 'error'
            ? 'Something went wrong. Try again.'
            : 'Incorrect PIN. Try again.';
        _pin = '';
      });
    }
  }

  void _handlePinDelete() {
    if (_pin.isNotEmpty) {
      setState(() => _pin = _pin.substring(0, _pin.length - 1));
    }
  }

  void _handlePinClear() => setState(() { _pin = ''; _pinError = ''; });
  void _closePinModal() =>
      setState(() { _showPinModal = false; _pin = ''; _pinError = ''; });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Background gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [ThemedColors.bg(const Color(0xFFEEF2FF)), ThemedColors.bg(const Color(0xFFE0E7FF))],
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // Sign out button top right
                Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextButton.icon(
                      onPressed: _handleSignOut,
                      icon: Icon(LucideIcons.logOut,
                          size: 16, color: ThemedColors.fg(const Color(0xFF6B7280))),
                      label: Text('Sign Out',
                          style: TextStyle(
                              color: ThemedColors.fg(const Color(0xFF6B7280)), fontSize: 14)),
                    ),
                  ),
                ),

                // Main content
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Who is learning today?',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: ThemedColors.fg(const Color(0xFF333333)),
                          ),
                        )
                            .animate()
                            .fadeIn(duration: 400.ms)
                            .slideY(begin: -0.2, duration: 400.ms),

                        const SizedBox(height: 64),

                        Column(
                          children: [
                            // Child profile — dynamic
                            if (_child != null)
                              _ProfileButton(
                                onTap: _handleChildClick,
                                delay: 100.ms,
                                child: _buildChildAvatar(),
                              ),

                            const SizedBox(height: 32),

                            // Parent Dashboard
                            _ProfileButton(
                              onTap: _handleParentClick,
                              delay: 200.ms,
                              child: _buildParentAvatar(),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // PIN Modal
          if (_showPinModal) ...[
            GestureDetector(
              onTap: _closePinModal,
              child: Container(color: ThemedColors.bg(Colors.black).withAlpha(128)),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: _PinModal(
                pin: _pin,
                error: _pinError,
                onDigit: _handlePinInput,
                onDelete: _handlePinDelete,
                onClear: _handlePinClear,
                onClose: _closePinModal,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChildAvatar() {
    final avatarId = _child?['avatar'] as String? ?? 'dino';
    final avatarData = _avatarEmojis[avatarId] ?? _avatarEmojis['dino']!;
    final name = _child?['name'] as String? ?? 'Child';

    return Column(
      children: [
        Container(
          width: 160,
          height: 160,
          decoration: BoxDecoration(
            color: ThemedColors.bg(avatarData.$2),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: ThemedColors.bg(Colors.black).withAlpha(30),
                blurRadius: 32,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Center(
            child: Text(avatarData.$1,
                style: const TextStyle(fontSize: 80)),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          name,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: ThemedColors.fg(const Color(0xFF333333)),
          ),
        ),
      ],
    );
  }

  Widget _buildParentAvatar() {
    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 128,
              height: 128,
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFFAFAFA)),
                shape: BoxShape.circle,
                border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 3),
                boxShadow: [
                  BoxShadow(
                    color: ThemedColors.bg(Colors.black).withAlpha(20),
                    blurRadius: 24,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text('P',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          color: ThemedColors.fg(Colors.white),
                        )),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -4,
              right: -4,
              child: Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                    color: AppColors.primary, shape: BoxShape.circle),
                child: Icon(LucideIcons.lock,
                    color: ThemedColors.fg(Colors.white), size: 16),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Parent Dashboard',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: ThemedColors.fg(const Color(0xFF6B7280)),
          ),
        ),
      ],
    );
  }
}

// ── _ProfileButton, _PinModal, _PadButton — unchanged from your original ──────

class _ProfileButton extends StatefulWidget {
  final VoidCallback onTap;
  final Widget child;
  final Duration delay;

  const _ProfileButton({
    required this.onTap,
    required this.child,
    required this.delay,
  });

  @override
  State<_ProfileButton> createState() => _ProfileButtonState();
}

class _ProfileButtonState extends State<_ProfileButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: widget.child,
      ),
    )
        .animate()
        .scale(
      begin: const Offset(0.8, 0.8),
      duration: 500.ms,
      delay: widget.delay,
      curve: Curves.elasticOut,
    )
        .fadeIn(duration: 400.ms, delay: widget.delay);
  }
}

class _PinModal extends StatelessWidget {
  final String pin;
  final String error;
  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;
  final VoidCallback onClear;
  final VoidCallback onClose;

  const _PinModal({
    required this.pin,
    required this.error,
    required this.onDigit,
    required this.onDelete,
    required this.onClear,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
              color: ThemedColors.bg(const Color(0x33000000)),
              blurRadius: 32,
              offset: const Offset(0, -4)),
        ],
      ),
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFEEF2FF)), shape: BoxShape.circle),
            child: const Icon(LucideIcons.lock,
                color: AppColors.primary, size: 32),
          ),
          const SizedBox(height: 16),
          Text('Enter Parent PIN',
              style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 8),
          Text('Please enter your 4-digit PIN',
              style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  color: ThemedColors.fg(const Color(0xFF6B7280)))),
          const SizedBox(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              4,
                  (i) => Container(
                width: 16,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: pin.length > i
                      ? AppColors.primary
                      : ThemedColors.bg(const Color(0xFFE5E7EB)),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 32,
            child: Center(
              child: Text(
                error,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFDC2626),
                ),
              ),
            ),
          ),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 2.3,
            children: [
              ...List.generate(
                  9,
                      (i) => _PadButton(
                      label: '${i + 1}',
                      onTap: () => onDigit('${i + 1}'))),
              _PadButton(label: 'Clear', onTap: onClear, isText: true),
              _PadButton(label: '0', onTap: () => onDigit('0')),
              _PadButton(label: '', onTap: onDelete, icon: LucideIcons.delete),
            ],
          ),
            ],
          ),
        ),
    )
        .animate()
        .slideY(begin: 1, duration: 400.ms, curve: Curves.easeOut)
        .fadeIn(duration: 300.ms);
  }
}

class _PadButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool isText;
  final IconData? icon;

  const _PadButton({
    required this.label,
    required this.onTap,
    this.isText = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
            color: ThemedColors.bg(const Color(0xFFF3F4F6)),
            borderRadius: BorderRadius.circular(16)),
        child: Center(
          child: icon != null
              ? Icon(icon, color: ThemedColors.fg(const Color(0xFF6B7280)), size: 24)
              : Text(
            label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: isText ? 14 : 24,
              fontWeight: FontWeight.w600,
              color: isText
                  ? ThemedColors.fg(const Color(0xFF6B7280))
                  : ThemedColors.fg(const Color(0xFF333333)),
            ),
          ),
        ),
      ),
    );
  }
}