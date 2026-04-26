// lib/screens/assessment/quick_naming_screen.dart

import 'package:flutter/material.dart';

// ─── Data Model ───────────────────────────────────────────────────────────────

class _Category {
  final String id;
  final String name;
  final String emoji;
  final List<String> items;

  const _Category({
    required this.id,
    required this.name,
    required this.emoji,
    required this.items,
  });
}

// ─── QuickNamingScreen ────────────────────────────────────────────────────────

class QuickNamingScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;

  const QuickNamingScreen({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<QuickNamingScreen> createState() => _QuickNamingScreenState();
}

class _QuickNamingScreenState extends State<QuickNamingScreen>
    with TickerProviderStateMixin {
  // ── State ──────────────────────────────────────────────────────────────────
  String? _categoryId;
  bool _started = false;

  static const List<_Category> _categories = [
    _Category(
      id: 'colors',
      name: 'Colors',
      emoji: '🎨',
      items: ['🔴', '🔵', '🟢', '🟡', '🟣', '🟠'],
    ),
    _Category(
      id: 'animals',
      name: 'Animals',
      emoji: '🦁',
      items: ['🐕', '🐈', '🐘', '🦒', '🐻', '🐼'],
    ),
    _Category(
      id: 'shapes',
      name: 'Shapes',
      emoji: '⭐',
      items: ['⭐', '❤️', '⬛', '🔺', '🔷', '⚫'],
    ),
  ];

  _Category? get _selected =>
      _categories.where((c) => c.id == _categoryId).firstOrNull;

  // ── Progress animation ─────────────────────────────────────────────────────
  late AnimationController _progressCtrl;
  late Animation<double> _progressAnim;

  // ── Green light pulse ──────────────────────────────────────────────────────
  late AnimationController _lightCtrl;
  late Animation<double> _lightScale;

  // ── Waveform bars ──────────────────────────────────────────────────────────
  late List<AnimationController> _waveCtrl;
  late List<Animation<double>> _waveScale;

  // ── Ready emoji entrance ───────────────────────────────────────────────────
  late AnimationController _readyCtrl;
  late Animation<double> _readyScale;

  @override
  void initState() {
    super.initState();

    // Progress bar starts at 25 %
    _progressCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _progressAnim = Tween<double>(begin: 0.25, end: 0.25)
        .animate(CurvedAnimation(parent: _progressCtrl, curve: Curves.easeOut));

    // Green light
    _lightCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000))
      ..repeat(reverse: true);
    _lightScale = Tween<double>(begin: 1.0, end: 1.2)
        .animate(CurvedAnimation(parent: _lightCtrl, curve: Curves.easeInOut));

    // Waveform — 5 bars with staggered repeat
    _waveCtrl = List.generate(
      5,
          (i) => AnimationController(
          vsync: this, duration: const Duration(milliseconds: 500))
        ..repeat(reverse: true),
    );
    _waveScale = _waveCtrl.asMap().entries.map((e) {
      Future.delayed(Duration(milliseconds: e.key * 100),
              () { if (mounted) e.value.repeat(reverse: true); });
      return Tween<double>(begin: 0.5, end: 1.5)
          .animate(CurvedAnimation(parent: e.value, curve: Curves.easeInOut));
    }).toList();

    // Ready emoji
    _readyCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _readyScale = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _readyCtrl, curve: Curves.elasticOut));
  }

  @override
  void dispose() {
    _progressCtrl.dispose();
    _lightCtrl.dispose();
    for (final c in _waveCtrl) {
      c.dispose();
    }
    _readyCtrl.dispose();
    super.dispose();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  void _selectCategory(String id) {
    setState(() => _categoryId = id);
    _animateProgress(0.50);
    _readyCtrl.forward(from: 0);
  }

  void _handleStart() {
    setState(() => _started = true);
    _animateProgress(1.0);
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) widget.onComplete();
    });
  }

  void _animateProgress(double to) {
    final from = _progressAnim.value;
    _progressAnim = Tween<double>(begin: from, end: to)
        .animate(CurvedAnimation(parent: _progressCtrl, curve: Curves.easeOut));
    _progressCtrl.forward(from: 0);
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

          // Body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: _categoryId == null
                    ? _CategorySelection(
                  key: const ValueKey('select'),
                  categories: _categories,
                  onSelect: _selectCategory,
                )
                    : !_started
                    ? _ReadyScreen(
                  key: const ValueKey('ready'),
                  category: _selected!,
                  scaleAnim: _readyScale,
                  onStart: _handleStart,
                )
                    : _ActiveNaming(
                  key: const ValueKey('active'),
                  category: _selected!,
                  lightScale: _lightScale,
                  waveScales: _waveScale,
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
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      child: const Icon(Icons.arrow_back_ios_new_rounded,
                          size: 22, color: Color(0xFF6366F1)),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'Quick Naming ⚡',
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
                    Color(0xFFF59E0B)),
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE5E7EB)),
          ],
        ),
      ),
    );
  }
}

