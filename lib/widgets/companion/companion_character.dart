// lib/widgets/companion/companion_character.dart
//
// Lexi's visible face. Renders her artwork per CompanionAnimationState,
// with two special behaviours:
//  - `showBackground: false` drops the circular gradient badge and shows
//    just her artwork, larger — used in the full-screen chat's hero header.
//  - `state: talking` cycles through 3 mouth frames on its own timer, so
//    while a reply is being spoken aloud she looks like she's actually
//    talking in real time.

import 'dart:async';
import 'package:flutter/material.dart';
import '../../providers/companion_controller.dart';

class CompanionCharacter extends StatefulWidget {
  final CompanionAnimationState state;
  final VoidCallback onTap;

  /// Diameter/height of the character. Defaults to the floating bubble
  /// size (64); pass something bigger (e.g. 140) for the chat's hero header.
  final double size;

  /// Whether tapping does anything and whether a drop shadow is drawn.
  /// False for read-only placements like the chat header.
  final bool interactive;

  /// True (default) draws the circular gradient badge behind her, like the
  /// floating bubble on game/assessment screens. False shows just her
  /// artwork with no background — used for the big hero header.
  final bool showBackground;

  const CompanionCharacter({
    super.key,
    required this.state,
    required this.onTap,
    this.size = 64,
    this.interactive = true,
    this.showBackground = true,
  });

  @override
  State<CompanionCharacter> createState() => _CompanionCharacterState();
}

class _CompanionCharacterState extends State<CompanionCharacter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounceController;
  Timer? _talkTimer;
  int _talkFrame = 0;

  static const _talkFrames = [
    'assets/companion/lexi_talk_1.png',
    'assets/companion/lexi_talk_7.png',
    'assets/companion/lexi_talk_2.png',
    'assets/companion/lexi_talk_8.png',
    'assets/companion/lexi_talk_3.png',
    'assets/companion/lexi_talk_9.png',
    'assets/companion/lexi_talk_4.png',
    'assets/companion/lexi_talk_5.png',
    'assets/companion/lexi_talk_6.png',
  ];

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _syncTalkTimer();
  }

  @override
  void didUpdateWidget(covariant CompanionCharacter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) _syncTalkTimer();
  }

  /// Starts/stops the mouth-frame cycle to match whether we're currently
  /// in the `talking` state. 180ms per frame reads as natural speech
  /// without looking frantic.
  void _syncTalkTimer() {
    final isTalking = widget.state == CompanionAnimationState.talking;
    if (isTalking && _talkTimer == null) {
      _talkTimer = Timer.periodic(const Duration(milliseconds: 260), (_) {
        if (mounted) {
          setState(() => _talkFrame = (_talkFrame + 1) % _talkFrames.length);
        }
      });
    } else if (!isTalking && _talkTimer != null) {
      _talkTimer!.cancel();
      _talkTimer = null;
      _talkFrame = 0;
    }
  }

  @override
  void dispose() {
    _bounceController.dispose();
    _talkTimer?.cancel();
    super.dispose();
  }

  String get _assetPath {
    switch (widget.state) {
      case CompanionAnimationState.waving:
        return 'assets/companion/lexi_wave.png';
      case CompanionAnimationState.thinking:
        return 'assets/companion/lexi_reading.png';
      case CompanionAnimationState.celebrating:
        return 'assets/companion/lexi_hurray.png';
      case CompanionAnimationState.encouraging:
        return 'assets/companion/lexi_encourage.png';
      case CompanionAnimationState.resting:
        return 'assets/companion/lexi_rest.png';
      case CompanionAnimationState.talking:
        return _talkFrames[_talkFrame];
      case CompanionAnimationState.idle:
        return 'assets/companion/lexi_idle.png';
    }
  }

  double get _bounceExtent {
    switch (widget.state) {
      case CompanionAnimationState.resting:
        return widget.size * 0.015;
      case CompanionAnimationState.thinking:
      case CompanionAnimationState.celebrating:
        return widget.size * 0.125;
      case CompanionAnimationState.talking:
      // The mouth frames carry the "aliveness" here; a big bounce on
      // top of a fast mouth-cycle looks jittery instead of natural.
        return widget.size * 0.03;
      default:
        return widget.size * 0.06;
    }
  }

  @override
  Widget build(BuildContext context) {
    final art = AnimatedBuilder(
      animation: _bounceController,
      builder: (context, child) {
        final offset = _bounceExtent * (_bounceController.value - 0.5) * 2;
        return Transform.translate(offset: Offset(0, offset), child: child);
      },
      child: AnimatedSwitcher(
        // Talking frames must swap instantly — a cross-fade would blur
        // the mouth shapes together and kill the "speaking" illusion.
        duration: widget.state == CompanionAnimationState.talking
            ? Duration.zero
            : const Duration(milliseconds: 250),
        child: Image.asset(
          _assetPath,
          key: ValueKey(_assetPath),
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => SizedBox(
            width: widget.size,
            height: widget.size,
            child: Icon(
              Icons.face_retouching_natural,
              color: widget.showBackground
                  ? Colors.white
                  : const Color(0xFF8B5CF6),
              size: widget.size * 0.6,
            ),
          ),
        ),
      ),
    );

    final character = widget.showBackground
        ? Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: widget.interactive
            ? [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ]
            : null,
      ),
      alignment: Alignment.center,
      child: Padding(padding: EdgeInsets.all(widget.size * 0.08), child: art),
    )
        : art;

    if (!widget.interactive) return character;
    return GestureDetector(onTap: widget.onTap, child: character);
  }
}