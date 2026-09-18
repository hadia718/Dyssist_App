// lib/widgets/sound_detective_tools_widget.dart
//
// The tool panel below the Evidence Board. Per the design doc's three
// named tools:
//   Scanner    — counting/segmenting (Level 1 counting, Level 2
//                scanning, Level 3 structural scan). A free-position
//                "scatter" canvas: the child drags a block from the
//                tray and drops it ANYWHERE on the board, one per
//                sound heard — no fixed slots, no grid, so it never
//                gives away the answer and it isn't just tapping.
//                Dragging is required (no tap-to-place) — that's a
//                deliberate choice, not an oversight.
//   Extraction — deletion (removes a tile, handled on the Evidence
//                Board itself).
//   Swap       — substitution: candidates here are real draggable Lego
//                bricks the child drags into the lifted slot on the
//                Evidence Board (tap-to-place still works there too,
//                as an accessibility fallback for that specific task).
// Isolation doesn't use a distinct tool — the child just taps the
// Evidence Board directly, so this widget only shows the instruction +
// audio replay for that mode.

import 'dart:math';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum SdToolMode { counting, isolation, deletion, substitution }

const List<Color> _kBlockColors = [
  Color(0xFFE86B6B),
  Color(0xFFE8B15D),
  Color(0xFF5DA9E8),
  Color(0xFF6BC77E),
  Color(0xFFB07DE0),
];

// ═══════════════════════════════════════════════════════════════════
// WORD -> EMOJI FALLBACK
// ═══════════════════════════════════════════════════════════════════
//
// A small curated word -> emoji lookup, used purely as a reward visual
// when the counting/scanning "Check My Count" answer is correct. The
// `words.image_url` column is the real, intended source for this (see
// the Phoneme & Word Bank Database doc) but it's nullable and mostly
// unpopulated for this activity's word banks today — this map is a
// local, best-effort fallback so the reveal always shows SOMETHING
// recognisable, not a placeholder. It only needs to cover common
// CVC/blend/digraph/cluster words; anything missing falls back to a
// generic celebratory icon in the caller.

const Map<String, String> _kWordEmoji = {
  // Level 1 — pure CVC
  'cat': '🐱', 'dog': '🐶', 'sun': '☀️', 'box': '📦', 'pig': '🐷',
  'hen': '🐔', 'top': '🔝', 'map': '🗺️', 'net': '🥅', 'mud': '🟤',
  'rat': '🐀', 'hat': '👒', 'bat': '🦇', 'mat': '🧎', 'dig': '⛏️',
  'fun': '🎉', 'hop': '🐰', 'tap': '🚰', 'wet': '💧', 'bud': '🌱',
  'sat': '🪑', 'bed': '🛏️', 'bus': '🚌', 'cup': '☕', 'pen': '🖊️',
  'pan': '🍳', 'jam': '🍓', 'log': '🪵', 'jug': '🏺', 'fox': '🦊',
  'bag': '👜', 'bug': '🐛', 'fan': '🌀', 'gem': '💎', 'hut': '🛖',
  'kit': '🧰', 'lid': '🫙', 'mop': '🧹', 'nut': '🥜', 'pin': '📌',
  'pot': '🍲', 'web': '🕸️', 'yak': '🐃', 'zip': '🤐', 'six': '6️⃣',

  // Level 2 — blends & digraphs
  'ship': '🚢', 'chip': '🍟', 'fish': '🐟', 'shop': '🏪', 'frog': '🐸',
  'crab': '🦀', 'drum': '🥁', 'trip': '🧳', 'flag': '🚩', 'clap': '👏',
  'plan': '📝', 'swim': '🏊', 'snail': '🐌', 'sled': '🛷', 'grape': '🍇',
  'plum': '🍑', 'clock': '🕐', 'bench': '🪑', 'thumb': '👍', 'moth': '🦋',
  'chin': '🧑', 'shell': '🐚', 'brush': '🖌️', 'truck': '🚚', 'stick': '🥢',
  'skunk': '🦨', 'chest': '📦', 'shrimp': '🦐', 'chick': '🐥',

  // Level 3 — complex clusters & multisyllabic
  'stamp': '📮', 'drift': '🍃', 'splash': '💦', 'nest': '🪺', 'milk': '🥛',
  'lamp': '💡', 'wind': '🌬️', 'desk': '🪑', 'spring': '🌸', 'string': '🧵',
  'glass': '🥛', 'squid': '🦑', 'quilt': '🛏️', 'squint': '😑', 'stump': '🪵',
  'twist': '🌀', 'crust': '🍞', 'grasp': '✋', 'blast': '💥', 'print': '🖨️',
  'spoon': '🥄', 'crown': '👑', 'brain': '🧠', 'planet': '🪐', 'basket': '🧺',
  'candle': '🕯️', 'rabbit': '🐇', 'window': '🪟', 'pencil': '✏️', 'monster': '👾',
};

