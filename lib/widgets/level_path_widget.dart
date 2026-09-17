// lib/widgets/level_path_widget.dart
//
// The "journey to the destination" level-select visual, shared across
// activities: a traveler walks down a winding vertical track past three
// stops of increasing difficulty to reach a destination at the bottom.
// Originally built for Monster Names (warrior vs. growing monsters →
// castle) and generalized so other games (e.g. Beat Your Score: reader vs.
// a lost girl → home) can reuse the exact same track, dashed-line,
// idle-bob, and lock/defeat visuals instead of duplicating them. Compact
// enough that all 5 stops fit on a typical mobile screen without
// scrolling.
//
// Character art:
//  - Warrior: "Girl Knight Character Asset" by JumpButton
//    (jumpbutton.itch.io/girlknightasset) — free, commercial use allowed,
//    CREDIT REQUIRED for commercial use (per the pack's license).
//  - Beat Your Score's girl: cropped idle frame from "Cozy pixel NPC|
//    character sprite pack [32x48]" by Mai (ghostwithkelp.itch.io/
//    cozy-pixel-npc-cottage-core-girl). No explicit license/commercial
//    terms are stated on the pack's page — used here per explicit
//    instruction, credited regardless.
//  - Beat Your Score's home: "Pixel Houses Pack2 (32x32) – Free" by
//    Vitalyez (vitalyez.itch.io/pixel-houses-pack2-32x32-free) — free for
//    personal and commercial use.
//  - Everything else (monsters, castle, weapon, flower trail icons):
//    hand-drawn pixel icons, not downloaded assets. Downloaded sprites for
//    these were drawn at a much lower native resolution than the
//    warrior's, so they looked blurry once scaled up to match her — these
//    are drawn at a comparable resolution and in the app's own color
//    palette for a crisp look across every sprite.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const List<String> monsterNamesAssets = [
  'assets/images/monster_names_slime.png',
  'assets/images/monster_names_crab.png',
  'assets/images/monster_names_skeleton.png',
];
const String warriorAsset = 'assets/images/monster_names_warrior.png';
const String castleAsset = 'assets/images/monster_names_castle.png';
const String weaponAsset = 'assets/images/monster_names_weapon.png';

TextStyle gameFont({
  required double size,
  FontWeight weight = FontWeight.w600,
  Color color = const Color(0xFF333333),
}) =>
    GoogleFonts.fredoka(fontSize: size, fontWeight: weight, color: color);

class LevelPathWidget extends StatelessWidget {
  final int unlockedLevel;
  final int maxLevel;
  final void Function(int level) onSelectLevel;

  /// Per-level stop icon (defaults to Monster Names' 3 monsters).
  final List<String> stopAssets;
  final List<double> stopSizes;

  /// The icon walking the track (defaults to the warrior).
  final String travelerAsset;
  final String travelerLabel;

  /// The icon/label at the end of the track (defaults to the castle).
  final String destinationAsset;
  final String destinationLabel;
  final String destinationReachedLabel;
  final double destinationWidth;
  final double destinationHeight;

  const LevelPathWidget({
    super.key,
    required this.unlockedLevel,
    required this.onSelectLevel,
    this.maxLevel = 3,
    this.stopAssets = monsterNamesAssets,
    this.stopSizes = const [52, 52, 52],
    this.travelerAsset = warriorAsset,
    this.travelerLabel = 'You',
    this.destinationAsset = castleAsset,
    this.destinationLabel = 'Castle',
    this.destinationReachedLabel = 'You made it!',
    this.destinationWidth = 96,
    this.destinationHeight = 130,
  });

  static const List<String> _bandLabels = ['5-6', '7-8', '9-10'];

