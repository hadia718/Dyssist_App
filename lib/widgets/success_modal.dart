import 'package:flutter/material.dart';
import 'dart:math';

class SuccessModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final String type; // 'activity-complete' | 'milestone' | 'badge-earned'
  final String title;
  final String message;
  final int pointsEarned;
  final String? badgeName;
  final String? badgeEmoji;

  const SuccessModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.type,
    required this.title,
    required this.message,
    this.pointsEarned = 0,
    this.badgeName,
    this.badgeEmoji,
  });

  @override
  State<SuccessModal> createState() => _SuccessModalState();
}

class _SuccessModalState extends State<SuccessModal>
    with TickerProviderStateMixin {
  late AnimationController _scaleController;
  late AnimationController _confettiController;
  late Animation<double> _scaleAnim;
  late Animation<double> _fadeAnim;

  final List<_ConfettiParticle> _particles = [];
  final Random _random = Random();

  final List<Color> _confettiColors = const [
    Color(0xFF6366F1),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFFF2C94C),
    Color(0xFF6FCF97),
  ];

  @override
  void initState() {
    super.initState();

    _scaleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _confettiController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();

    _scaleAnim = CurvedAnimation(
      parent: _scaleController,
      curve: Curves.elasticOut,
    );
    _fadeAnim = CurvedAnimation(
      parent: _scaleController,
      curve: Curves.easeIn,
    );

    // Generate confetti particles
    for (int i = 0; i < 20; i++) {
      _particles.add(_ConfettiParticle(
        x: _random.nextDouble(),
        delay: _random.nextDouble() * 2,
        duration: 2 + _random.nextDouble() * 2,
        color: _confettiColors[_random.nextInt(_confettiColors.length)],
        rotation: _random.nextDouble() * 360,
      ));
    }

    if (widget.isOpen) _scaleController.forward();
  }

  @override
  void didUpdateWidget(SuccessModal old) {
    super.didUpdateWidget(old);
    if (widget.isOpen && !old.isOpen) _scaleController.forward();
    if (!widget.isOpen && old.isOpen) _scaleController.reverse();
  }

  @override
  void dispose() {
    _scaleController.dispose();
    _confettiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOpen) return const SizedBox.shrink();

    return Stack(
      children: [
        // Scrim
        FadeTransition(
          opacity: _fadeAnim,
          child: GestureDetector(
            onTap: widget.onClose,
            child: Container(
              color: Colors.black.withOpacity(0.4),
            ),
          ),
        ),

        // Modal
        Center(
          child: ScaleTransition(
            scale: _scaleAnim,
            child: GestureDetector(
              onTap: () {}, // prevent close on modal tap
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                constraints: const BoxConstraints(maxWidth: 448),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x4D000000),
                      blurRadius: 60,
                      offset: Offset(0, 20),
                    ),
                  ],
                ),
                clipBehavior: Clip.hardEdge,
                child: Stack(
                  children: [
                    // Confetti background
                    _buildConfetti(),

                    // Content
                    Padding(
                      padding: const EdgeInsets.fromLTRB(32, 40, 32, 40),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Icon
                          _buildIcon(),
                          const SizedBox(height: 24),

                          // Title
                          Text(
                            widget.title,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF333333),
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),

                          // Badge name
                          if (widget.badgeName != null && widget.badgeName!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: ShaderMask(
                                shaderCallback: (bounds) => const LinearGradient(
                                  colors: [Color(0xFF6366F1), Color(0xFFEC4899)],
                                ).createShader(bounds),
                                child: Text(
                                  widget.badgeName!,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),

                          // Message
                          Text(
                            widget.message,
                            style: const TextStyle(
                              fontSize: 16,
                              color: Color(0xFF6B7280),
                              height: 1.6,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),

                          // Points earned
                          if (widget.pointsEarned > 0)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 24),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 24, vertical: 12),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A)],
                                  ),
                                  borderRadius: BorderRadius.circular(30),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.star,
                                        color: Color(0xFFF59E0B), size: 24),
                                    const SizedBox(width: 8),
                                    Text(
                                      '+${widget.pointsEarned} Points!',
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFFD97706),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                          // Continue button
                          GestureDetector(
                            onTap: widget.onClose,
                            child: Container(
                              width: double.infinity,
                              height: 56,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                                ),
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF6366F1).withOpacity(0.3),
                                    blurRadius: 16,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: const Text(
                                'Awesome! Continue',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Close button
                    Positioned(
                      top: 16,
                      right: 16,
                      child: GestureDetector(
                        onTap: widget.onClose,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F4F6),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close,
                              size: 20, color: Color(0xFF6B7280)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIcon() {
    if (widget.type == 'badge-earned' && widget.badgeEmoji != null) {
      return Container(
        width: 128,
        height: 128,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A)],
          ),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFFBBF24).withOpacity(0.3),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(widget.badgeEmoji!,
            style: const TextStyle(fontSize: 64)),
      );
    }

    if (widget.type == 'milestone') {
      return Container(
        width: 96,
        height: 96,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFEC4899), Color(0xFFF97316)],
          ),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFEC4899).withOpacity(0.3),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: const Text('🎉', style: TextStyle(fontSize: 48)),
      );
    }

    // Default: activity-complete
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
        ),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withOpacity(0.3),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.emoji_events, color: Colors.white, size: 48),
    );
  }

  Widget _buildConfetti() {
    return AnimatedBuilder(
      animation: _confettiController,
      builder: (context, child) {
        return SizedBox(
          width: double.infinity,
          height: double.infinity,
          child: Stack(
            children: _particles.map((p) {
              final progress =
                  (_confettiController.value + p.delay / 4) % 1.0;
              return Positioned(
                left: p.x * 400,
                top: -20 + progress * 620,
                child: Transform.rotate(
                  angle: progress * p.rotation * pi / 180,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: p.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }
}

class _ConfettiParticle {
  final double x;
  final double delay;
  final double duration;
  final Color color;
  final double rotation;

  _ConfettiParticle({
    required this.x,
    required this.delay,
    required this.duration,
    required this.color,
    required this.rotation,
  });
}