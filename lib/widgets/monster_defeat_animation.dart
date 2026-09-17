// lib/widgets/monster_defeat_animation.dart
//
// Small celebratory animation played when a child passes a Monster Names
// level: the monster wobbles from the "hit", poofs away in a starburst,
// then a trophy bounces in. Hand-rolled with AnimationController, matching
// the rest of the app's confetti/particle widgets (see success_modal.dart)
// rather than pulling in a new animation package.

import 'dart:math';
import 'package:flutter/material.dart';

class MonsterDefeatAnimation extends StatefulWidget {
  /// Pixel-art sprite asset to defeat. Falls back to [monsterEmoji] if null.
  final String? monsterAsset;
  final String monsterEmoji;
  final VoidCallback? onFinished;

  const MonsterDefeatAnimation({
    super.key,
    this.monsterAsset,
    this.monsterEmoji = '👹',
    this.onFinished,
  });

  @override
  State<MonsterDefeatAnimation> createState() =>
      _MonsterDefeatAnimationState();
}

class _MonsterDefeatAnimationState extends State<MonsterDefeatAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _wobble;
  late final Animation<double> _poofScale;
  late final Animation<double> _poofFade;
  late final Animation<double> _trophyScale;

  late final List<_BurstParticle> _particles;

  static const List<Color> _burstColors = [
    Color(0xFFFCD34D),
    Color(0xFFF97316),
    Color(0xFFEC4899),
    Color(0xFF8B5CF6),
  ];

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
      duration: const Duration(milliseconds: 1400),
    );

    // 0.00-0.25 monster wobbles from the "hit".
    // 0.25-0.55 monster poofs away with a starburst.
    // 0.55-1.00 the trophy bounces in.
    _wobble = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -0.12), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -0.12, end: 0.12), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.12, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.25, curve: Curves.easeInOut),
    ));

    _poofScale = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.25, 0.55, curve: Curves.easeInBack),
      ),
    );
    _poofFade = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.3, 0.55, curve: Curves.easeIn),
      ),
    );
    _trophyScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.55, 1.0, curve: Curves.elasticOut),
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
      width: 200,
      height: 200,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              if (t >= 0.25 && t < 0.65)
                ..._particles.map((p) {
                  final progress = ((t - 0.25) / 0.4).clamp(0.0, 1.0);
                  final dx = cos(p.angle) * p.distance * progress;
                  final dy = sin(p.angle) * p.distance * progress;
                  return Positioned(
                    left: 100 + dx - p.size / 2,
                    top: 100 + dy - p.size / 2,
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
              if (t < 0.55)
                Opacity(
                  opacity: _poofFade.value,
                  child: Transform.rotate(
                    angle: _wobble.value,
                    child: Transform.scale(
                      scale: _poofScale.value,
                      child: widget.monsterAsset != null
                          ? SizedBox(
                        width: 90,
                        height: 90,
                        child: Image(
                          image: AssetImage(widget.monsterAsset!),
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.none,
                        ),
                      )
                          : Text(
                        widget.monsterEmoji,
                        style: const TextStyle(fontSize: 90),
                      ),
                    ),
                  ),
                ),
              if (t >= 0.55)
                Transform.scale(
                  scale: _trophyScale.value,
                  child: const Text('🏆', style: TextStyle(fontSize: 90)),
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
