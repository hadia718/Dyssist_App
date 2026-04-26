// lib/screens/assessment/letter_word_fun_screen.dart

import 'dart:math';
import 'package:flutter/material.dart';

class LetterWordFunScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;

  const LetterWordFunScreen({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<LetterWordFunScreen> createState() => _LetterWordFunScreenState();
}

class _LetterWordFunScreenState extends State<LetterWordFunScreen>
    with TickerProviderStateMixin {
  // ── State ──────────────────────────────────────────────────────────────────
  double _fontSize = 48;
  bool _listening = false;
  double _progress = 0.5;

  static const List<String> _words = ['CAT', 'DOG', 'SUN', 'TREE', 'BOOK'];
  late final String _currentWord;

  // ── Animation controllers ──────────────────────────────────────────────────

  // Word card entrance
  late AnimationController _cardCtrl;
  late Animation<double> _cardScale;
  late Animation<double> _cardOpacity;

  // Word gentle pulse (continuous)
  late AnimationController _pulseCtrl;
  late Animation<double> _pulse;

  // Instruction fade-in
  late AnimationController _instructCtrl;
  late Animation<double> _instructOpacity;
  late Animation<Offset> _instructSlide;

  // Mic button pulse ring (while listening)
  late AnimationController _ringCtrl;
  late Animation<double> _ringScale;
  late Animation<double> _ringOpacity;

  // Mic icon pulse (while listening)
  late AnimationController _micPulseCtrl;
  late Animation<double> _micPulse;

  // Listening dot blink
  late AnimationController _dotCtrl;
  late Animation<double> _dotOpacity;

  // Progress bar
  late AnimationController _progressCtrl;
  late Animation<double> _progressAnim;

  @override
  void initState() {
    super.initState();
    _currentWord = _words[Random().nextInt(_words.length)];

    // Card entrance
    _cardCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _cardScale = Tween<double>(begin: 0.8, end: 1.0)
        .animate(CurvedAnimation(parent: _cardCtrl, curve: Curves.easeOut));
    _cardOpacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _cardCtrl, curve: Curves.easeOut));
    _cardCtrl.forward();

    // Word pulse (continuous)
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _pulse = Tween<double>(begin: 1.0, end: 1.05)
        .animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));

    // Instruction
    _instructCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _instructOpacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _instructCtrl, curve: Curves.easeOut));
    _instructSlide =
        Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero)
            .animate(CurvedAnimation(
            parent: _instructCtrl, curve: Curves.easeOut));
    Future.delayed(const Duration(milliseconds: 200),
            () { if (mounted) _instructCtrl.forward(); });

    // Pulse ring
    _ringCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000))
      ..repeat();
    _ringScale = Tween<double>(begin: 1.0, end: 1.5)
        .animate(CurvedAnimation(parent: _ringCtrl, curve: Curves.easeOut));
    _ringOpacity = Tween<double>(begin: 0.5, end: 0.0)
        .animate(CurvedAnimation(parent: _ringCtrl, curve: Curves.easeOut));

    // Mic icon pulse
    _micPulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500))
      ..repeat(reverse: true);
    _micPulse = Tween<double>(begin: 1.0, end: 1.3)
        .animate(CurvedAnimation(parent: _micPulseCtrl, curve: Curves.easeInOut));

    // Dot blink
    _dotCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000))
      ..repeat(reverse: true);
    _dotOpacity = Tween<double>(begin: 0.5, end: 1.0)
        .animate(CurvedAnimation(parent: _dotCtrl, curve: Curves.easeInOut));

    // Progress bar
    _progressCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _progressAnim = Tween<double>(begin: 0.5, end: 0.5)
        .animate(CurvedAnimation(parent: _progressCtrl, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _cardCtrl.dispose();
    _pulseCtrl.dispose();
    _instructCtrl.dispose();
    _ringCtrl.dispose();
    _micPulseCtrl.dispose();
    _dotCtrl.dispose();
    _progressCtrl.dispose();
    super.dispose();
  }

  // ── Handlers ───────────────────────────────────────────────────────────────

  void _handleMicTap() {
    if (_listening) return;
    setState(() {
      _listening = true;
      _progress = 1.0;
    });

    // Animate progress to 100 %
    _progressAnim = Tween<double>(begin: 0.5, end: 1.0)
        .animate(CurvedAnimation(parent: _progressCtrl, curve: Curves.easeOut));
    _progressCtrl.forward(from: 0);

    Future.delayed(const Duration(milliseconds: 2000), () {
      if (!mounted) return;
      setState(() => _listening = false);
      widget.onComplete();
    });
  }

  void _decreaseFontSize() =>
      setState(() => _fontSize = (_fontSize - 8).clamp(24, 96));

  void _increaseFontSize() =>
      setState(() => _fontSize = (_fontSize + 8).clamp(24, 96));

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      body: Column(
        children: [
          // Sticky header
          _StickyHeader(
            onBack: widget.onBack,
            onDecrease: _decreaseFontSize,
            onIncrease: _increaseFontSize,
            progressAnim: _progressAnim,
            progressCtrl: _progressCtrl,
          ),

          // Content
          Expanded(
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: MediaQuery.of(context).size.height * 0.70,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 40),

                    // Word card
                    ScaleTransition(
                      scale: _cardScale,
                      child: FadeTransition(
                        opacity: _cardOpacity,
                        child: ScaleTransition(
                          scale: _pulse,
                          child: _WordCard(
                            word: _currentWord,
                            fontSize: _fontSize,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),

                    // Instruction
                    FadeTransition(
                      opacity: _instructOpacity,
                      child: SlideTransition(
                        position: _instructSlide,
                        child: const _InstructionBlock(),
                      ),
                    ),
                    const SizedBox(height: 32),

                    // Mic button
                    _MicButton(
                      listening: _listening,
                      onTap: _handleMicTap,
                      ringScale: _ringScale,
                      ringOpacity: _ringOpacity,
                      micPulse: _micPulse,
                    ),
                    const SizedBox(height: 20),

                    // Listening indicator
                    if (_listening) _ListeningIndicator(dotOpacity: _dotOpacity),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── _StickyHeader ────────────────────────────────────────────────────────────

class _StickyHeader extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final Animation<double> progressAnim;
  final AnimationController progressCtrl;

  const _StickyHeader({
    required this.onBack,
    required this.onDecrease,
    required this.onIncrease,
    required this.progressAnim,
    required this.progressCtrl,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        color: Colors.white,
        child: Column(
          children: [
            // Nav row
            Padding(
              padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  // Back
                  GestureDetector(
                    onTap: onBack,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.arrow_back_ios_new_rounded,
                          size: 22, color: Color(0xFF6366F1)),
                    ),
                  ),

                  // Title
                  const Expanded(
                    child: Text(
                      'Letter & Word Fun 📖',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333),
                      ),
                    ),
                  ),

                  // Font size controls
                  Row(
                    children: [
                      GestureDetector(
                        onTap: onDecrease,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.text_fields_rounded,
                              size: 18, color: Color(0xFF6B7280)),
                        ),
                      ),
                      const SizedBox(width: 4),
                      GestureDetector(
                        onTap: onIncrease,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.text_fields_rounded,
                              size: 24, color: Color(0xFF6B7280)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Progress bar
            AnimatedBuilder(
              animation: progressAnim,
              builder: (_, __) => LinearProgressIndicator(
                value: progressAnim.value,
                minHeight: 4,
                backgroundColor: const Color(0xFFE5E7EB),
                valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF10B981)),
              ),
            ),

            // Border bottom
            const Divider(height: 1, color: Color(0xFFE5E7EB)),
          ],
        ),
      ),
    );
  }
}

