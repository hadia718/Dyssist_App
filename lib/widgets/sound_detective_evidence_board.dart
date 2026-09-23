// lib/widgets/sound_detective_evidence_board.dart
//
// The "Evidence Board" — the persistent, high-contrast row of letter
// tiles that stays visible through every task in Sound Detective (per
// the v3 design doc, Section 1: "never hidden"). This widget only
// renders the board itself; the tool controls below it (Play button,
// candidate tiles for substitution, etc.) live in
// SoundDetectiveToolsWidget.

import 'package:flutter/material.dart';
import '../services/sound_detective_storage_service.dart';
import '../theme/app_theme.dart';

enum SdBoardMode { counting, isolation, deletion, substitution }

class SoundDetectiveEvidenceBoard extends StatelessWidget {
  final List<SdPhoneme> phonemes;
  final SdBoardMode mode;

  /// Counting mode: how many tiles have been "heard" so far — the
  /// leftmost [countedSoFar] tiles light up, in order, as the child
  /// taps (order is conveyed by timing, not which physical tile was
  /// touched — same convention as Sound Smash's sequencing tiles).
  final int countedSoFar;

  /// Isolation mode: the tile the child has tapped as "the first sound".
  final int? selectedPosition;

  /// Deletion mode: which position is the target (rule-derived for
  /// final/blend-initial, DB-derived for internal deletion) — used to
  /// drive the scaffolding pulse, never to reveal the answer directly.
  final int? deletionTargetPosition;

  /// Deletion mode: true once the correct tile has actually been
  /// extracted (the remaining tiles slide together to close the gap).
  final bool extracted;

  /// Deletion mode scaffolding (Level 3 internal deletion, first two
  /// items only, per the design doc Section 3): gently pulses the
  /// target tile before extraction to draw attention to it.
  final bool showPulseScaffold;

  /// Substitution mode: the tile being swapped is shown lifted (empty,
  /// dashed outline) until a candidate is placed into it.
  final int? substitutionTargetPosition;
  final String? substitutionNewGrapheme; // set once the correct tile lands

  /// Brief shake feedback on a wrong tap — no red X, no buzzer, just a
  /// gentle "try again" wiggle per the no-punishment scaffolding rule.
  final int? shakePosition;

  final void Function(int position)? onTileTap;

  /// Substitution mode: fires when a candidate Lego block is dragged
  /// onto the lifted slot. Tap-to-place from the tools widget still
  /// works too (accessibility fallback) — this just adds the drag path.
  final void Function(String grapheme)? onSubstitutionDrop;

  const SoundDetectiveEvidenceBoard({
    super.key,
    required this.phonemes,
    required this.mode,
    this.countedSoFar = 0,
    this.selectedPosition,
    this.deletionTargetPosition,
    this.extracted = false,
    this.showPulseScaffold = false,
    this.substitutionTargetPosition,
    this.substitutionNewGrapheme,
    this.shakePosition,
    this.onTileTap,
    this.onSubstitutionDrop,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF223047),
        borderRadius: AppRadius.cardRadius,
        border: Border.all(color: const Color(0xFF5DD8E8).withOpacity(0.35), width: 1.5),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 5)),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: phonemes.map((phoneme) {
          // Every flag below is explicitly gated on `mode` — these
          // params double up in meaning across modes (e.g.
          // deletionTargetPosition also carries the substitution
          // target), so without the mode gate a deletion item would
          // incorrectly render its target tile as a lifted/dashed
          // "substitution slot" instead of a normal tile.
          final bool isSubSlot =
              mode == SdBoardMode.substitution && substitutionTargetPosition == phoneme.position;
          return _EvidenceTile(
            key: ValueKey('sd-tile-${phoneme.position}'),
            phoneme: phoneme,
            mode: mode,
            isCounted: mode == SdBoardMode.counting && phoneme.position <= countedSoFar,
            isSelected: mode == SdBoardMode.isolation && selectedPosition == phoneme.position,
            isDeletionTarget:
            mode == SdBoardMode.deletion && extracted && phoneme.position == deletionTargetPosition,
            isPulsing: mode == SdBoardMode.deletion &&
                showPulseScaffold &&
                phoneme.position == deletionTargetPosition,
            isSubstitutionSlot: isSubSlot,
            substitutionNewGrapheme: isSubSlot ? substitutionNewGrapheme : null,
            isShaking: shakePosition == phoneme.position,
            onTap: onTileTap == null ? null : () => onTileTap!(phoneme.position),
            onSubDrop: isSubSlot ? onSubstitutionDrop : null,
          );
        }).toList(),
      ),
    );
  }
}

class _EvidenceTile extends StatelessWidget {
  final SdPhoneme phoneme;
  final SdBoardMode mode;
  final bool isCounted;
  final bool isSelected;
  final bool isDeletionTarget; // this tile has been extracted -> collapse away
  final bool isPulsing;
  final bool isSubstitutionSlot;
  final String? substitutionNewGrapheme;
  final bool isShaking;
  final VoidCallback? onTap;
  final void Function(String grapheme)? onSubDrop;

  const _EvidenceTile({
    super.key,
    required this.phoneme,
    required this.mode,
    required this.isCounted,
    required this.isSelected,
    required this.isDeletionTarget,
    required this.isPulsing,
    required this.isSubstitutionSlot,
    required this.substitutionNewGrapheme,
    required this.isShaking,
    required this.onTap,
    this.onSubDrop,
  });

