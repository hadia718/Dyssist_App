// lib/screens/assessment/sound_games_screen.dart

import 'package:flutter/material.dart';

// ─── Data Model ───────────────────────────────────────────────────────────────

class _AnswerOption {
  final int id;
  final String text;
  final String image;
  final bool correct;

  const _AnswerOption({
    required this.id,
    required this.text,
    required this.image,
    required this.correct,
  });
}

// ─── SoundGamesScreen ─────────────────────────────────────────────────────────

class SoundGamesScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;

  const SoundGamesScreen({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<SoundGamesScreen> createState() => _SoundGamesScreenState();
}

class _SoundGamesScreenState extends State<SoundGamesScreen>
    with TickerProviderStateMixin {
  // ── State ──────────────────────────────────────────────────────────────────
  bool _playing = false;
  int? _selectedAnswer;

  static const String _prompt = "Which word rhymes with 'cat'?";
  static const List<_AnswerOption> _options = [
    _AnswerOption(id: 1, text: 'Hat', image: '🎩', correct: true),
    _AnswerOption(id: 2, text: 'Dog', image: '🐕', correct: false),
    _AnswerOption(id: 3, text: 'Sun', image: '☀️', correct: false),
    _AnswerOption(id: 4, text: 'Car', image: '🚗', correct: false),
  ];

  // ── Animation controllers ──────────────────────────────────────────────────

  // Character entrance
  late AnimationController _charCtrl;
  late Animation<double> _charOpacity;
  late Animation<Offset> _charSlide;

  // Audio button entrance + playing pulse
  late AnimationController _btnEntryCtrl;
  late Animation<double> _btnScale;

  late AnimationController _btnPulseCtrl;
  late Animation<double> _btnPulse;

  // Progress bar
  late AnimationController _progressCtrl;
  late Animation<double> _progressAnim;

  @override
  void initState() {
    super.initState();

    // Character
    _charCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _charOpacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _charCtrl, curve: Curves.easeOut));
    _charSlide =
        Tween<Offset>(begin: const Offset(0, -0.2), end: Offset.zero)
            .animate(CurvedAnimation(parent: _charCtrl, curve: Curves.easeOut));
    _charCtrl.forward();

    // Button entrance (spring scale from 0)
    _btnEntryCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _btnScale = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _btnEntryCtrl, curve: Curves.elasticOut));
    _btnEntryCtrl.forward();

    // Button playing pulse
    _btnPulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500))
      ..repeat(reverse: true);
    _btnPulse = Tween<double>(begin: 1.0, end: 1.2).animate(
        CurvedAnimation(parent: _btnPulseCtrl, curve: Curves.easeInOut));

    // Progress bar starts at 33 %
    _progressCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _progressAnim = Tween<double>(begin: 0.33, end: 0.33)
        .animate(CurvedAnimation(parent: _progressCtrl, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _charCtrl.dispose();
    _btnEntryCtrl.dispose();
    _btnPulseCtrl.dispose();
    _progressCtrl.dispose();
    super.dispose();
  }

  // ── Handlers ───────────────────────────────────────────────────────────────

  void _handlePlayAudio() {
    if (_playing) return;
    setState(() => _playing = true);
    Future.delayed(const Duration(milliseconds: 1000),
            () { if (mounted) setState(() => _playing = false); });
  }

  void _handleSelectAnswer(int id, bool correct) {
    if (_selectedAnswer != null) return;
    setState(() => _selectedAnswer = id);

    // Animate progress to 100 %
    _progressAnim = Tween<double>(begin: 0.33, end: 1.0)
        .animate(CurvedAnimation(parent: _progressCtrl, curve: Curves.easeOut));
    _progressCtrl.forward(from: 0);

    if (correct) {
      Future.delayed(const Duration(milliseconds: 1500),
              () { if (mounted) widget.onComplete(); });
    }
  }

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
            progressAnim: _progressAnim,
            progressCtrl: _progressCtrl,
          ),

          // Content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
              child: Column(
                children: [
                  // Parrot character
                  FadeTransition(
                    opacity: _charOpacity,
                    child: SlideTransition(
                      position: _charSlide,
                      child: const _CharacterBlock(),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Audio button
                  ScaleTransition(
                    scale: _btnScale,
                    child: _AudioButton(
                      playing: _playing,
                      pulseAnim: _btnPulse,
                      onTap: _handlePlayAudio,
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Question prompt
                  const Text(
                    _prompt,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Answer grid
                  _AnswerGrid(
                    options: _options,
                    selectedAnswer: _selectedAnswer,
                    onSelect: _handleSelectAnswer,
                  ),
                ],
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
  final Animation<double> progressAnim;
  final AnimationController progressCtrl;

  const _StickyHeader({
    required this.onBack,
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
            Padding(
              padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: onBack,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.arrow_back_ios_new_rounded,
                          size: 22, color: Color(0xFF6366F1)),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'Sound Games 🎧',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF333333),
                      ),
                    ),
                  ),
                  const SizedBox(width: 40),
                ],
              ),
            ),
            AnimatedBuilder(
              animation: progressAnim,
              builder: (_, __) => LinearProgressIndicator(
                value: progressAnim.value,
                minHeight: 4,
                backgroundColor: const Color(0xFFE5E7EB),
                valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF6366F1)),
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE5E7EB)),
          ],
        ),
      ),
    );
  }
}

