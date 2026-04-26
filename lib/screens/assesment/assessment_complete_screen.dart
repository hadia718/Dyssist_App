// lib/screens/assessment/assessment_complete_screen.dart

import 'dart:math';
import 'package:flutter/material.dart';

// ─── AssessmentCompleteScreen ─────────────────────────────────────────────────

class AssessmentCompleteScreen extends StatefulWidget {
  final VoidCallback onReturnHome;

  const AssessmentCompleteScreen({super.key, required this.onReturnHome});

  @override
  State<AssessmentCompleteScreen> createState() =>
      _AssessmentCompleteScreenState();
}

class _AssessmentCompleteScreenState extends State<AssessmentCompleteScreen>
    with TickerProviderStateMixin {
  // Trophy entrance
  late AnimationController _trophyCtrl;
  late Animation<double> _trophyScale;
  late Animation<double> _trophyRotate;

  // Sparkle spin
  late AnimationController _sparkleCtrl;
  late Animation<double> _sparkleRotate;
  late Animation<double> _starRotate;

  // Message fade
  late AnimationController _msgCtrl;
  late Animation<double> _msgOpacity;
  late Animation<Offset> _msgSlide;

  // Hero bounce
  late AnimationController _heroCtrl;
  late Animation<double> _heroScale;
  late Animation<double> _heroY;

  // Card + button + footer
  late AnimationController _lateCtrl;
  late Animation<double> _cardOpacity;
  late Animation<double> _btnOpacity;
  late Animation<Offset> _btnSlide;
  late Animation<double> _footerOpacity;

  // Confetti
  late List<_ConfettiParticle> _particles;

  @override
  void initState() {
    super.initState();

    // Trophy
    _trophyCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _trophyScale = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _trophyCtrl, curve: Curves.elasticOut));
    _trophyRotate = Tween<double>(begin: -pi / 2, end: 0).animate(
        CurvedAnimation(parent: _trophyCtrl, curve: Curves.easeOut));
    Future.delayed(const Duration(milliseconds: 200),
            () { if (mounted) _trophyCtrl.forward(); });

    // Sparkle (continuous)
    _sparkleCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 4))
      ..repeat();
    _sparkleRotate =
        Tween<double>(begin: 0, end: 2 * pi).animate(_sparkleCtrl);
    _starRotate =
        Tween<double>(begin: 0, end: -2 * pi).animate(_sparkleCtrl);

    // Message
    _msgCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _msgOpacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _msgCtrl, curve: Curves.easeOut));
    _msgSlide = Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero)
        .animate(CurvedAnimation(parent: _msgCtrl, curve: Curves.easeOut));
    Future.delayed(const Duration(milliseconds: 500),
            () { if (mounted) _msgCtrl.forward(); });

    // Hero
    _heroCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _heroScale = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _heroCtrl, curve: Curves.elasticOut));
    Future.delayed(const Duration(milliseconds: 700),
            () { if (mounted) _heroCtrl.forward(); });

    // Hero float (continuous after entry)
    _heroY = Tween<double>(begin: 0, end: -20).animate(
        CurvedAnimation(parent: _heroCtrl, curve: Curves.easeInOut));

    // Late items
    _lateCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _cardOpacity = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(
            parent: _lateCtrl,
            curve: const Interval(0.0, 0.6, curve: Curves.easeOut)));
    _btnOpacity = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(
            parent: _lateCtrl,
            curve: const Interval(0.3, 0.9, curve: Curves.easeOut)));
    _btnSlide = Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero)
        .animate(CurvedAnimation(
        parent: _lateCtrl,
        curve: const Interval(0.3, 1.0, curve: Curves.easeOut)));
    _footerOpacity = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(
            parent: _lateCtrl,
            curve: const Interval(0.6, 1.0, curve: Curves.easeOut)));
    Future.delayed(const Duration(milliseconds: 1000),
            () { if (mounted) _lateCtrl.forward(); });

    // Hero float loop (starts after entry)
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      _heroCtrl.duration = const Duration(seconds: 2);
      _heroCtrl.repeat(reverse: true);
    });

    // Confetti particles
    final rng = Random();
    _particles = List.generate(
      30,
          (i) => _ConfettiParticle(
        emoji: ['🎉', '✨', '🌟', '⭐', '💫'][rng.nextInt(5)],
        startX: rng.nextDouble(),
        duration: Duration(milliseconds: 2000 + rng.nextInt(3000)),
        delay: Duration(milliseconds: rng.nextInt(2000)),
      ),
    );
  }

  @override
  void dispose() {
    _trophyCtrl.dispose();
    _sparkleCtrl.dispose();
    _msgCtrl.dispose();
    _heroCtrl.dispose();
    _lateCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1E1B4B), Color(0xFF4C1D95), Color(0xFF5B21B6)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            // ── Confetti layer ──────────────────────────────────────────────
            ..._particles.map((p) => _ConfettiWidget(
              particle: p,
              screenHeight: size.height,
              screenWidth: size.width,
            )),

            // ── Main content ────────────────────────────────────────────────
            SafeArea(
              child: SingleChildScrollView(
                padding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Column(
                  children: [
                    // Trophy
                    AnimatedBuilder(
                      animation: _trophyCtrl,
                      builder: (_, __) => Transform.rotate(
                        angle: _trophyRotate.value,
                        child: Transform.scale(
                          scale: _trophyScale.value,
                          child: _TrophyBadge(
                            sparkleRotate: _sparkleRotate,
                            starRotate: _starRotate,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Message
                    FadeTransition(
                      opacity: _msgOpacity,
                      child: SlideTransition(
                        position: _msgSlide,
                        child: const _MessageBlock(),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Hero emoji
                    AnimatedBuilder(
                      animation: _heroCtrl,
                      builder: (_, __) => Transform.translate(
                        offset: Offset(0, _heroY.value),
                        child: Transform.scale(
                          scale: _heroScale.value.clamp(0.0, 1.0),
                          child: const Text('🦸',
                              style: TextStyle(fontSize: 80)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Encouraging card
                    FadeTransition(
                      opacity: _cardOpacity,
                      child: _EncouragementCard(),
                    ),
                    const SizedBox(height: 24),

                    // Return button
                    FadeTransition(
                      opacity: _btnOpacity,
                      child: SlideTransition(
                        position: _btnSlide,
                        child: _ReturnButton(
                            onTap: widget.onReturnHome),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Footer note
                    FadeTransition(
                      opacity: _footerOpacity,
                      child: const Text(
                        '💡 Your teacher can see your results in their dashboard',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0x99FFFFFF),
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── _TrophyBadge ─────────────────────────────────────────────────────────────

class _TrophyBadge extends StatelessWidget {
  final Animation<double> sparkleRotate;
  final Animation<double> starRotate;

  const _TrophyBadge({
    required this.sparkleRotate,
    required this.starRotate,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      height: 160,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Main circle
          Container(
            width: 130,
            height: 130,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x99F59E0B),
                  blurRadius: 60,
                  offset: Offset(0, 20),
                ),
              ],
            ),
            child: const Icon(Icons.emoji_events_rounded,
                size: 72, color: Colors.white),
          ),

          // Sparkle top-right
          Positioned(
            top: 4,
            right: 4,
            child: AnimatedBuilder(
              animation: sparkleRotate,
              builder: (_, __) => Transform.rotate(
                angle: sparkleRotate.value,
                child: const Icon(Icons.auto_awesome_rounded,
                    size: 36, color: Color(0xFFFDE68A)),
              ),
            ),
          ),

          // Star bottom-left
          Positioned(
            bottom: 4,
            left: 4,
            child: AnimatedBuilder(
              animation: starRotate,
              builder: (_, __) => Transform.rotate(
                angle: starRotate.value,
                child: const Icon(Icons.star_rounded,
                    size: 30, color: Color(0xFFFEF3C7)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── _MessageBlock ────────────────────────────────────────────────────────────

class _MessageBlock extends StatelessWidget {
  const _MessageBlock();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text(
          'Quest Complete! 🎊',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        RichText(
          textAlign: TextAlign.center,
          text: const TextSpan(
            style: TextStyle(fontSize: 20, color: Color(0xE6FFFFFF)),
            children: [
              TextSpan(text: 'You earned '),
              TextSpan(
                text: '100 Star-Shards!',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── _EncouragementCard ───────────────────────────────────────────────────────

class _EncouragementCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.2),
          width: 2,
        ),
      ),
      child: const Text(
        'Amazing work! 🌟\nYou did a fantastic job on this quest!',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 18,
          color: Colors.white,
          height: 1.5,
        ),
      ),
    );
  }
}

// ─── _ReturnButton ────────────────────────────────────────────────────────────

class _ReturnButton extends StatefulWidget {
  final VoidCallback onTap;
  const _ReturnButton({required this.onTap});

  @override
  State<_ReturnButton> createState() => _ReturnButtonState();
}

class _ReturnButtonState extends State<_ReturnButton> {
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
        child: Container(
          padding:
          const EdgeInsets.symmetric(horizontal: 40, vertical: 18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [
              BoxShadow(
                color: Color(0x806366F1),
                blurRadius: 32,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.replay_rounded, color: Colors.white, size: 22),
              SizedBox(width: 10),
              Text(
                'Try Another Quest',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Confetti ─────────────────────────────────────────────────────────────────

class _ConfettiParticle {
  final String emoji;
  final double startX; // 0.0 – 1.0 of screen width
  final Duration duration;
  final Duration delay;

  const _ConfettiParticle({
    required this.emoji,
    required this.startX,
    required this.duration,
    required this.delay,
  });
}

class _ConfettiWidget extends StatefulWidget {
  final _ConfettiParticle particle;
  final double screenHeight;
  final double screenWidth;

  const _ConfettiWidget({
    required this.particle,
    required this.screenHeight,
    required this.screenWidth,
  });

  @override
  State<_ConfettiWidget> createState() => _ConfettiWidgetState();
}

class _ConfettiWidgetState extends State<_ConfettiWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _y;
  late Animation<double> _rotate;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.particle.duration)
      ..repeat();
    _y = Tween<double>(begin: -60, end: widget.screenHeight + 60)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.linear));
    _rotate = Tween<double>(begin: 0, end: 2 * pi)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.linear));

    // Honour the delay
    _ctrl.stop();
    Future.delayed(widget.particle.delay, () {
      if (mounted) _ctrl.repeat();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Positioned(
        left: widget.particle.startX * widget.screenWidth,
        top: _y.value,
        child: Transform.rotate(
          angle: _rotate.value,
          child: Text(widget.particle.emoji,
              style: const TextStyle(fontSize: 22)),
        ),
      ),
    );
  }
}