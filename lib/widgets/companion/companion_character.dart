// lib/widgets/companion/companion_character.dart
//
// The visible "face" of the companion. This is deliberately built with
// only Flutter's own animation primitives (no external asset) so the
// wiring — controller, overlay, chat — can be tested end-to-end before
// an animator hands off a real Rive/Lottie character.
//
// Swapping this out later for a real asset should only mean changing
// what's inside `_buildFace()` — everything else (tap-to-open, state
// switching) stays the same.

import 'package:flutter/material.dart';
import '../../providers/companion_controller.dart';

class CompanionCharacter extends StatefulWidget {
  final CompanionAnimationState state;
  final VoidCallback onTap;

  const CompanionCharacter({
    super.key,
    required this.state,
    required this.onTap,
  });

  @override
  State<CompanionCharacter> createState() => _CompanionCharacterState();
}

class _CompanionCharacterState extends State<CompanionCharacter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _emoji {
    switch (widget.state) {
      case CompanionAnimationState.waving:
        return '👋';
      case CompanionAnimationState.thinking:
        return '🤔';
      case CompanionAnimationState.celebrating:
        return '🎉';
      case CompanionAnimationState.encouraging:
        return '💪';
      case CompanionAnimationState.resting:
        return '😴';
      case CompanionAnimationState.idle:
        return '🤖';
    }
  }

  double get _bounceExtent {
    // Resting is calm/still; thinking and celebrating are livelier.
    switch (widget.state) {
      case CompanionAnimationState.resting:
        return 1.0;
      case CompanionAnimationState.thinking:
      case CompanionAnimationState.celebrating:
        return 8.0;
      default:
        return 4.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final offset = _bounceExtent * (_controller.value - 0.5) * 2;
          return Transform.translate(
            offset: Offset(0, offset),
            child: child,
          );
        },
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.2),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(
              _emoji,
              key: ValueKey(widget.state),
              style: const TextStyle(fontSize: 30),
            ),
          ),
        ),
      ),
    );
  }
}