  @override
  Widget build(BuildContext context) {
    final allPassed = unlockedLevel > maxLevel;
    final width = MediaQuery.sizeOf(context).width;
    final centerX = width / 2;
    const spacingY = 104.0;
    const topPad = 16.0;
    const bottomPad = 90.0; // room for the destination icon + label
    final zig = (width * 0.2).clamp(45.0, 85.0);

    // Node 0 = traveler/start, nodes 1..maxLevel = levels, last = destination.
    final xOffsets = <double>[0];
    for (int i = 1; i <= maxLevel; i++) {
      xOffsets.add(i.isOdd ? -zig : zig);
    }
    xOffsets.add(0);

    final points = List.generate(
      xOffsets.length,
          (i) => Offset(centerX + xOffsets[i], topPad + spacingY * i),
    );
    final canvasHeight = topPad + spacingY * (points.length - 1) + bottomPad;
    final litSegments = unlockedLevel.clamp(0, points.length - 1);

    // How much room each node's artwork takes around its centre. The track is
    // trimmed by this at both ends of every segment, so a dashed line stops at
    // the edge of a node instead of running through it. It only ever showed on
    // the destination because the level stops are opaque circles that hid it.
    final clearances = <double>[
      32, // the traveler
      for (int i = 0; i < maxLevel; i++) stopSizes[i] / 2 + 12,
      // The destination is a tall image, and the track arrives from above, so
      // its height is what has to be cleared, not its width.
      destinationHeight / 2 + 8,
    ];

    return SizedBox(
      width: width,
      height: canvasHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CustomPaint(
            size: Size(width, canvasHeight),
            painter: _TrackPainter(
              points: points,
              litSegments: litSegments,
              clearances: clearances,
            ),
          ),
          _node(points[0], 56,
              _Traveler(assetPath: travelerAsset, label: travelerLabel)),
          for (int level = 1; level <= maxLevel; level++)
            _node(
              points[level],
              stopSizes[level - 1] + 40,
              _TrackStop(
                level: level,
                assetPath: stopAssets[level - 1],
                size: stopSizes[level - 1],
                band: _bandLabels[level - 1],
                state: level < unlockedLevel
                    ? _StopState.defeated
                    : level == unlockedLevel
                    ? _StopState.current
                    : _StopState.locked,
                onTap: level <= unlockedLevel ? () => onSelectLevel(level) : null,
              ),
            ),
          _node(
            points.last,
            destinationWidth + 34,
            _Destination(
              reached: allPassed,
              assetPath: destinationAsset,
              width: destinationWidth,
              height: destinationHeight,
              label: destinationLabel,
              reachedLabel: destinationReachedLabel,
            ),
          ),
        ],
      ),
    );
  }

  Widget _node(Offset point, double boxSize, Widget child) {
    return Positioned(
      left: point.dx - boxSize / 2,
      top: point.dy - boxSize / 2,
      width: boxSize,
      child: Center(child: child),
    );
  }
}

class _TrackPainter extends CustomPainter {
  final List<Offset> points;
  final int litSegments;

  /// Radius of each node's artwork, used to keep the track from being drawn
  /// underneath it.
  final List<double> clearances;

  _TrackPainter({
    required this.points,
    required this.litSegments,
    required this.clearances,
  });

  double _clearance(int i) =>
      i < clearances.length ? clearances[i] : 0;

  @override
  void paint(Canvas canvas, Size size) {
    for (int i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final total = (b - a).distance;
      if (total == 0) continue;

      final dir = Offset((b.dx - a.dx) / total, (b.dy - a.dy) / total);
      final from = _clearance(i);
      final to = total - _clearance(i + 1);
      // Nodes closer together than their own artwork: draw nothing rather
      // than a line running backwards through both of them.
      if (to <= from) continue;

      final lit = i < litSegments;
      _drawDashedSegment(
        canvas,
        a + dir * from,
        a + dir * to,
        lit ? const Color(0xFF6366F1) : const Color(0xFFC7CBF5),
      );
    }
  }

