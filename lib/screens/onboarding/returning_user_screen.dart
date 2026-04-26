import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:dyssist/app_router.dart';
import 'package:dyssist/theme/app_theme.dart';

// ============================================================
//  ReturningUserScreen — Profile Selection Screen
//  Mirrors ReturningUserFlow.tsx:
//    - "Who is learning today?" title
//    - Child profile (Alex 🦕) → goes straight to ChildDashboard
//    - Parent Dashboard → shows PIN modal first
//    - PIN modal: 4-digit numpad, any 4 digits accepted (demo)
// ============================================================

class ReturningUserScreen extends StatefulWidget {
  const ReturningUserScreen({super.key});

  @override
  State<ReturningUserScreen> createState() => _ReturningUserScreenState();
}

class _ReturningUserScreenState extends State<ReturningUserScreen> {
  bool _showPinModal = false;
  String _pin = '';

  void _handleChildClick() {
    Navigator.pushReplacementNamed(context, AppRoutes.childDashboard);
  }

  void _handleParentClick() {
    setState(() {
      _showPinModal = true;
      _pin = '';
    });
  }

  void _handlePinInput(String digit) {
    if (_pin.length < 4) {
      final newPin = _pin + digit;
      setState(() => _pin = newPin);

      // Auto-submit when 4 digits entered (any PIN works in demo)
      if (newPin.length == 4) {
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) {
            Navigator.pushReplacementNamed(context, AppRoutes.parentDashboard);
          }
        });
      }
    }
  }

  void _handlePinDelete() {
    if (_pin.isNotEmpty) {
      setState(() => _pin = _pin.substring(0, _pin.length - 1));
    }
  }

  void _handlePinClear() => setState(() => _pin = '');

  void _closePinModal() {
    setState(() {
      _showPinModal = false;
      _pin = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // ── Gradient background ──────────────────────────
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFEEF2FF), Color(0xFFE0E7FF)],
              ),
            ),
          ),

          // ── Main profile selection ───────────────────────
          SafeArea(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Title
                  const Text(
                    'Who is learning today?',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF333333),
                    ),
                  )
                      .animate()
                      .fadeIn(duration: 400.ms)
                      .slideY(begin: -0.2, duration: 400.ms),

                  const SizedBox(height: 64),

                  // Profile buttons — stacked on mobile
                  Column(
                    children: [
                      // Child profile — Alex
                      _ProfileButton(
                        onTap: _handleChildClick,
                        delay: 100.ms,
                        child: Column(
                          children: [
                            Container(
                              width: 160,
                              height: 160,
                              decoration: BoxDecoration(
                                color: const Color(0xFFD6F8E8),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withAlpha(30),
                                    blurRadius: 32,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: const Center(
                                child: Text('🦕', style: TextStyle(fontSize: 80)),
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'Alex',
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF333333),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 32),

                      // Parent Dashboard
                      _ProfileButton(
                        onTap: _handleParentClick,
                        delay: 200.ms,
                        child: Column(
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  width: 128,
                                  height: 128,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFAFAFA),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFFE5E7EB),
                                      width: 3,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withAlpha(20),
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
                                      child: const Center(
                                        child: Text(
                                          'P',
                                          style: TextStyle(
                                            fontFamily: 'Nunito',
                                            fontSize: 40,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                // Lock badge
                                Positioned(
                                  bottom: -4,
                                  right: -4,
                                  child: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: const BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      LucideIcons.lock,
                                      color: Colors.white,
                                      size: 16,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Parent Dashboard',
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF6B7280),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // ── PIN Modal overlay ────────────────────────────
          if (_showPinModal) ...[
            // Dimmed backdrop
            GestureDetector(
              onTap: _closePinModal,
              child: Container(color: Colors.black.withAlpha(128)),
            ),

            // Bottom sheet PIN modal
            Align(
              alignment: Alignment.bottomCenter,
              child: _PinModal(
                pin: _pin,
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
}

// ============================================================
//  _ProfileButton — animated tap wrapper
// ============================================================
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

// ============================================================
//  _PinModal — bottom sheet with numpad
//  Mirrors the PIN modal in ReturningUserFlow.tsx
// ============================================================
class _PinModal extends StatelessWidget {
  final String pin;
  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;
  final VoidCallback onClear;
  final VoidCallback onClose;

  const _PinModal({
    required this.pin,
    required this.onDigit,
    required this.onDelete,
    required this.onClear,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 32,
            offset: Offset(0, -4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(32, 32, 32, 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Lock icon
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: Color(0xFFEEF2FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(LucideIcons.lock, color: AppColors.primary, size: 32),
          ),

          const SizedBox(height: 16),

          // Title
          const Text(
            'Enter Parent PIN',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: Color(0xFF333333),
            ),
          ),

          const SizedBox(height: 8),

          const Text(
            'Please enter your 4-digit PIN',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 14,
              color: Color(0xFF6B7280),
            ),
          ),

          const SizedBox(height: 32),

          // PIN dots
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(4, (i) => Container(
              width: 16,
              height: 16,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: pin.length > i
                    ? AppColors.primary
                    : const Color(0xFFE5E7EB),
              ),
            )),
          ),

          const SizedBox(height: 32),

          // Number pad — 3 columns
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.8,
            children: [
              // 1–9
              ...List.generate(9, (i) => _PadButton(
                label: '${i + 1}',
                onTap: () => onDigit('${i + 1}'),
              )),
              // Clear
              _PadButton(label: 'Clear', onTap: onClear, isText: true),
              // 0
              _PadButton(label: '0', onTap: () => onDigit('0')),
              // Delete
              _PadButton(
                label: '',
                onTap: onDelete,
                icon: LucideIcons.delete,
              ),
            ],
          ),
        ],
      ),
    )
        .animate()
        .slideY(begin: 1, duration: 400.ms, curve: Curves.easeOut)
        .fadeIn(duration: 300.ms);
  }
}

// ── Single numpad button ─────────────────────────────────────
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
          color: const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Center(
          child: icon != null
              ? Icon(icon, color: const Color(0xFF6B7280), size: 24)
              : Text(
            label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: isText ? 14 : 24,
              fontWeight: FontWeight.w600,
              color: isText
                  ? const Color(0xFF6B7280)
                  : const Color(0xFF333333),
            ),
          ),
        ),
      ),
    );
  }
}