// ─── _CategorySelection ───────────────────────────────────────────────────────

class _CategorySelection extends StatelessWidget {
  final List<_Category> categories;
  final void Function(String) onSelect;

  const _CategorySelection({
    super.key,
    required this.categories,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text(
          'Choose what to name! 🎯',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: Color(0xFF333333),
          ),
        ),
        const SizedBox(height: 16),
        ...categories.asMap().entries.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _CategoryTile(
            category: entry.value,
            index: entry.key,
            onTap: () => onSelect(entry.value.id),
          ),
        )),
      ],
    );
  }
}

class _CategoryTile extends StatefulWidget {
  final _Category category;
  final int index;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.category,
    required this.index,
    required this.onTap,
  });

  @override
  State<_CategoryTile> createState() => _CategoryTileState();
}

class _CategoryTileState extends State<_CategoryTile>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 350));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(-0.15, 0), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    Future.delayed(Duration(milliseconds: widget.index * 100),
            () { if (mounted) _ctrl.forward(); });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cat = widget.category;
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Text(cat.emoji,
                    style: const TextStyle(fontSize: 36)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    cat.name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333),
                    ),
                  ),
                ),
                // Preview — first 3 items
                Row(
                  children: cat.items
                      .take(3)
                      .map((item) => Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(item,
                        style: const TextStyle(fontSize: 20)),
                  ))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── _ReadyScreen ─────────────────────────────────────────────────────────────

class _ReadyScreen extends StatefulWidget {
  final _Category category;
  final Animation<double> scaleAnim;
  final VoidCallback onStart;

  const _ReadyScreen({
    super.key,
    required this.category,
    required this.scaleAnim,
    required this.onStart,
  });

  @override
  State<_ReadyScreen> createState() => _ReadyScreenState();
}

class _ReadyScreenState extends State<_ReadyScreen> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 32),

        // Category emoji entrance
        ScaleTransition(
          scale: widget.scaleAnim,
          child: Text(widget.category.emoji,
              style: const TextStyle(fontSize: 72)),
        ),
        const SizedBox(height: 20),

        Text(
          'Get Ready!',
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: Color(0xFF333333),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Name each ${widget.category.name.toLowerCase()} as fast as you can when you see the green light!',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, color: Color(0xFF6B7280)),
        ),
        const SizedBox(height: 28),

        // Start button
        GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) {
            setState(() => _pressed = false);
            widget.onStart();
          },
          onTapCancel: () => setState(() => _pressed = false),
          child: AnimatedScale(
            scale: _pressed ? 0.95 : 1.0,
            duration: const Duration(milliseconds: 100),
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 36, vertical: 16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF10B981), Color(0xFF059669)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                "I'm Ready!",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── _ActiveNaming ────────────────────────────────────────────────────────────

class _ActiveNaming extends StatefulWidget {
  final _Category category;
  final Animation<double> lightScale;
  final List<Animation<double>> waveScales;

  const _ActiveNaming({
    super.key,
    required this.category,
    required this.lightScale,
    required this.waveScales,
  });

  @override
  State<_ActiveNaming> createState() => _ActiveNamingState();
}

class _ActiveNamingState extends State<_ActiveNaming>
    with SingleTickerProviderStateMixin {
  late AnimationController _fadeCtrl;
  late Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _fade = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));
    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: Column(
        children: [
          // Green light
          const SizedBox(height: 8),
          AnimatedBuilder(
            animation: widget.lightScale,
            builder: (_, __) => Transform.scale(
              scale: widget.lightScale.value,
              child: Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  color: Color(0xFF10B981),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xCC10B981),
                      blurRadius: 40,
                      spreadRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'GO! Name them all!',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Color(0xFF10B981),
            ),
          ),
          const SizedBox(height: 24),

          // Items grid — 3 columns
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            children: widget.category.items.asMap().entries.map((entry) {
              return _ItemCard(emoji: entry.value, index: entry.key);
            }).toList(),
          ),
          const SizedBox(height: 28),

          // Waveform
          const Icon(Icons.mic_rounded,
              size: 40, color: Color(0xFFEF4444)),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: widget.waveScales.map((anim) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: AnimatedBuilder(
                  animation: anim,
                  builder: (_, __) => Transform.scale(
                    scaleY: anim.value,
                    child: Container(
                      width: 6,
                      height: 20,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          const Text(
            'Recording your voice...',
            style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
          ),
        ],
      ),
    );
  }
}

class _ItemCard extends StatefulWidget {
  final String emoji;
  final int index;
  const _ItemCard({required this.emoji, required this.index});

  @override
  State<_ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends State<_ItemCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _scale = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut));
    Future.delayed(Duration(milliseconds: widget.index * 80),
            () { if (mounted) _ctrl.forward(); });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Container(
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
        child: Center(
          child: Text(widget.emoji,
              style: const TextStyle(fontSize: 44)),
        ),
      ),
    );
  }
}