  @override
  Widget build(BuildContext context) {
    // Extracted tile: collapse to nothing so the remaining tiles slide
    // together to close the gap (AnimatedContainer + AnimatedSize on the
    // surrounding Wrap handles the reflow smoothly).
    if (isDeletionTarget) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOut,
        width: 0,
        height: 78,
      );
    }

    final bool filled = isSubstitutionSlot && substitutionNewGrapheme != null;
    final bool lifted = isSubstitutionSlot && !filled;

    if (lifted && onSubDrop != null) {
      // The lifted slot is a real drop target for a dragged Lego block,
      // not just a tap target — this is where the Swap tool's "drag the
      // right block into the gap" interaction actually lands.
      return DragTarget<String>(
        onWillAcceptWithDetails: (details) => true,
        onAcceptWithDetails: (details) => onSubDrop!(details.data),
        builder: (context, candidateData, rejectedData) {
          final hovering = candidateData.isNotEmpty;
          return AnimatedScale(
            scale: hovering ? 1.1 : 1.0,
            duration: const Duration(milliseconds: 150),
            child: _blockShell(
              label: null,
              lifted: true,
              hovering: hovering,
            ),
          );
        },
      );
    }

    final label = filled ? substitutionNewGrapheme! : phoneme.graphemeText;
    Widget tile = _blockShell(label: label, lifted: lifted, hovering: false);

    if (isPulsing) tile = _PulsingWrap(child: tile);
    if (isShaking) tile = _ShakeWrap(child: tile);
    if (filled) tile = _LandWrap(child: tile); // bouncy "snapped in" entrance

    return GestureDetector(onTap: onTap, child: tile);
  }

  /// The visual block itself — a little Lego-brick silhouette (two studs
  /// on top of a rounded rectangle) so every tile on the board, and
  /// every candidate/build block elsewhere, reads as the same kind of
  /// physical piece.
  Widget _blockShell({required String? label, required bool lifted, required bool hovering}) {
    Color bg = const Color(0xFF2F3E58);
    Color border = const Color(0xFF5DD8E8);
    if (isSelected) {
      bg = const Color(0xFF3F8F5C);
      border = const Color(0xFF7BE8A4);
    }
    if (isCounted && mode == SdBoardMode.counting) {
      bg = const Color(0xFF3F8F5C);
      border = const Color(0xFF7BE8A4);
    }
    if (label != null && isSubstitutionSlot) {
      bg = const Color(0xFF8F6A2E);
      border = const Color(0xFFE8C56B);
    }
    if (hovering) {
      border = const Color(0xFFE8C56B);
    }

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        if (!lifted)
          Positioned(
            top: -6,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _stud(bg, border),
                const SizedBox(width: 10),
                _stud(bg, border),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 60,
            height: 66,
            decoration: BoxDecoration(
              color: lifted ? Colors.transparent : bg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border, width: lifted ? 2 : 2.4),
              boxShadow: lifted
                  ? []
                  : const [BoxShadow(color: Color(0x22000000), blurRadius: 4, offset: Offset(0, 3))],
            ),
            child: Stack(
              children: [
                if (!lifted)
                  const Positioned(
                    top: 4,
                    right: 4,
                    child: Icon(Icons.search, size: 12, color: Color(0xFF5DD8E8)),
                  ),
                Center(
                  child: lifted
                      ? Icon(Icons.help_outline_rounded,
                      color: hovering ? const Color(0xFFE8C56B) : const Color(0xFF5DD8E8), size: 22)
                      : Text(
                    (label ?? '').toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'OpenDyslexic',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _stud(Color bg, Color border) {
    return Container(
      width: 14,
      height: 10,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
        border: Border.all(color: border, width: 1.5),
      ),
    );
  }
}

/// A quick bounce-in used whenever a block "snaps" into place — the
/// Swap tool's correct drop, and the Build Line's landed blocks.
class _LandWrap extends StatefulWidget {
  final Widget child;
  const _LandWrap({required this.child});

  @override
  State<_LandWrap> createState() => _LandWrapState();
}

class _LandWrapState extends State<_LandWrap> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
    _scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.4, end: 1.15), weight: 60),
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
    return ScaleTransition(scale: _scale, child: widget.child);
  }
}

/// A gentle, slow scale pulse — used only for the internal-deletion
/// scaffolding on a child's first couple of encounters with that task
/// type (design doc Section 3), fading out on later items.
class _PulsingWrap extends StatefulWidget {
  final Widget child;
  const _PulsingWrap({required this.child});

  @override
  State<_PulsingWrap> createState() => _PulsingWrapState();
}

class _PulsingWrapState extends State<_PulsingWrap> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final scale = 1.0 + (_c.value * 0.08);
        return Transform.scale(scale: scale, child: child);
      },
      child: widget.child,
    );
  }
}

/// A brief left-right wiggle on a wrong tap — deliberately NOT a red
/// flash or an X icon, per the "no punishments, ever" rule.
class _ShakeWrap extends StatefulWidget {
  final Widget child;
  const _ShakeWrap({required this.child});

  @override
  State<_ShakeWrap> createState() => _ShakeWrapState();
}

class _ShakeWrapState extends State<_ShakeWrap> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380))
      ..forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final dx = (1 - _c.value) * 6 * ((_c.value * 30).floor().isEven ? 1 : -1);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}