/// Best-effort lookup, case/whitespace tolerant. Returns null if the
/// word isn't in the curated set — caller should show a generic
/// celebration icon instead.
String? _lookupWordEmoji(String wordText) {
  final key = wordText.trim().toLowerCase();
  return _kWordEmoji[key];
}

class SoundDetectiveToolsWidget extends StatelessWidget {
  final SdToolMode mode;
  final VoidCallback onPlayPressed;
  final bool isPlaying;

  // Counting-only
  final int countedSoFar;
  final int totalSounds;
  final VoidCallback? onCheckPressed;
  final VoidCallback? onResetCount;
  final VoidCallback? onAddBlock; // fires once per accepted drop
  final String? targetWordText; // for the correct-answer reveal
  final String? targetImageUrl; // real DB image, when one exists

  // Substitution-only
  final List<String> candidateGraphemes;
  final void Function(String grapheme)? onCandidateTap;
  final String? disabledCandidate; // briefly disabled right after a wrong drop/tap

  const SoundDetectiveToolsWidget({
    super.key,
    required this.mode,
    required this.onPlayPressed,
    this.isPlaying = false,
    this.countedSoFar = 0,
    this.totalSounds = 0,
    this.onCheckPressed,
    this.onResetCount,
    this.onAddBlock,
    this.targetWordText,
    this.targetImageUrl,
    this.candidateGraphemes = const [],
    this.onCandidateTap,
    this.disabledCandidate,
  });

