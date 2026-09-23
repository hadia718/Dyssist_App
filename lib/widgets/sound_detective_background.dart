// lib/widgets/sound_detective_background.dart
//
// A themed backdrop for the Sound Detective screen — evokes the
// "Secret Lab" case-file mood (soft desk-lamp gradient + faint
// scattered detective iconography) without competing with the
// foreground. Every icon here sits at low opacity specifically so the
// Evidence Board, tool panels, and buttons stay the visually dominant
// layer — this is atmosphere, not content.

import 'package:flutter/material.dart';

class SoundDetectiveBackground extends StatelessWidget {
  final Widget child;
  const SoundDetectiveBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Soft warm-to-cool gradient — a hint of the desk-lamp glow
        // from the case-file art without literally drawing a lamp.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFDF6EC), // warm parchment
                Color(0xFFF4F6FA), // fading to the app's usual light background
                Color(0xFFEDF4F7), // faint cool tint at the bottom
              ],
              stops: [0.0, 0.55, 1.0],
            ),
          ),
        ),
        // Faint scattered detective motifs — magnifying glass, folder,
        // fingerprint, question mark — placed off to the sides so they
        // never sit behind the main content column.
        const Positioned(top: 70, left: -18, child: _GhostIcon(Icons.search_rounded, 92, -0.35)),
        const Positioned(top: 210, right: -24, child: _GhostIcon(Icons.folder_rounded, 84, 0.25)),
        const Positioned(bottom: 160, left: -22, child: _GhostIcon(Icons.fingerprint_rounded, 96, 0.15)),
        const Positioned(bottom: 40, right: -16, child: _GhostIcon(Icons.explore_rounded, 78, -0.2)),
        const Positioned(top: 420, left: 12, child: _GhostIcon(Icons.push_pin_rounded, 40, 0.5)),
        child,
      ],
    );
  }
}

class _GhostIcon extends StatelessWidget {
  final IconData icon;
  final double size;
  final double angle;
  const _GhostIcon(this.icon, this.size, this.angle);

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Transform.rotate(
        angle: angle,
        child: Icon(icon, size: size, color: const Color(0xFF223047).withOpacity(0.05)),
      ),
    );
  }
}