// ─── _WordCard ────────────────────────────────────────────────────────────────

class _WordCard extends StatelessWidget {
  final String word;
  final double fontSize;

  const _WordCard({required this.word, required this.fontSize});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF10B981), width: 4),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 32,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Text(
        word,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF10B981),
          letterSpacing: fontSize * 0.05,
          // OpenDyslexic not bundled by default; falls back to system serif
          fontFamily: 'Serif',
        ),
      ),
    );
  }
}

// ─── _InstructionBlock ────────────────────────────────────────────────────────

class _InstructionBlock extends StatelessWidget {
  const _InstructionBlock();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        Text(
          'Say it loudly! 📢',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: Color(0xFF333333),
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Press the microphone when ready',
          style: TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
        ),
      ],
    );
  }
}

// ─── _MicButton ───────────────────────────────────────────────────────────────

class _MicButton extends StatelessWidget {
  final bool listening;
  final VoidCallback onTap;
  final Animation<double> ringScale;
  final Animation<double> ringOpacity;
  final Animation<double> micPulse;

  const _MicButton({
    required this.listening,
    required this.onTap,
    required this.ringScale,
    required this.ringOpacity,
    required this.micPulse,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 160,
        height: 160,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Pulse ring (visible only while listening)
            if (listening)
              AnimatedBuilder(
                animation: ringScale,
                builder: (_, __) => Transform.scale(
                  scale: ringScale.value,
                  child: Opacity(
                    opacity: ringOpacity.value,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFEF4444),
                          width: 4,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Main button
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: listening
                      ? [const Color(0xFFEF4444), const Color(0xFFDC2626)]
                      : [const Color(0xFF10B981), const Color(0xFF059669)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: listening
                        ? const Color(0xFFEF4444).withValues(alpha: 0.8)
                        : const Color(0xFF10B981).withValues(alpha: 0.4),
                    blurRadius: listening ? 60 : 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: listening
                  ? AnimatedBuilder(
                animation: micPulse,
                builder: (_, __) => Transform.scale(
                  scale: micPulse.value,
                  child: const Icon(Icons.mic_rounded,
                      size: 56, color: Colors.white),
                ),
              )
                  : const Icon(Icons.mic_rounded,
                  size: 56, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── _ListeningIndicator ─────────────────────────────────────────────────────

class _ListeningIndicator extends StatelessWidget {
  final Animation<double> dotOpacity;
  const _ListeningIndicator({required this.dotOpacity});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: dotOpacity,
      builder: (_, __) => Opacity(
        opacity: dotOpacity.value,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                color: Color(0xFFEF4444),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'Listening...',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFFEF4444),
              ),
            ),
          ],
        ),
      ),
    );
  }
}