  static const Color _ink = Color(0xFF223047);
  static const Color _cyan = Color(0xFF5DD8E8);
  static const Color _amber = Color(0xFFE8B15D);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _toolBadge(),
        const SizedBox(height: 14),
        _playButton(),
        const SizedBox(height: 16),
        if (mode == SdToolMode.counting)
          _ScatterBuildArea(
            countedSoFar: countedSoFar,
            totalSounds: totalSounds,
            onAddBlock: onAddBlock,
            onCheckPressed: onCheckPressed,
            onResetCount: onResetCount,
            targetWordText: targetWordText,
            targetImageUrl: targetImageUrl,
          ),
        if (mode == SdToolMode.substitution) _substitutionCandidates(),
      ],
    );
  }

  Widget _toolBadge() {
    late final String label;
    late final IconData icon;
    late final Color color;
    switch (mode) {
      case SdToolMode.counting:
        label = 'Scanner Tool — drag a block for every sound you hear';
        icon = Icons.search_rounded;
        color = _cyan;
        break;
      case SdToolMode.isolation:
        label = 'Which sound do you hear first? Tap its tile.';
        icon = Icons.hearing_rounded;
        color = _cyan;
        break;
      case SdToolMode.deletion:
        label = 'Extraction Tool — tap the tile to remove it';
        icon = Icons.content_cut_rounded;
        color = _amber;
        break;
      case SdToolMode.substitution:
        label = 'Swap Tool — drag in the new evidence block';
        icon = Icons.swap_horiz_rounded;
        color = _amber;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: AppRadius.chipRadius,
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: color,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                fontFamily: 'OpenDyslexic',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _playButton() {
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonRadius),
        elevation: 0,
      ),
      onPressed: isPlaying ? null : onPlayPressed,
      icon: Icon(isPlaying ? Icons.volume_up_rounded : Icons.play_arrow_rounded),
      label: Text(isPlaying ? 'Listening…' : 'Play the Word'),
    );
  }

  // ── Substitution: draggable candidate bricks ────────────────────

  Widget _substitutionCandidates() {
    return Wrap(
      spacing: 14,
      runSpacing: 14,
      alignment: WrapAlignment.center,
      children: candidateGraphemes.map((g) {
        final disabled = disabledCandidate == g;
        final brick = _CandidateBrick(grapheme: g);
        return AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: disabled ? 0.4 : 1.0,
          child: Draggable<String>(
            data: g,
            feedback: Material(
              color: Colors.transparent,
              child: Transform.scale(scale: 1.12, child: brick),
            ),
            childWhenDragging: Opacity(opacity: 0.3, child: brick),
            child: GestureDetector(
              onTap: disabled ? null : () => onCandidateTap?.call(g),
              child: brick,
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// SCATTER BUILD AREA — the counting/scanning interaction
// ═══════════════════════════════════════════════════════════════════

/// A free-position drop canvas: the child drags a block from the tray
/// and drops it anywhere inside — no grid, no fixed slots. Local state
/// (`_positions`) tracks exactly where each block landed purely for
/// the scatter visual; `widget.countedSoFar` (owned by the screen) is
/// still the one true count that scoring is based on — this widget
/// just mirrors it 1:1 on every accepted drop.
class _ScatterBuildArea extends StatefulWidget {
  final int countedSoFar;
  final int totalSounds;
  final VoidCallback? onAddBlock;
  final VoidCallback? onCheckPressed;
  final VoidCallback? onResetCount;
  final String? targetWordText;
  final String? targetImageUrl;

  const _ScatterBuildArea({
    required this.countedSoFar,
    required this.totalSounds,
    required this.onAddBlock,
    required this.onCheckPressed,
    required this.onResetCount,
    required this.targetWordText,
    required this.targetImageUrl,
  });

  @override
  State<_ScatterBuildArea> createState() => _ScatterBuildAreaState();
}

class _ScatterBuildAreaState extends State<_ScatterBuildArea> {
  static const Color _ink = Color(0xFF223047);
  static const Color _cyan = Color(0xFF5DD8E8);
  static const double _blockSize = 48;
  static const double _areaHeight = 190;

  final GlobalKey _areaKey = GlobalKey();
  final List<Offset> _positions = [];
  final List<double> _rotations = [];
  final Random _rand = Random();
  bool _celebrating = false;

  @override
  void didUpdateWidget(covariant _ScatterBuildArea old) {
    super.didUpdateWidget(old);
    // The screen zeroes countedSoFar both on "Start Over" and when a
    // new item loads — either way, the scattered blocks (and any
    // reveal in progress) should clear right along with it.
    if (old.countedSoFar != 0 && widget.countedSoFar == 0) {
      setState(() {
        _positions.clear();
        _rotations.clear();
        _celebrating = false;
      });
    }
  }

  // Deliberately NOT tied to the correct answer — the child decides
  // when they're done, including overshooting. Only "Check My Count"
  // should ever reveal whether the count was right. This is just a
  // generous sanity cap so the canvas can't be spammed indefinitely
  // (must match the identical cap in the screen's _onCountingTileTap,
  // or the widget's local block count and the screen's real count
  // would drift out of sync).
  static const int _kMaxBlocksPerRound = 10;

  bool get _full => _positions.length >= _kMaxBlocksPerRound;

  void _handleDrop(DragTargetDetails<String> details) {
    if (_full) return;
    final box = _areaKey.currentContext?.findRenderObject() as RenderBox?;
    Offset local;
    if (box != null && box.hasSize) {
      final raw = box.globalToLocal(details.offset);
      final maxX = (box.size.width - _blockSize).clamp(0.0, double.infinity);
      final maxY = (box.size.height - _blockSize).clamp(0.0, double.infinity);
      local = Offset(raw.dx.clamp(0.0, maxX), raw.dy.clamp(0.0, maxY));
    } else {
      local = Offset(20 + _rand.nextDouble() * 40, 20 + _rand.nextDouble() * 40);
    }
    setState(() {
      _positions.add(local);
      _rotations.add((_rand.nextDouble() - 0.5) * 0.5);
    });
    widget.onAddBlock?.call();
  }

  void _handleCheck() {
    // Mirrors the screen's own correctness check exactly (same two
    // numbers) — safe to compute locally just to decide whether to
    // play the reveal; the screen still does the real scoring/logging.
    if (widget.countedSoFar == widget.totalSounds && widget.totalSounds > 0) {
      setState(() => _celebrating = true);
    }
    widget.onCheckPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        DragTarget<String>(
          onWillAcceptWithDetails: (details) => !_full,
          onAcceptWithDetails: _handleDrop,
          builder: (context, candidateData, rejectedData) {
            final hovering = candidateData.isNotEmpty;
            return Container(
              key: _areaKey,
              width: double.infinity,
              height: _areaHeight,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: hovering ? _cyan.withOpacity(0.12) : Colors.white,
                borderRadius: AppRadius.cardRadius,
                border: Border.all(color: hovering ? _cyan : AppColors.border, width: hovering ? 2.2 : 1.4),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final areaSize = Size(constraints.maxWidth, constraints.maxHeight);
                  return Stack(
                    children: [
                      if (_positions.isEmpty && !_celebrating)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              'Drag a block anywhere here for every sound you hear',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.bodySmall,
                            ),
                          ),
                        ),
                      if (!_celebrating)
                        ..._positions.asMap().entries.map((entry) {
                          final i = entry.key;
                          final pos = entry.value;
                          return Positioned(
                            left: pos.dx,
                            top: pos.dy,
                            child: Transform.rotate(
                              angle: _rotations[i],
                              child: _LandedBlock(
                                key: ValueKey('scatter-$i'),
                                color: _kBlockColors[i % _kBlockColors.length],
                              ),
                            ),
                          );
                        }),
                      if (_celebrating)
                        _MorphReveal(
                          blockStartPositions: List.of(_positions),
                          blockRotations: List.of(_rotations),
                          areaSize: areaSize,
                          wordText: widget.targetWordText,
                          imageUrl: widget.targetImageUrl,
                        ),
                    ],
                  );
                },
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        Text(
          widget.countedSoFar == 0 ? '' : '${widget.countedSoFar} block${widget.countedSoFar == 1 ? '' : 's'} placed',
          style: const TextStyle(color: _ink, fontWeight: FontWeight.w600, fontSize: 13, fontFamily: 'OpenDyslexic'),
        ),
        const SizedBox(height: 16),
        _tray(),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton(
              onPressed: widget.countedSoFar == 0 ? null : widget.onResetCount,
              child: const Text('Start Over'),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _cyan,
                foregroundColor: _ink,
                shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonRadius),
                elevation: 0,
              ),
              onPressed: widget.countedSoFar == 0 ? null : _handleCheck,
              child: const Text('Check My Count'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _tray() {
    final piece = _TrayBlock(color: _kBlockColors[_positions.length % _kBlockColors.length]);

    if (_full) {
      // Visibly done, not just silently unresponsive — the child can
      // SEE the tray is finished rather than dragging into nothing.
      return Opacity(
        opacity: 0.4,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            piece,
            const Positioned(
              right: -4,
              bottom: 2,
              child: Icon(Icons.check_circle_rounded, color: Color(0xFF3F8F5C), size: 22),
            ),
          ],
        ),
      );
    }

    // Drag only, deliberately — no tap-to-place fallback here. The
    // physical drag IS the "count the sound" action for this tool.
    return Draggable<String>(
      data: 'block',
      feedback: Material(color: Colors.transparent, child: Transform.scale(scale: 1.1, child: piece)),
      childWhenDragging: Opacity(opacity: 0.35, child: piece),
      child: piece,
    );
  }
}

/// Once the count is confirmed correct, the scattered blocks don't just
/// vanish and get replaced — they visibly fly inward to the center,
/// shrinking and un-rotating as they go, and as they converge the
/// picture of the word scales up in the same spot. The blocks becoming
/// the picture is the point, not two separate things happening near
/// each other.
class _MorphReveal extends StatefulWidget {
  final List<Offset> blockStartPositions;
  final List<double> blockRotations;
  final Size areaSize;
  final String? wordText;
  final String? imageUrl;

  const _MorphReveal({
    required this.blockStartPositions,
    required this.blockRotations,
    required this.areaSize,
    required this.wordText,
    required this.imageUrl,
  });

  @override
  State<_MorphReveal> createState() => _MorphRevealState();
}

class _MorphRevealState extends State<_MorphReveal> with SingleTickerProviderStateMixin {
  static const double _blockSize = 38;
  static const double _pictureSize = 86;

  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final center = Offset(
      (widget.areaSize.width / 2) - (_blockSize / 2),
      (widget.areaSize.height / 2) - (_blockSize / 2),
    );
    final pictureCenter = Offset(
      (widget.areaSize.width / 2) - (_pictureSize / 2),
      (widget.areaSize.height / 2) - (_pictureSize / 2) - 8,
    );

    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        // Phase 1 (0.0 - 0.55): blocks fly to the center, shrinking and
        // un-rotating as they converge.
        final convergeT = Curves.easeInCubic.transform((t / 0.55).clamp(0.0, 1.0));
        // Blocks fade out right as they finish converging.
        final blockOpacity = (1 - ((t - 0.42) / 0.18)).clamp(0.0, 1.0);
        // Phase 2 (0.45 - 1.0): the picture pops in on top, right where
        // the blocks just merged.
        final revealT = Curves.easeOutBack.transform(((t - 0.45) / 0.55).clamp(0.0, 1.0));

        return Stack(
          children: [
            if (blockOpacity > 0)
              ...List.generate(widget.blockStartPositions.length, (i) {
                final pos = Offset.lerp(widget.blockStartPositions[i], center, convergeT)!;
                final scale = 1.0 - (convergeT * 0.65);
                final angle = widget.blockRotations[i] * (1 - convergeT);
                return Positioned(
                  left: pos.dx,
                  top: pos.dy,
                  child: Opacity(
                    opacity: blockOpacity,
                    child: Transform.rotate(
                      angle: angle,
                      child: Transform.scale(
                        scale: scale,
                        child: _LegoBrick(
                          color: _kBlockColors[i % _kBlockColors.length],
                          width: _blockSize,
                          height: _blockSize,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            if (revealT > 0)
              Positioned(
                left: pictureCenter.dx,
                top: pictureCenter.dy,
                child: Opacity(
                  opacity: revealT.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: 0.4 + (revealT * 0.6),
                    child: _RewardContent(wordText: widget.wordText, imageUrl: widget.imageUrl),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The actual "picture of the word" payoff content — static (no
/// animation of its own); _MorphReveal drives its scale/opacity as
/// part of the block-convergence choreography above. Prefers a real DB
/// image when one exists (`words.image_url`), falls back to a curated
/// emoji, and falls back again to a generic celebration if neither is
/// there.
class _RewardContent extends StatelessWidget {
  final String? wordText;
  final String? imageUrl;
  const _RewardContent({this.wordText, this.imageUrl});

  @override
  Widget build(BuildContext context) {
    final emoji = wordText == null ? null : _lookupWordEmoji(wordText!);
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasImage)
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              imageUrl!,
              width: 86,
              height: 86,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => Text(emoji ?? '🎉', style: const TextStyle(fontSize: 58)),
            ),
          )
        else
          Text(emoji ?? '🎉', style: const TextStyle(fontSize: 58)),
        if (wordText != null) ...[
          const SizedBox(height: 8),
          Text(
            wordText!.toUpperCase(),
            style: const TextStyle(
              color: Color(0xFF223047),
              fontWeight: FontWeight.bold,
              fontSize: 16,
              fontFamily: 'OpenDyslexic',
            ),
          ),
        ],
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// SHARED LEGO-BRICK VISUALS
// ═══════════════════════════════════════════════════════════════════

/// A little Lego-brick silhouette (two studs on top) — the shared look
/// used for the tray piece, the landed build-line blocks, and the
/// substitution candidates, so every draggable piece in the game reads
/// as the same kind of physical object.
class _LegoBrick extends StatelessWidget {
  final Color color;
  final Widget? label;
  final double width;
  final double height;

  const _LegoBrick({required this.color, this.label, this.width = 48, this.height = 48});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        Positioned(
          top: -6,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _stud(),
              const SizedBox(width: 8),
              _stud(),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(9),
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 4, offset: Offset(0, 2))],
            ),
            alignment: Alignment.center,
            child: label,
          ),
        ),
      ],
    );
  }

  Widget _stud() {
    return Container(
      width: 11,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        border: Border.all(color: Colors.black.withOpacity(0.15)),
      ),
    );
  }
}

class _TrayBlock extends StatelessWidget {
  final Color color;
  const _TrayBlock({required this.color});

  @override
  Widget build(BuildContext context) {
    // A little stack of blocks to read as "an ever-ready pile", plus a
    // drag hint icon — it never visually depletes, since counting
    // isn't about inventory, just about acting once per sound heard.
    return SizedBox(
      width: 64,
      height: 70,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(bottom: 0, child: Opacity(opacity: 0.35, child: _LegoBrick(color: color, width: 44, height: 40))),
          Positioned(bottom: 6, child: _LegoBrick(color: color, width: 48, height: 44)),
          const Positioned(
            top: 0,
            child: Icon(Icons.open_with_rounded, size: 16, color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _LandedBlock extends StatefulWidget {
  final Color color;
  const _LandedBlock({super.key, required this.color});

  @override
  State<_LandedBlock> createState() => _LandedBlockState();
}

class _LandedBlockState extends State<_LandedBlock> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
    _scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.3, end: 1.15), weight: 60),
      TweenSequenceItem(tween: Tween(begin: 1.15, end: 1.0), weight: 40),
    ]).animate(CurvedAnimation(parent: _c, curve: Curves.easeOut));
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: _LegoBrick(color: widget.color, width: 38, height: 38),
    );
  }
}

class _CandidateBrick extends StatelessWidget {
  final String grapheme;
  const _CandidateBrick({required this.grapheme});

  static const Color _ink = Color(0xFF223047);
  static const Color _amber = Color(0xFFE8B15D);

  @override
  Widget build(BuildContext context) {
    return _LegoBrick(
      color: _amber,
      width: 54,
      height: 58,
      label: Text(
        grapheme.toUpperCase(),
        style: const TextStyle(color: _ink, fontSize: 22, fontWeight: FontWeight.bold, fontFamily: 'OpenDyslexic'),
      ),
    );
  }
}