// lib/widgets/passage_freed_animation.dart
//
// Celebratory animation played when a child finishes a full read-through
// of a Beat Your Score passage: the helper (travelerAsset) stands beside
// the lost character (characterAsset) with a happy little shake, a starburst
// plays (same hand-rolled particle technique as MonsterDefeatAnimation,
// reused for a consistent feel across games), then both travel together to
// the destination (destinationAsset — the home she's reached), ending with
// all three on screen together.

import 'dart:math';
import 'package:flutter/material.dart';

class PassageFreedAnimation extends StatefulWidget {
  final String characterAsset;
  final String destinationAsset;
  final String? travelerAsset;
  final VoidCallback? onFinished;

  const PassageFreedAnimation({
    super.key,
    required this.characterAsset,
    required this.destinationAsset,
    this.travelerAsset,
    this.onFinished,
  });

  @override
  State<PassageFreedAnimation> createState() => _PassageFreedAnimationState();
}

class _PassageFreedAnimationState extends State<PassageFreedAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _shake;
  late final Animation<double> _freedScale;

  late final List<_BurstParticle> _particles;

  static const List<Color> _burstColors = [
    Color(0xFFFCD34D),
    Color(0xFF34D399),
    Color(0xFF60A5FA),
    Color(0xFFF472B6),
  ];

  // Mid-scene "standing together" spots vs. small "arrived at the door"
  // spots near the base of the destination.
  static const Offset _travelerMid = Offset(86, 140);
  static const Offset _girlMid = Offset(174, 140);
  static const Offset _travelerHome = Offset(98, 220);
  static const Offset _girlHome = Offset(162, 220);

  @override
  void initState() {
    super.initState();

    final random = Random();
    _particles = List.generate(14, (i) {
      final angle = (i / 14) * 2 * pi;
      return _BurstParticle(
        angle: angle,
        distance: 55 + random.nextDouble() * 35,
        size: 6 + random.nextDouble() * 6,
        color: _burstColors[i % _burstColors.length],
      );
    });

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    );

    // 0.00-0.22 a happy wiggle, with the helper beside her.
    // 0.20-0.5 starburst plays as they set off.
    // 0.4-1.0 both travel to the destination, which bounces in behind them.
    _shake = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -0.1), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -0.1, end: 0.1), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.1, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.22, curve: Curves.easeInOut),
    ));

    _freedScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.4, 0.85, curve: Curves.elasticOut),
      ),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onFinished?.call();
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 260,
      height: 260,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          // 0 while standing together, 1 once arrived at the destination.
          final travelT = ((t - 0.35) / 0.5).clamp(0.0, 1.0);
          final travelerPos = Offset.lerp(_travelerMid, _travelerHome, travelT)!;
          final girlPos = Offset.lerp(_girlMid, _girlHome, travelT)!;
          final figureScale = 1.0 - travelT * 0.45;

          return Stack(
            alignment: Alignment.center,
            children: [
              if (t >= 0.20 && t < 0.62)
                ..._particles.map((p) {
                  final progress = ((t - 0.20) / 0.4).clamp(0.0, 1.0);
                  final dx = cos(p.angle) * p.distance * progress;
                  final dy = sin(p.angle) * p.distance * progress;
                  return Positioned(
                    left: 130 + dx - p.size / 2,
                    top: 130 + dy - p.size / 2,
                    child: Opacity(
                      opacity: (1 - progress).clamp(0.0, 1.0),
                      child: Container(
                        width: p.size,
                        height: p.size,
                        decoration: BoxDecoration(
                          color: p.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  );
                }),
              if (t >= 0.32)
                Transform.scale(
                  scale: _freedScale.value,
                  child: SizedBox(
                    width: 180,
                    height: 180,
                    child: Image(
                      image: AssetImage(widget.destinationAsset),
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                    ),
                  ),
                ),
              if (widget.travelerAsset != null)
                Positioned(
                  left: travelerPos.dx - 33 * figureScale,
                  top: travelerPos.dy - 43 * figureScale,
                  child: SizedBox(
                    width: 66 * figureScale,
                    height: 86 * figureScale,
                    child: Image(
                      image: AssetImage(widget.travelerAsset!),
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                    ),
                  ),
                ),
              Positioned(
                left: girlPos.dx - 33 * figureScale,
                top: girlPos.dy - 43 * figureScale,
                child: Transform.rotate(
                  angle: t < 0.22 ? _shake.value : 0,
                  child: SizedBox(
                    width: 66 * figureScale,
                    height: 86 * figureScale,
                    child: Image(
                      image: AssetImage(widget.characterAsset),
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BurstParticle {
  final double angle;
  final double distance;
  final double size;
  final Color color;

  _BurstParticle({
    required this.angle,
    required this.distance,
    required this.size,
    required this.color,
  });
}