// ─── _CharacterBlock ─────────────────────────────────────────────────────────

class _CharacterBlock extends StatelessWidget {
  const _CharacterBlock();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text('🦜', style: TextStyle(fontSize: 72)),
        const SizedBox(height: 12),
        Container(
          padding:
          const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Text(
            'Listen closely!',
            style: TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
          ),
        ),
      ],
    );
  }
}

// ─── _AudioButton ─────────────────────────────────────────────────────────────

class _AudioButton extends StatefulWidget {
  final bool playing;
  final Animation<double> pulseAnim;
  final VoidCallback onTap;

  const _AudioButton({
    required this.playing,
    required this.pulseAnim,
    required this.onTap,
  });

  @override
  State<_AudioButton> createState() => _AudioButtonState();
}

class _AudioButtonState extends State<_AudioButton> {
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: widget.playing
                  ? [const Color(0xFFF59E0B), const Color(0xFFD97706)]
                  : [const Color(0xFF6366F1), const Color(0xFF8B5CF6)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.playing
                    ? const Color(0x99F59E0B)
                    : const Color(0x666366F1),
                blurRadius: widget.playing ? 40 : 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: widget.playing
              ? AnimatedBuilder(
            animation: widget.pulseAnim,
            builder: (_, __) => Transform.scale(
              scale: widget.pulseAnim.value,
              child: const Icon(Icons.volume_up_rounded,
                  size: 52, color: Colors.white),
            ),
          )
              : const Icon(Icons.volume_up_rounded,
              size: 52, color: Colors.white),
        ),
      ),
    );
  }
}

// ─── _AnswerGrid ──────────────────────────────────────────────────────────────

class _AnswerGrid extends StatelessWidget {
  final List<_AnswerOption> options;
  final int? selectedAnswer;
  final void Function(int id, bool correct) onSelect;

  const _AnswerGrid({
    required this.options,
    required this.selectedAnswer,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.0,
      children: options.asMap().entries.map((entry) {
        return _AnswerCard(
          option: entry.value,
          index: entry.key,
          selectedAnswer: selectedAnswer,
          onSelect: onSelect,
        );
      }).toList(),
    );
  }
}

class _AnswerCard extends StatefulWidget {
  final _AnswerOption option;
  final int index;
  final int? selectedAnswer;
  final void Function(int id, bool correct) onSelect;

  const _AnswerCard({
    required this.option,
    required this.index,
    required this.selectedAnswer,
    required this.onSelect,
  });

  @override
  State<_AnswerCard> createState() => _AnswerCardState();
}

class _AnswerCardState extends State<_AnswerCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 350));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    Future.delayed(Duration(milliseconds: widget.index * 100),
            () { if (mounted) _ctrl.forward(); });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Color get _bgColor {
    if (widget.selectedAnswer == widget.option.id) {
      return widget.option.correct
          ? const Color(0xFF10B981)
          : const Color(0xFFEF4444);
    }
    return Colors.white;
  }

  Color get _textColor {
    return widget.selectedAnswer == widget.option.id
        ? Colors.white
        : const Color(0xFF333333);
  }

  List<BoxShadow> get _shadow {
    if (widget.selectedAnswer == widget.option.id) {
      return [
        BoxShadow(
          color: widget.option.correct
              ? const Color(0x6610B981)
              : const Color(0x66EF4444),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ];
    }
    return const [
      BoxShadow(
        color: Color(0x14000000),
        blurRadius: 8,
        offset: Offset(0, 2),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isSelected = widget.selectedAnswer != null;

    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: GestureDetector(
          onTapDown: isSelected
              ? null
              : (_) => setState(() => _pressed = true),
          onTapUp: isSelected
              ? null
              : (_) {
            setState(() => _pressed = false);
            widget.onSelect(widget.option.id, widget.option.correct);
          },
          onTapCancel: isSelected
              ? null
              : () => setState(() => _pressed = false),
          child: AnimatedScale(
            scale: _pressed ? 0.95 : 1.0,
            duration: const Duration(milliseconds: 100),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _bgColor,
                borderRadius: BorderRadius.circular(20),
                border: widget.selectedAnswer == widget.option.id
                    ? null
                    : Border.all(color: const Color(0xFFE5E7EB), width: 2),
                boxShadow: _shadow,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(widget.option.image,
                      style: const TextStyle(fontSize: 40)),
                  const SizedBox(height: 8),
                  Text(
                    widget.option.text,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: _textColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}