  void _drawDashedSegment(Canvas canvas, Offset a, Offset b, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    const dashLen = 9.0;
    const gapLen = 8.0;
    final total = (b - a).distance;
    if (total == 0) return;
    final dir = Offset((b.dx - a.dx) / total, (b.dy - a.dy) / total);
    double covered = 0;
    while (covered < total) {
      final segEnd = (covered + dashLen).clamp(0.0, total);
      canvas.drawLine(a + dir * covered, a + dir * segEnd, paint);
      covered += dashLen + gapLen;
    }
  }

  @override
  bool shouldRepaint(covariant _TrackPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.litSegments != litSegments;
}

enum _StopState { defeated, current, locked }

class _Traveler extends StatefulWidget {
  final String assetPath;
  final String label;
  const _Traveler({required this.assetPath, required this.label});

  @override
  State<_Traveler> createState() => _TravelerState();
}

class _TravelerState extends State<_Traveler> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, -3 * _controller.value),
          child: child,
        );
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 34,
            height: 46,
            child: Image(
              image: AssetImage(widget.assetPath),
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
            ),
          ),
          Text(widget.label, style: gameFont(size: 10, color: const Color(0xFF6B7280))),
        ],
      ),
    );
  }
}

class _TrackStop extends StatefulWidget {
  final int level;
  final String assetPath;
  final double size;
  final String band;
  final _StopState state;
  final VoidCallback? onTap;

  const _TrackStop({
    required this.level,
    required this.assetPath,
    required this.size,
    required this.band,
    required this.state,
    required this.onTap,
  });

  @override
  State<_TrackStop> createState() => _TrackStopState();
}

class _TrackStopState extends State<_TrackStop>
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

  @override
  Widget build(BuildContext context) {
    final locked = widget.state == _StopState.locked;
    final defeated = widget.state == _StopState.defeated;
    final size = widget.size;

    return GestureDetector(
      onTap: widget.onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Container(
                width: size + 20,
                height: size + 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.state == _StopState.current
                      ? const Color(0xFFFEF3C7)
                      : Colors.white,
                  border: widget.state == _StopState.current
                      ? Border.all(color: const Color(0xFFF59E0B), width: 3)
                      : Border.all(color: const Color(0xFFE5E7EB), width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 5,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Opacity(
                  opacity: defeated ? 0.6 : 1.0,
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      // Locked stops stay still; everything else has a
                      // small looping idle bob so the track feels alive.
                      final bob = locked ? 0.0 : -4 * _controller.value;
                      return Transform.translate(
                        offset: Offset(0, bob),
                        child: child,
                      );
                    },
                    child: SizedBox(
                      width: size,
                      height: size,
                      child: Image(
                        image: AssetImage(widget.assetPath),
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.none,
                      ),
                    ),
                  ),
                ),
              ),
              if (defeated)
                const Positioned(
                  right: -2,
                  top: 0,
                  child: Text('✅', style: TextStyle(fontSize: 15)),
                ),
              if (locked)
                Positioned(
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      color: Color(0xFF9CA3AF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.lock, color: Colors.white, size: 10),
                  ),
                ),
            ],
          ),
          Text('Level ${widget.level}', style: gameFont(size: 12, weight: FontWeight.w700)),
          Text(widget.band, style: gameFont(size: 9, color: const Color(0xFF6B7280))),
        ],
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  final bool reached;
  final String assetPath;
  final double width;
  final double height;
  final String label;
  final String reachedLabel;

  const _Destination({
    required this.reached,
    required this.assetPath,
    required this.width,
    required this.height,
    required this.label,
    required this.reachedLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: reached ? 1.0 : 0.45,
          child: SizedBox(
            width: width,
            height: height,
            child: Image(
              image: AssetImage(assetPath),
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
            ),
          ),
        ),
        Text(
          reached ? reachedLabel : label,
          style: gameFont(
            size: 11,
            weight: reached ? FontWeight.w700 : FontWeight.w500,
            color: reached ? const Color(0xFF059669) : const Color(0xFF9CA3AF),
          ),
        ),
      ],
    );
  }
}
